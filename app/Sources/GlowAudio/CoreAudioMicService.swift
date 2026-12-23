// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import CoreAudio
import GlowCore

/// Sound controls of a HyperX mic through CoreAudio.
///
/// Everything is driven by CoreAudio's notifications. The only timed look at the devices is a single one, a second
/// after the mic appears or the Mac wakes: a USB device shows up in pieces, and a control that arrives late does not
/// change the device list, so nothing would tell about it.
///
/// Call `stop()` before letting go of it. Everything here runs on the main actor. Samples are handled on the audio thread (`TapState`), starting and
/// stopping it on a queue (`InputTap`), and `level` can be read from anywhere.
@MainActor
public final class CoreAudioMicService: MicAudioService {
    private static let lateArrival: TimeInterval = 1

    public private(set) var state = MicAudioState()
    public var micCheck: MicCheckPhase { check.phase }
    public var onChange: (() -> Void)?
    public nonisolated let level: @Sendable () -> Double

    private let hal: any AudioHAL
    private let scheduler: any Scheduler
    private let permissionSource: any PermissionSource
    private let meter: any MicCapture
    private let checkCapture: any MicCapture
    private let player: any ClipPlayer
    private let directory: any AppDirectory
    private let ownPID: pid_t

    private var isRunning = false
    private var systemListeners: [HALListener] = []
    private var wakeObserver: (any NSObjectProtocol)?

    private var mic: MicDevices?
    private var connection = 0
    private var gain: Fader?
    private var mute: MuteSwitch?
    private var monitorLevel: Fader?
    private var monitorMute: MuteSwitch?
    private var headphones: Fader?
    private var sampleRate: Double?
    private var sampleRateListener: HALListener?
    private var defaultInput: AudioObjectID?

    private var wantsMetering = false
    private var meteredDevice: AudioObjectID?
    private var lateLook: ScheduledWork?

    private lazy var deviceSearch = Coalesced(scheduler) { [weak self] in self?.lookForMic() }

    private lazy var recordingApps = RecordingApps(
        hal: hal, scheduler: scheduler, directory: directory, ownPID: ownPID
    ) { [weak self] in self?.publish() }

    private lazy var check = MicCheck(capture: checkCapture, player: player, scheduler: scheduler) { [weak self] in
        self?.onChange?()
    }

    private lazy var gainGuard = SettingGuard(
        scheduler: scheduler, firstWait: 0, recheckAfter: 0.5,
        isWrong: { [weak self] in
            guard let self, let gain, let lockedGain else { return false }
            return !gain.isSettling && !gain.isAt(lockedGain)
        },
        restore: { [weak self] in
            guard let self, let lockedGain else { return }
            gain?.move(to: lockedGain)
        })

    // macOS changes the input a few times in a row while headphones connect, so the first try waits a little.
    private lazy var inputGuard = SettingGuard(
        scheduler: scheduler, firstWait: 0.2, recheckAfter: 1,
        isWrong: { [weak self] in
            guard let self, let mic else { return false }
            return keepsDefaultInput && defaultInput != mic.input
        },
        restore: { [weak self] in
            guard let self, let mic else { return }
            hal.set(.defaultInput, of: .system, to: mic.input)
        })

    public convenience init() {
        self.init(
            hal: SystemAudioHAL(), scheduler: MainScheduler(), permission: SystemPermission(), meter: InputTap(),
            checkCapture: InputTap(), player: MemoryClipPlayer(), directory: SystemAppDirectory(), ownPID: getpid())
    }

    init(
        hal: any AudioHAL, scheduler: any Scheduler, permission: any PermissionSource, meter: any MicCapture,
        checkCapture: any MicCapture, player: any ClipPlayer, directory: any AppDirectory, ownPID: pid_t
    ) {
        self.hal = hal
        self.scheduler = scheduler
        permissionSource = permission
        self.meter = meter
        self.checkCapture = checkCapture
        self.player = player
        self.directory = directory
        self.ownPID = ownPID
        level = { meter.read().level }
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.macDidWake() } }
        hal.set(.sleepingIsAllowed, of: .system, to: UInt32(1))
        setUp()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        check.cancel()
        tearDown()
        publish()
    }

    // MARK: Controls

    /// With `lockedGain` on, the lock moves along: the user's own slider is never "another app".
    public func setGain(_ value: Double) {
        guard let gain, let value = value.clamped else { return }
        gain.move(to: value)
        if lockedGain != nil { lockedGain = value }
    }

    public func setMuted(_ muted: Bool) { mute?.set(muted) }

    public func setMonitor(on: Bool) { monitorMute?.set(!on) }

    public func setMonitorLevel(_ value: Double) {
        guard let value = value.clamped else { return }
        monitorLevel?.move(to: value)
    }

    public func setHeadphones(_ value: Double) {
        guard let value = value.clamped else { return }
        headphones?.move(to: value)
    }

    public var lockedGain: Double? {
        didSet {
            lockedGain = lockedGain?.clamped
            guard lockedGain != oldValue else { return }
            gainGuard.reset()
            gainGuard.check()
        }
    }

    /// CoreAudio does not say who changed the input. Someone who picks another device in System Settings on purpose
    /// gets this mic back as well: that is what the switch promises, and turning it off is the way out.
    public var keepsDefaultInput = false {
        didSet {
            guard keepsDefaultInput != oldValue else { return }
            inputGuard.reset()
            inputGuard.check()
        }
    }

    // MARK: Level and mic check

    public var permission: MicrophonePermission { permissionSource.status }

    public func requestPermission() async -> Bool {
        let isGranted = await permissionSource.request()
        updateMetering()
        onChange?()
        return isGranted
    }

    public func setMetering(_ on: Bool) {
        wantsMetering = on
        updateMetering()
    }

    public func startMicCheck() {
        guard !check.isRunning else { return }
        guard permission == .granted else { return check.fail(.notAllowed) }
        guard let mic else { return check.fail(.noMic) }
        check.start(device: mic.input)
    }

    public func cancelMicCheck() { check.cancel() }

    /// Listening without permission would make macOS ask for it at a random moment, so the meter waits here for both:
    /// a wish and a permission.
    private func updateMetering() {
        let device = wantsMetering && permission == .granted ? mic?.input : nil
        guard device != meteredDevice else { return }
        meteredDevice = device
        if let device { meter.start(device: device, keepSeconds: 0) } else { meter.stop() }
    }

    private func restartMetering() {
        if let meteredDevice { meter.start(device: meteredDevice, keepSeconds: 0) }
    }

    // MARK: Devices

    private func setUp() {
        let system = AudioObjectID.system
        systemListeners = [
            hal.listen(to: .devices, of: system) { [weak self] in self?.deviceSearch.trigger() },
            hal.listen(to: .defaultInput, of: system) { [weak self] in self?.readDefaultInput() },
            hal.listen(to: .serviceRestarted, of: system) { [weak self] in self?.audioServiceDidRestart() },
        ]
        recordingApps.start()
        readDefaultInput()
        lookForMic()
    }

    private func tearDown() {
        systemListeners.forEach { $0.cancel() }
        systemListeners = []
        deviceSearch.cancel()
        lateLook?.cancel()
        lateLook = nil
        disconnect()
        recordingApps.stop()
        defaultInput = nil
    }

    /// coreaudiod crashed or was restarted: ids are new and it has forgotten every listener.
    private func audioServiceDidRestart() {
        guard isRunning else { return }
        check.interruptRecording(.changed)
        tearDown()
        setUp()
    }

    /// Changes during sleep may arrive late or not at all, and audio that was running may not come back by itself.
    func macDidWake() {
        guard isRunning else { return }
        check.interruptRecording(.changed)
        connection += 1
        readDefaultInput()
        lookForMic()
        for fader in [gain, monitorLevel, headphones] { fader?.reload() }
        for muteSwitch in [mute, monitorMute] { muteSwitch?.reload() }
        restartMetering()
        lookAgainLater()
    }

    private func lookForMic() {
        let found = MicFinder.find(in: hal, current: mic?.uid)
        if found?.input != mic?.input || found?.uid != mic?.uid {
            disconnect()
            if let found { connect(found) }
        } else if found?.output != mic?.output {
            headphones?.cancel()
            headphones = nil
            mic = found
            attachControls()
        }
        publish()
    }

    private func connect(_ found: MicDevices) {
        mic = found
        connection += 1
        attachControls()
        recordingApps.microphone = found.input
        sampleRate = hal.double(.sampleRate, of: found.input)
        sampleRateListener = hal.listen(to: .sampleRate, of: found.input) { [weak self] in self?.sampleRateMayHaveChanged() }
        updateMetering()
        gainGuard.reset()
        gainGuard.check()
        inputGuard.reset()
        inputGuard.check()
        lookAgainLater()
    }

    private func disconnect() {
        guard mic != nil else { return }
        mic = nil
        check.interruptRecording(.unplugged)
        for fader in [gain, monitorLevel, headphones] { fader?.cancel() }
        for muteSwitch in [mute, monitorMute] { muteSwitch?.cancel() }
        (gain, monitorLevel, headphones, mute, monitorMute) = (nil, nil, nil, nil, nil)
        sampleRateListener?.cancel()
        sampleRateListener = nil
        recordingApps.microphone = nil
        gainGuard.reset()
        inputGuard.reset()
        updateMetering()
    }

    private func sampleRateMayHaveChanged() {
        guard let mic, let current = hal.double(.sampleRate, of: mic.input), current != sampleRate else { return }
        sampleRate = current
        check.interruptRecording(.changed)
        restartMetering()
    }

    private func lookAgainLater() {
        lateLook?.cancel()
        lateLook = scheduler.after(Self.lateArrival) { [weak self] in
            guard let self else { return }
            lateLook = nil
            lookForMic()
            attachControls()
            gainGuard.check()
            // The device refused to start, or started and sent nothing.
            if meteredDevice != nil, meter.read().buffers == 0 { restartMetering() }
            publish()
        }
    }

    /// Adds the controls that are not there yet.
    private func attachControls() {
        guard let mic else { return }
        let input = kAudioObjectPropertyScopeInput
        let playThrough = kAudioObjectPropertyScopePlayThrough
        gain = gain ?? fader(mic.input, input) { [weak self] in self?.gainGuard.check() }
        if mute == nil {
            mute = muteSwitch(mic.input, input)
            if mute != nil { connection += 1 }
        }
        monitorLevel = monitorLevel ?? fader(mic.input, playThrough)
        monitorMute = monitorMute ?? muteSwitch(mic.input, playThrough)
        headphones = headphones ?? mic.output.flatMap { fader($0, kAudioObjectPropertyScopeOutput) }
    }

    private func fader(
        _ device: AudioObjectID, _ scope: AudioObjectPropertyScope, then: @escaping @MainActor () -> Void = {}
    ) -> Fader? {
        Fader(hal: hal, scheduler: scheduler, device: device, scope: scope) { [weak self] in
            self?.publish()
            then()
        }
    }

    private func muteSwitch(_ device: AudioObjectID, _ scope: AudioObjectPropertyScope) -> MuteSwitch? {
        MuteSwitch(hal: hal, scheduler: scheduler, device: device, scope: scope) { [weak self] in self?.publish() }
    }

    private func readDefaultInput() {
        defaultInput = hal.number(.defaultInput, of: .system)
        inputGuard.check()
        publish()
    }

    private func publish() {
        var new = MicAudioState()
        new.connection = connection
        if let mic {
            new.isPresent = true
            new.name = mic.name
            new.gain = gain?.level
            new.isMuted = mute?.isMuted
            new.monitorIsOn = monitorMute.map { !$0.isMuted }
            new.monitorLevel = monitorLevel?.level
            new.headphones = headphones?.level
            new.isDefaultInput = defaultInput == mic.input
            new.listeners = recordingApps.apps
        }
        guard new != state else { return }
        state = new
        onChange?()
    }
}

private extension Double {
    /// Inside 0...1, nil for what is not a number.
    var clamped: Double? { isNaN ? nil : min(max(self, 0), 1) }
}
