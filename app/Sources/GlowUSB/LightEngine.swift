// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore

/// Finds a light, keeps it open and feeds it frames, whatever happens to the cable, the hub or the Mac.
///
/// With more than one supported mic plugged in it drives the first one it got hold of and stays with it.
/// When that one is unplugged the next one takes over. The app has one light and one status line, so a second
/// lit mic would be one that nobody can see or control.
///
/// Not thread safe on purpose: everything happens on the driver's queue.
final class LightEngine {
    struct Timing: Sendable {
        /// The mic holds a colour only while frames keep coming.
        var stillFrame = 0.055
        var animatedFrame = 1.0 / 30
        /// Shortest time between two frames, however often `show` is called.
        var fastestFrame = 1.0 / 60
        /// Failed frames in a row before the light is reopened. One lost transfer is no reason to let go.
        var framesUntilReopen = 3
        /// Waits before the 2nd, 3rd... try to open. The last one repeats.
        var reopenDelays = [0.25, 0.5, 1, 2, 5]
        /// Tries in a row before the user hears about it. Shorter trouble is normal after a replug.
        var triesUntilFailed = 4
        var busyRetry = 2.0
        /// After wake the mic needs a moment to come back. Until then it is not reported as missing.
        var wakeGrace = 3.0
    }

    /// What the engine reads and tells while it works.
    struct Hooks {
        var voiceLevel: () -> Double
        /// True as soon as somebody waits for `stop`, even while the queue is still busy with a transfer.
        var isStopping: () -> Bool
        var linkChanged: (LightLink) -> Void
    }

    private enum State {
        case stopped
        case asleep
        /// No light is plugged in.
        case idle
        /// An alarm is set for the next try to open.
        case waiting
        case driving(LightDevice, any LightPort)
    }

    private let bus: any LightBus
    private let clock: any EngineClock
    private let timing: Timing
    private let hooks: Hooks

    private var state = State.stopped
    /// In the order they are tried.
    private var devices: [LightDevice] = []
    private var scene: LightScene?
    private var link = LightLink.connecting
    private var failedTries = 0
    private var failedFrames = 0
    private var lastFrame = -TimeInterval.infinity
    private var nextFrame: TimeInterval = 0

    init(bus: any LightBus, clock: any EngineClock, timing: Timing, hooks: Hooks) {
        self.bus = bus
        self.clock = clock
        self.timing = timing
        self.hooks = hooks
    }

    func start() {
        guard case .stopped = state else { return }
        state = .idle
        bus.start { [weak self] in self?.handle($0) }
        if case .idle = state { report(.noMic) }
    }

    func stop() {
        if case .stopped = state { return }
        letGo()
        bus.stop()
        devices = []
        state = .stopped
        report(.connecting)
    }

    func show(_ scene: LightScene?) {
        self.scene = scene
        guard case .driving = state else { return }
        nextFrame = min(nextFrame, max(clock.now, lastFrame + timing.fastestFrame))
        planFrame()
    }

    func retry() {
        guard case .waiting = state else { return }
        report(.connecting)
        connectAgain()
    }

    private func handle(_ event: LightBusEvent) {
        switch event {
        case .attached(let device):
            guard !devices.contains(where: { $0.id == device.id }) else { return }
            if case .driving = state {
                devices.append(device)
                return
            }
            // The newest first: after a USB reset the old entry can still be around for a moment.
            devices.insert(device, at: 0)
            switch state {
            case .idle, .waiting: connectAgain()
            case .asleep, .stopped, .driving: break
            }
        case .detached(let id):
            devices.removeAll { $0.id == id }
            switch state {
            case .driving(let device, _): if device.id == id { connectAgain() }
            case .waiting: connectAgain()
            case .idle, .asleep, .stopped: break
            }
        case .willSleep:
            letGo()
            state = .asleep
            report(.connecting)
        case .didWake:
            guard case .asleep = state else { return }
            failedTries = 0
            if devices.isEmpty {
                wait(timing.wakeGrace)
            } else {
                connect()
            }
        }
    }

    // MARK: - Opening

    private func connectAgain() {
        failedTries = 0
        connect()
    }

    private func connect() {
        letGo()
        guard let device = devices.first else {
            state = .idle
            report(.noMic)
            return
        }
        switch link {
        // Tries that repeat by themselves do not make the status flicker.
        case .busy, .failed: break
        case .noMic, .connecting, .live: report(.connecting)
        }
        do {
            state = .driving(device, try bus.open(device))
            failedFrames = 0
            nextFrame = clock.now
            sendFrame()
        } catch {
            recover(device, from: error)
        }
    }

    private func recover(_ device: LightDevice, from error: LightError) {
        letGo()
        if error == .busy {
            report(.busy(device.model))
            wait(timing.busyRetry)
            return
        }
        if error == .gone {
            // Another one may be alive.
            devices.removeAll { $0 == device }
            devices.append(device)
        }
        let delay = timing.reopenDelays[min(failedTries, timing.reopenDelays.count - 1)]
        failedTries += 1
        if failedTries >= timing.triesUntilFailed {
            report(.failed(device.model, reason: error.reason))
        } else if case .live = link {
            report(.connecting)
        }
        wait(delay)
    }

    private func wait(_ seconds: TimeInterval) {
        state = .waiting
        clock.setAlarm(at: clock.now + seconds, isFrame: false) { [weak self] in self?.connect() }
    }

    private func letGo() {
        clock.cancelAlarm()
        if case .driving(_, let port) = state { port.close() }
    }

    private func report(_ link: LightLink) {
        guard link != self.link else { return }
        self.link = link
        hooks.linkChanged(link)
    }

    // MARK: - Frames

    private func planFrame() {
        clock.setAlarm(at: nextFrame, isFrame: true) { [weak self] in self?.sendFrame() }
    }

    private func sendFrame() {
        guard case .driving(let device, let port) = state else { return }
        lastFrame = clock.now
        do {
            try port.send(LightPackets.header)
            if hooks.isStopping() { return }
            try port.send(LightPackets.data(for: frame(at: lastFrame)))
            failedFrames = 0
            failedTries = 0
            report(.live(device.model))
        } catch {
            failedFrames += 1
            if hooks.isStopping() { return }
            if error == .gone || error == .busy || failedFrames >= timing.framesUntilReopen {
                recover(device, from: error)
                return
            }
        }
        // Counted from the planned moment, so the rhythm does not drift. A frame that took too long
        // makes the next one late instead of piling up, with a pause in between for everything else on the queue.
        let interval = scene?.isAnimated == true ? timing.animatedFrame : timing.stillFrame
        nextFrame = max(nextFrame + interval, clock.now + interval / 4)
        planFrame()
    }

    /// Dark is a colour too: without frames the mic would show its own rainbow.
    private func frame(at time: TimeInterval) -> LightFrame {
        guard let scene else { return .off }
        return EffectRenderer.frame(for: scene, at: time, voiceLevel: scene.needsVoiceLevel ? hooks.voiceLevel() : 0)
    }
}
