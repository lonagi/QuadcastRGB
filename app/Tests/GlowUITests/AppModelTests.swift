// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
@testable import GlowUI
import os
import Testing

/// Remembers what it was told to show.
private final class RecordingDriver: LightDriver {
    let links: AsyncStream<LightLink>
    private let continuation: AsyncStream<LightLink>.Continuation
    private let log = OSAllocatedUnfairLock<[LightScene?]>(initialState: [])

    init() { (links, continuation) = AsyncStream.makeStream() }
    var shown: [LightScene?] { log.withLock { $0 } }
    func send(_ link: LightLink) { continuation.yield(link) }
    func start() {}
    func stop() { continuation.finish() }
    func show(_ scene: LightScene?) { log.withLock { $0.append(scene) } }
    func retry() {}
    func setVoiceLevelSource(_ source: @escaping @Sendable () -> Double) {}
}

/// A mic whose state the test sets by hand.
@MainActor
private final class FakeMic: MicAudioService {
    var state = MicAudioState.demo { didSet { onChange?() } }
    var micCheck: MicCheckPhase = .idle { didSet { onChange?() } }
    var permission: MicrophonePermission = .granted
    var onChange: (() -> Void)?
    var lockedGain: Double?
    var keepsDefaultInput = false
    var isMetering = false
    var isStopped = false
    var mutes: [Bool] = []

    func start() { isStopped = false }
    func stop() { isStopped = true }
    /// Comes back unmuted, without a moment in which it is gone.
    func reconnect() {
        var new = MicAudioState.demo
        new.connection = state.connection + 1
        state = new
    }
    func setGain(_ value: Double) { state.gain = LevelControl(value: value) }
    func setMuted(_ muted: Bool) {
        mutes.append(muted)
        state.isMuted = muted
    }
    func setMonitor(on: Bool) {}
    func setMonitorLevel(_ value: Double) {}
    func setHeadphones(_ value: Double) {}
    func requestPermission() async -> Bool { permission = .granted; return true }
    func setMetering(_ on: Bool) { isMetering = on }
    nonisolated var level: @Sendable () -> Double { { 0.5 } }
    func startMicCheck() { micCheck = .recording(secondsLeft: 5) }
    func cancelMicCheck() { micCheck = .idle }
}

@MainActor
struct AppModelTests {
    private let driver = RecordingDriver()
    private let mic = FakeMic()
    private let hotKeys = DemoHotKeys()
    private let model: AppModel
    private let talkKey = KeyShortcut(keyCode: 49, modifiers: .option)

    init() {
        var system = SystemServices.demo()
        system.hotKeys = hotKeys
        model = AppModel(driver: driver, audio: mic, store: Store(folder: nil), system: system, version: AppVersion("1.0.0")!)
        model.start()
    }

    // MARK: Light

    @Test func showsTheSelectedSceneAndEveryEdit() {
        #expect(driver.shown == [LightScene.builtIn[0]])
        model.currentScene.brightness = 0.5
        #expect(driver.shown.last??.brightness == 0.5)
        let count = driver.shown.count
        model.currentScene.brightness = 0.5
        #expect(driver.shown.count == count, "nothing changed, nothing to send")
    }

    @Test func switchingOffAndChoosingASceneSwitchesOn() {
        model.settings.lightIsOn = false
        #expect(driver.shown.last == .some(nil))
        model.select(LightScene.builtIn[4])
        #expect(driver.shown.last == LightScene.builtIn[4])
    }

    @Test func mutedMicShowsTheMutedLight() {
        mic.state.isMuted = true
        #expect(driver.shown.last == model.reactions.muted.scene)
        model.reactions.muted.isOn = false
        #expect(driver.shown.last == model.currentScene)
    }

    @Test func onAirNeedsAListener() {
        model.reactions.onAir.isOn = true
        #expect(model.decision.reason == .scene)
        mic.state.listeners = [ListeningApp(name: "Zoom", bundleID: "us.zoom.xos")]
        #expect(model.decision.reason == .onAir)
    }

    @Test func screenSleepTurnsTheLightOffOnlyWhenAskedTo() {
        model.screenChanged(isAsleep: true)
        #expect(model.decision.reason == .scene)
        model.reactions.offWhenScreenSleeps = true
        #expect(driver.shown.last == .some(nil))
        model.screenChanged(isAsleep: false)
        #expect(driver.shown.last == model.currentScene)
    }

    @Test func reactionIsShownWhileItIsEdited() {
        model.mainWindowChanged(isOpen: true, isVisible: true)
        model.tab = .reactions
        model.openReaction = .onAir
        #expect(driver.shown.last == model.reactions.onAir.scene)
        model.mainWindowChanged(isOpen: true, isVisible: false)
        #expect(driver.shown.last == model.currentScene)
        model.mainWindowChanged(isOpen: true, isVisible: true)
        model.tab = .light
        #expect(driver.shown.last == model.currentScene)
    }

    @Test func zoneIsMarkedOnlyWhenHalvesDiffer() {
        #expect(model.markedZone == nil)
        model.currentScene.bottom = model.currentScene.top
        model.zone = .bottom
        #expect(model.markedZone == .bottom)
        model.tab = .sound
        #expect(model.markedZone == nil)
    }

    // MARK: Sound

    @Test func movingTheGainMovesTheLockWithIt() {
        model.holdsGain = true
        #expect(mic.lockedGain == 0.72)
        model.gain = 0.4
        #expect(mic.lockedGain == 0.4)
        model.holdsGain = false
        #expect(mic.lockedGain == nil)
    }

    @Test func pushToTalkOpensTheMicOnlyWhileHeld() {
        model.setShortcut(talkKey, for: .pushToTalk)
        #expect(hotKeys.registered.isEmpty, "the key does nothing until push to talk is on")
        model.settings.pushToTalkIsOn = true
        #expect(hotKeys.registered == [.pushToTalk: talkKey])
        #expect(model.isMuted)
        hotKeys.onPress?(.pushToTalk)
        #expect(!model.isMuted)
        hotKeys.onRelease?(.pushToTalk)
        #expect(model.isMuted)
        model.settings.pushToTalkIsOn = false
        #expect(!model.isMuted, "back to how it was")
        #expect(hotKeys.registered.isEmpty)
    }

    @Test func pushToTalkMutesAMicThatIsPluggedInLater() {
        mic.state = MicAudioState()
        model.setShortcut(talkKey, for: .pushToTalk)
        model.settings.pushToTalkIsOn = true
        #expect(mic.mutes.isEmpty)
        mic.state = .demo
        #expect(model.isMuted)
        mic.state = MicAudioState()
        mic.reconnect()
        #expect(model.isMuted, "a mic that was plugged in again may have forgotten it")
        mic.reconnect()
        #expect(model.isMuted, "also when it was away for too short to notice")
        hotKeys.onPress?(.pushToTalk)
        mic.reconnect()
        #expect(!model.isMuted, "the key is still down")
    }

    @Test func pushToTalkGivesTheMuteBackWhenTheMicIsBack() {
        model.setShortcut(talkKey, for: .pushToTalk)
        model.settings.pushToTalkIsOn = true
        mic.state = MicAudioState()
        model.settings.pushToTalkIsOn = false
        #expect(model.settings.mutedBeforePushToTalk == false, "nothing to give it back to yet")
        var back = MicAudioState.demo
        back.isMuted = true
        mic.state = back
        #expect(!model.isMuted, "macOS had kept the mute of push to talk")
        #expect(model.settings.mutedBeforePushToTalk == nil)
    }

    @Test func quittingWithoutTheMicRemembersTheMute() {
        model.setShortcut(talkKey, for: .pushToTalk)
        model.settings.pushToTalkIsOn = true
        mic.state = MicAudioState()
        model.stop()
        #expect(model.settings.mutedBeforePushToTalk == false)
    }

    @Test func aLostKeyUpDoesNotLeaveTheMicOpen() {
        model.setShortcut(talkKey, for: .pushToTalk)
        model.settings.pushToTalkIsOn = true
        hotKeys.onPress?(.pushToTalk)
        #expect(model.isHoldingToTalk)
        model.screenChanged(isAsleep: true)
        #expect(model.isMuted)
        hotKeys.onPress?(.pushToTalk)
        model.activeRecorder = UUID()
        #expect(model.isMuted)
        #expect(!model.isHoldingToTalk)
    }

    @Test func anotherUserGetsTheMicWithoutOurSettings() {
        model.setShortcut(talkKey, for: .pushToTalk)
        model.settings.pushToTalkIsOn = true
        model.userChanged(isInFront: false)
        #expect(mic.state.isMuted == false)
        #expect(mic.isStopped)
        let count = driver.shown.count
        model.userChanged(isInFront: true)
        #expect(!mic.isStopped)
        #expect(mic.state.isMuted == true)
        #expect(driver.shown.count > count, "the light has to be sent again")
    }

    @Test func unmutingByHandEndsPushToTalk() {
        model.setShortcut(talkKey, for: .pushToTalk)
        model.settings.pushToTalkIsOn = true
        model.toggleMute()
        #expect(!model.isMuted)
        #expect(!model.settings.pushToTalkIsOn)
    }

    @Test func removingTheKeyEndsPushToTalk() {
        model.setShortcut(talkKey, for: .pushToTalk)
        model.settings.pushToTalkIsOn = true
        model.setShortcut(nil, for: .pushToTalk)
        #expect(!model.settings.pushToTalkIsOn)
        #expect(!model.isMuted)
    }

    @Test func quittingGivesTheMicBack() {
        model.setShortcut(talkKey, for: .pushToTalk)
        model.settings.pushToTalkIsOn = true
        model.stop()
        #expect(mic.state.isMuted == false)
        #expect(mic.isStopped)
        #expect(model.settings.mutedBeforePushToTalk == nil)
        #expect(model.settings.pushToTalkIsOn, "it comes back with the next start")
    }

    @Test func meteringRunsOnlyWhenSomethingShowsIt() async throws {
        #expect(!mic.isMetering)
        model.tab = .sound
        #expect(!mic.isMetering, "the window is not visible")
        model.mainWindowChanged(isOpen: true, isVisible: true)
        #expect(mic.isMetering)
        model.tab = .light
        #expect(!mic.isMetering)

        let voice = LightScene.builtIn.first { $0.needsVoiceLevel }!
        model.select(voice)
        #expect(mic.isMetering)
        model.mainWindowChanged(isOpen: false, isVisible: false)
        #expect(!mic.isMetering, "no window and no light to show it")
        driver.send(.live(DemoLightDriver.mic))
        for _ in 0..<100 where !mic.isMetering { try await Task.sleep(for: .milliseconds(10)) }
        #expect(mic.isMetering)
        model.screenChanged(isAsleep: true)
        #expect(!mic.isMetering, "nobody is there")
        mic.state.listeners = [ListeningApp(name: "Zoom", bundleID: "us.zoom.xos")]
        #expect(mic.isMetering, "somebody talks in front of a dark screen")
        model.screenChanged(isAsleep: false)
        mic.state.isMuted = true
        #expect(!mic.isMetering, "the muted light does not follow the voice")
    }

    @Test func noMeteringWithoutPermission() {
        mic.permission = .denied
        model.refreshSystemState()
        model.mainWindowChanged(isOpen: true, isVisible: true)
        model.tab = .sound
        #expect(!mic.isMetering)
    }

    @Test func micCheckAsksForPermissionFirst() async {
        mic.permission = .notAsked
        model.refreshSystemState()
        await model.startMicCheck()
        #expect(model.permission == .granted)
        #expect(model.micCheck == .recording(secondsLeft: 5))
        #expect(mic.isMetering)
    }

    // MARK: Shortcuts and links

    @Test func shortcuts() {
        let mute = KeyShortcut(keyCode: 46, modifiers: [.control, .option])
        model.setShortcut(mute, for: .toggleMute)
        #expect(model.problem(with: mute, for: .toggleLight) == .usedBy(.toggleMute))
        #expect(model.problem(with: mute, for: .toggleMute) == nil)
        #expect(model.problem(with: KeyShortcut(keyCode: 46, modifiers: []), for: .toggleLight) == .needsModifier)
        hotKeys.onPress?(.toggleMute)
        #expect(model.isMuted)
        hotKeys.onPress?(.toggleLight)
        #expect(!model.settings.lightIsOn)
        model.activeRecorder = UUID()
        #expect(hotKeys.registered.isEmpty)
        model.activeRecorder = nil
        #expect(hotKeys.registered == [.toggleMute: mute])
    }

    @Test func links() {
        model.settings.lightIsOn = false
        model.perform(.scene(name: "Storm"))
        #expect(model.currentScene.name == "Storm")
        #expect(model.settings.lightIsOn)
        model.perform(.scene(name: "No such scene"))
        #expect(model.currentScene.name == "Storm")
        model.perform(.light(.toggle))
        #expect(!model.settings.lightIsOn)
        model.perform(.mute)
        model.perform(.mute)
        #expect(model.isMuted)
    }

    @Test func aMuteLinkThatStartsTheAppIsNotLost() {
        let mic = FakeMic()
        mic.state = MicAudioState()
        let model = AppModel(driver: driver, audio: mic, store: Store(folder: nil), system: .demo(), version: AppVersion("1.0")!)
        model.perform(.mute)
        model.start()
        #expect(mic.mutes.isEmpty)
        mic.state = .demo
        #expect(mic.mutes == [true])
        mic.reconnect()
        #expect(mic.mutes == [true], "only once")
    }

    @Test func worksWithoutAnyIcon() {
        var icons: [Bool] = []
        let system = SystemServices.demo { icons.append($0) }
        let model = AppModel(driver: driver, audio: mic, store: Store(folder: nil), system: system, version: AppVersion("1.0")!)
        model.start()
        model.settings.showsMenuBarIcon = false
        model.settings.keepsDockIcon = false
        #expect(!model.settings.showsMenuBarIcon && !model.settings.keepsDockIcon)
        #expect(icons.last == false)
        model.prepareToShowWindow()
        #expect(icons.last == true, "without it the window would open behind the others")
    }

    @Test func ownScenesAreDeletedOnlyAfterAQuestion() {
        let own = model.library.duplicate(model.currentScene.id)!
        model.delete(own)
        #expect(model.sceneToDelete == own)
        #expect(model.library.scenes.contains(own))
        model.confirmDeletion()
        #expect(model.sceneToDelete == nil)
        #expect(!model.library.scenes.contains(own))
        model.delete(LightScene.builtIn[2])
        #expect(model.sceneToDelete == nil)
        #expect(!model.library.scenes.contains(LightScene.builtIn[2]))
    }

    @Test func dockIconStaysWhileTheWindowIsOpen() {
        var icons: [Bool] = []
        let system = SystemServices.demo { icons.append($0) }
        let model = AppModel(driver: driver, audio: mic, store: Store(folder: nil), system: system, version: AppVersion("1.0")!)
        model.start()
        model.mainWindowChanged(isOpen: true, isVisible: true)
        model.settings.keepsDockIcon = false
        #expect(icons.last == true)
        model.mainWindowChanged(isOpen: false, isVisible: false)
        #expect(icons.last == false)
    }
}
