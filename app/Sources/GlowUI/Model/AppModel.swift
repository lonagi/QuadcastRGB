// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
import Observation

enum MainTab: CaseIterable { case light, reactions, sound }

enum ReactionKind: Hashable { case muted, onAir }

/// Holds the state of the app and keeps the mic, the files and macOS in step with it.
@MainActor
@Observable
public final class AppModel {
    // MARK: What the hardware says

    private(set) var link: LightLink = .connecting
    private(set) var sound = MicAudioState()
    private(set) var micCheck: MicCheckPhase = .idle
    private(set) var permission: MicrophonePermission = .notAsked
    private(set) var screenIsAsleep = false

    // MARK: What the user has set up, saved to disk

    var library: SceneLibrary { didSet { if library != oldValue { changed() } } }
    var reactions: Reactions { didSet { if reactions != oldValue { changed() } } }
    var settings: AppSettings { didSet { if settings != oldValue { settingsChanged(from: oldValue) } } }

    // MARK: What is on screen

    var tab: MainTab = .light { didSet { update() } }
    /// The half of the mic being edited. Matters only while the halves show different light.
    var zone: Zone = .top
    /// The reaction whose light is open for editing. The mic shows it meanwhile.
    var openReaction: ReactionKind? { didSet { update() } }
    var styleMemory = StyleMemory()
    private(set) var mainWindowIsOpen = false
    private(set) var mainWindowIsVisible = false

    private(set) var updateStatus: UpdateStatus = .notChecked
    private(set) var loginItemStatus: LoginItemStatus = .off
    private(set) var refusedShortcuts: Set<ShortcutAction> = []
    /// The recorder that waits for keys. Only one at a time, and shortcuts are off meanwhile.
    var activeRecorder: UUID? { didSet { if (activeRecorder == nil) != (oldValue == nil) { registerShortcuts() } } }
    /// The user's own scene that is about to be deleted for good, while the app asks about it.
    var sceneToDelete: LightScene?

    // MARK: Parts

    @ObservationIgnored private let driver: any LightDriver
    @ObservationIgnored let audio: any MicAudioService
    @ObservationIgnored let system: SystemServices
    @ObservationIgnored private let store: Store
    @ObservationIgnored private var linkTask: Task<Void, Never>?
    @ObservationIgnored private var pushToTalk = PushToTalk()
    @ObservationIgnored private var shownScene: LightScene?
    @ObservationIgnored private var hasShownAnything = false
    @ObservationIgnored private var isMetering = false
    @ObservationIgnored private var isRunning = false
    @ObservationIgnored private var muteRequested: ContinuousClock.Instant?
    let version: AppVersion
    /// Stops the light at one moment, for screenshots.
    @ObservationIgnored var stillTime: TimeInterval?

    init(driver: any LightDriver, audio: any MicAudioService, store: Store, system: SystemServices, version: AppVersion) {
        self.driver = driver
        self.audio = audio
        self.store = store
        self.system = system
        self.version = version
        let saved = store.load()
        library = saved.library
        reactions = saved.reactions
        settings = saved.settings
        loginItemStatus = system.loginItem.status
    }

    // MARK: Life

    func start() {
        guard !isRunning else { return }
        isRunning = true
        driver.setVoiceLevelSource(audio.level)
        linkTask = Task { [weak self, driver] in
            for await link in driver.links {
                self?.linkChanged(to: link)
            }
        }
        audio.onChange = { [weak self] in self?.audioChanged() }
        audio.lockedGain = settings.lockedGain
        audio.keepsDefaultInput = settings.keepsDefaultInput
        audio.start()
        system.hotKeys.onPress = { [weak self] in self?.shortcutPressed($0) }
        system.hotKeys.onRelease = { [weak self] in self?.shortcutReleased($0) }
        registerShortcuts()
        refreshPermission()
        audioChanged()
        driver.start()
    }

    /// Leaves the mic the way the user had it. Fast, because it runs while the app quits.
    func stop() {
        guard isRunning else { return }
        isRunning = false
        // First, in case the audio system hangs.
        store.flush()
        audio.onChange = nil
        if pushToTalk.disengage() != nil { giveMuteBack() }
        hasShownAnything = false
        linkTask?.cancel()
        driver.stop()
        store.flush()
        audio.stop()
    }

    /// With several users logged in the mic belongs to the one in front. The others let go of its light, its mute and
    /// its settings until they are back.
    func userChanged(isInFront: Bool) {
        if isInFront { start() } else { stop() }
    }

    private func linkChanged(to new: LightLink) {
        link = new
        update()
    }

    func audioChanged() {
        let mayHaveForgotten = pushToTalk.isEngaged && audio.state.connection != sound.connection
        if sound != audio.state { sound = audio.state }
        if micCheck != audio.micCheck { micCheck = audio.micCheck }
        updatePushToTalk()
        if mayHaveForgotten, let muted = pushToTalk.wantedMute { audio.setMuted(muted) }
        if let asked = muteRequested, canMute {
            muteRequested = nil
            if asked.duration(to: .now) < .seconds(10) { isMuted = true }
        }
        update()
    }

    /// Asking macOS takes a moment, so not on every change of the sound.
    private func refreshPermission() {
        if permission != audio.permission { permission = audio.permission }
    }

    private func changed() {
        store.save(SavedState(library: library, reactions: reactions, settings: settings))
        update()
    }

    /// Brings the mic in line with the state. Cheap when nothing has changed.
    private func update() {
        guard isRunning else { return }
        let scene = decision.scene
        if !hasShownAnything || scene != shownScene {
            hasShownAnything = true
            shownScene = scene
            driver.show(scene)
        }
        if needsMetering != isMetering {
            isMetering.toggle()
            audio.setMetering(isMetering)
        }
    }

    // MARK: Light

    /// What the mic shows and why.
    var decision: LightDecision {
        if settings.lightIsOn, let reaction = reactionOnTrial {
            return LightDecision(scene: rule(for: reaction).scene, reason: reaction == .muted ? .muted : .onAir)
        }
        var situation = LightSituation()
        situation.lightIsOn = settings.lightIsOn
        situation.screenIsAsleep = screenIsAsleep
        situation.isMuted = sound.isMuted == true
        situation.isOnAir = !sound.listeners.isEmpty
        return LightDecision.make(scene: library.selected, reactions: reactions, situation: situation)
    }

    /// A reaction shows on the mic while its light is being edited, but only as long as the user looks at it.
    var reactionOnTrial: ReactionKind? {
        tab == .reactions && mainWindowIsVisible ? openReaction : nil
    }

    func frame(at time: TimeInterval) -> LightFrame {
        guard let scene = decision.scene else { return .off }
        let time = stillTime ?? time
        return EffectRenderer.frame(for: scene, at: time, voiceLevel: scene.needsVoiceLevel ? audio.level() : 0)
    }

    func retryLight() { driver.retry() }

    func select(_ scene: LightScene) {
        library.select(scene.id)
        settings.lightIsOn = true
    }

    /// The scene on the Light tab. Setting it saves the change to the library.
    var currentScene: LightScene {
        get { library.selected }
        set { library.update(newValue) }
    }

    func rule(for reaction: ReactionKind) -> Reactions.Rule {
        reaction == .muted ? reactions.muted : reactions.onAir
    }

    /// The half the stage marks as being edited. nil while both halves are edited together or nothing is.
    var markedZone: Zone? {
        let edited: LightScene? = switch tab {
        case .light: currentScene
        case .reactions: openReaction.map { rule(for: $0).scene }
        case .sound: nil
        }
        return edited.map(\.zonesAreLinked) == false ? zone : nil
    }

    func screenChanged(isAsleep: Bool) {
        screenIsAsleep = isAsleep
        // Nobody would tell that the key was let go.
        if isAsleep { releaseTalkKey() }
        update()
    }

    // MARK: Sound

    var canMute: Bool { sound.isPresent && sound.isMuted != nil }

    var isMuted: Bool {
        get { sound.isMuted ?? false }
        set {
            // Opening the mic by hand means push to talk is not wanted any more.
            if !newValue, pushToTalk.isEngaged { settings.pushToTalkIsOn = false }
            audio.setMuted(newValue)
        }
    }

    func toggleMute() {
        if canMute { isMuted.toggle() }
    }

    var gain: Double {
        get { sound.gain?.value ?? 0 }
        set {
            if settings.lockedGain != nil { settings.lockedGain = newValue }
            audio.setGain(newValue)
        }
    }

    var holdsGain: Bool {
        get { settings.lockedGain != nil }
        set { settings.lockedGain = newValue ? gain : nil }
    }

    var headphones: Double {
        get { sound.headphones?.value ?? 0 }
        set { audio.setHeadphones(newValue) }
    }

    var monitorIsOn: Bool {
        get { sound.monitorIsOn ?? false }
        set { audio.setMonitor(on: newValue) }
    }

    var monitorLevel: Double {
        get { sound.monitorLevel?.value ?? 0 }
        set { audio.setMonitorLevel(newValue) }
    }

    private func updatePushToTalk() {
        if settings.pushToTalkIsOn {
            guard audio.state.isPresent, let isMuted = audio.state.isMuted,
                  let muted = pushToTalk.engage(isMuted: isMuted, savedMutedBefore: settings.mutedBeforePushToTalk) else { return }
            settings.mutedBeforePushToTalk = pushToTalk.mutedBefore
            audio.setMuted(muted)
        } else {
            _ = pushToTalk.disengage()
            giveMuteBack()
        }
    }

    /// Undoes the mute of push to talk. macOS remembers it for a mic that is unplugged, so then it waits in the settings
    /// until the mic is back.
    private func giveMuteBack() {
        guard let muted = settings.mutedBeforePushToTalk, audio.state.isPresent, audio.state.isMuted != nil else { return }
        settings.mutedBeforePushToTalk = nil
        audio.setMuted(muted)
    }

    var isHoldingToTalk: Bool { pushToTalk.isHeld }

    private func releaseTalkKey() {
        if let muted = pushToTalk.release() { audio.setMuted(muted) }
    }

    /// The live level costs the orange dot in the menu bar, so it runs only while something shows it.
    var needsMetering: Bool {
        guard permission == .granted, sound.isPresent else { return false }
        if micCheck.isRunning { return true }
        if tab == .sound, mainWindowIsVisible { return true }
        // With a dark screen and nobody else listening there is no one at the mic.
        guard decision.scene?.needsVoiceLevel == true, !screenIsAsleep || !sound.listeners.isEmpty else { return false }
        if case .live = link { return true }
        return mainWindowIsVisible
    }

    func askForMicrophone() async {
        if permission == .denied {
            system.open(Pages.microphonePrivacy)
        } else {
            _ = await audio.requestPermission()
            refreshPermission()
            audioChanged()
        }
    }

    func startMicCheck() async {
        if permission != .granted { await askForMicrophone() }
        if permission == .granted { audio.startMicCheck() }
    }

    // MARK: Shortcuts and links

    private func registerShortcuts() {
        guard isRunning else { return }
        // A key that is held now would never be reported as let go.
        releaseTalkKey()
        var active = activeRecorder == nil ? settings.shortcuts : [:]
        if !settings.pushToTalkIsOn { active[.pushToTalk] = nil }
        refusedShortcuts = system.hotKeys.register(active)
    }

    /// Why a recorded shortcut cannot be used for `action`, nil when it can.
    func problem(with shortcut: KeyShortcut, for action: ShortcutAction) -> KeyShortcut.Problem? {
        if let problem = shortcut.problem { return problem }
        if let other = settings.shortcuts.first(where: { $0.value == shortcut && $0.key != action }) { return .usedBy(other.key) }
        return system.isUsedBySystem(shortcut) ? .usedBySystem : nil
    }

    func setShortcut(_ shortcut: KeyShortcut?, for action: ShortcutAction) {
        settings.shortcuts[action] = shortcut
        if action == .pushToTalk, shortcut == nil { settings.pushToTalkIsOn = false }
    }

    private func shortcutPressed(_ action: ShortcutAction) {
        switch action {
        case .toggleMute: toggleMute()
        case .toggleLight: settings.lightIsOn.toggle()
        case .pushToTalk: if let muted = pushToTalk.press() { audio.setMuted(muted) }
        }
    }

    private func shortcutReleased(_ action: ShortcutAction) {
        if action == .pushToTalk { releaseTalkKey() }
    }

    func perform(_ command: LinkCommand) {
        switch command {
        case .scene(let name):
            if let scene = library.scene(named: name) { select(scene) }
        case .light(let value):
            switch value {
            case .on: settings.lightIsOn = true
            case .off: settings.lightIsOn = false
            case .toggle: settings.lightIsOn.toggle()
            }
        case .mute:
            // The link may have started the app. Then the mic is not there yet, but the wish must not get lost.
            if canMute { isMuted = true } else { muteRequested = .now }
        }
    }

    // MARK: Deleting scenes

    /// Built-in scenes can be brought back, the user's own can not, so the app asks first.
    func delete(_ scene: LightScene) {
        if library.isBuiltIn(scene.id) { library.delete(scene.id) } else { sceneToDelete = scene }
    }

    func confirmDeletion() {
        if let sceneToDelete { library.delete(sceneToDelete.id) }
        sceneToDelete = nil
    }

    // MARK: macOS

    private func settingsChanged(from old: AppSettings) {
        changed()
        guard isRunning else { return }
        if settings.lockedGain != old.lockedGain { audio.lockedGain = settings.lockedGain }
        if settings.keepsDefaultInput != old.keepsDefaultInput { audio.keepsDefaultInput = settings.keepsDefaultInput }
        if settings.pushToTalkIsOn != old.pushToTalkIsOn { updatePushToTalk() }
        if settings.shortcuts != old.shortcuts || settings.pushToTalkIsOn != old.pushToTalkIsOn { registerShortcuts() }
        if settings.keepsDockIcon != old.keepsDockIcon { updateDockIcon() }
        // macOS lets people drag the icon out of the menu bar. Without any icon there is no way back into the app.
        if !settings.showsMenuBarIcon, !settings.keepsDockIcon {
            if old.showsMenuBarIcon { settings.keepsDockIcon = true } else { settings.showsMenuBarIcon = true }
        }
    }

    func mainWindowChanged(isOpen: Bool, isVisible: Bool) {
        if mainWindowIsOpen != isOpen { mainWindowIsOpen = isOpen }
        if mainWindowIsVisible != isVisible { mainWindowIsVisible = isVisible }
        updateDockIcon()
        update()
    }

    /// An app without a Dock icon cannot bring its window to the front.
    func prepareToShowWindow() { system.setDockIcon(true) }

    private func updateDockIcon() { system.setDockIcon(settings.keepsDockIcon || mainWindowIsOpen) }

    var opensAtLogin: Bool {
        get { loginItemStatus == .on || loginItemStatus == .needsApproval }
        set {
            system.loginItem.setEnabled(newValue)
            loginItemStatus = system.loginItem.status
        }
    }

    /// The user may have changed these in System Settings meanwhile.
    func refreshSystemState() {
        if loginItemStatus != system.loginItem.status { loginItemStatus = system.loginItem.status }
        refreshPermission()
        audioChanged()
    }

    func checkForUpdates() async {
        guard updateStatus != .checking else { return }
        updateStatus = .checking
        updateStatus = await system.checkForUpdates(version)
    }
}

extension MicCheckPhase {
    var isRunning: Bool {
        switch self {
        case .recording, .playing: true
        case .idle, .failed: false
        }
    }
}
