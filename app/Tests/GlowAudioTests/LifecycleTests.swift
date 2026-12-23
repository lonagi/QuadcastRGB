// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import GlowCore
import Testing
@testable import GlowAudio

@MainActor
struct LifecycleTests {
    @Test func unplugAndReplugWithNewIds() {
        let rig = Rig()
        rig.start()
        rig.unplug()
        #expect(!rig.service.state.isPresent)
        #expect(rig.service.state.name.isEmpty && rig.service.state.gain == nil && rig.service.state.isMuted == nil)
        rig.plugIn(input: 190, output: 191)
        rig.scheduler.settle()
        #expect(rig.service.state.isPresent)
        #expect(rig.service.state.headphones != nil)
        rig.service.setGain(0.5)
        #expect(rig.hal.float(.gain(1), of: 190) == 0.5)
    }

    @Test func theHeadphoneSideMayComeAndGo() {
        let rig = Rig(connected: false)
        rig.plugIn(output: nil)
        rig.start()
        rig.service.setMetering(true)
        #expect(rig.service.state.headphones == nil)

        rig.addVolume(180, kAudioObjectPropertyScopeOutput, 0.5, decibels: -20)
        rig.addDevice(180, name: "HyperX QuadCast S", uid: "AppleUSBAudioEngine:HP, Inc:HyperX QuadCast S:4103:1",
                      streams: [kAudioObjectPropertyScopeOutput])
        rig.scheduler.settle()
        #expect(rig.service.state.headphones?.value == 0.5)

        rig.unplug(180)
        #expect(rig.service.state.headphones == nil)
        #expect(rig.service.state.isPresent)
        #expect(rig.meter.starts == 1, "the level went on all the time")
    }

    @Test func controlsThatArriveLateAreFound() {
        let rig = Rig(connected: false)
        rig.service.lockedGain = 0.5
        rig.start()
        rig.addDevice(300, name: "HyperX DuoCast", uid: "duo:1", streams: [kAudioObjectPropertyScopeInput])
        rig.scheduler.settle()
        #expect(rig.service.state.gain == nil)
        rig.addVolume(300, kAudioObjectPropertyScopeInput, 1, decibels: 7)
        rig.scheduler.advance(by: 1.5)
        #expect(rig.service.state.gain?.value == 0.5)
        rig.scheduler.advance(by: 5)
        #expect(rig.scheduler.plannedCount == 0, "one look, no polling")
    }

    /// coreaudiod restarts: all ids are new and the old listeners are dead.
    @Test func survivesARestartOfTheAudioService() {
        let rig = Rig()
        rig.addProcess(501, pid: 1, bundleID: "a", records: [186])
        rig.start()
        rig.service.setMetering(true)
        let listeners = rig.hal.listenerCount

        for id: AudioObjectID in [180, 186, 501] { rig.hal.remove(id) }
        rig.hal.putSilently(.ids([Rig.builtIn]), .devices, of: .system)
        rig.hal.putSilently(.ids([]), .processes, of: .system)
        rig.hal.notify(.serviceRestarted)
        rig.scheduler.settle()
        #expect(!rig.service.state.isPresent)
        #expect(rig.meter.device == nil)

        rig.plugIn(input: 90, output: 91)
        rig.addProcess(700, pid: 1, bundleID: "a", records: [90])
        rig.scheduler.advance(by: 2)
        #expect(rig.service.state.isPresent)
        #expect(rig.service.state.listeners.count == 1)
        #expect(rig.meter.device == 90)
        #expect(rig.hal.listenerCount == listeners, "each listener exists once")
    }

    /// Whoever keeps the mic muted has to hear about every moment in which it may have forgotten that.
    @Test func everyReturnOfTheMicIsReported() {
        let rig = Rig()
        rig.start()
        var last = rig.service.state.connection
        func hasGoneUp() -> Bool {
            defer { last = rig.service.state.connection }
            return rig.service.state.connection > last
        }
        rig.service.setMuted(true)
        #expect(!hasGoneUp())
        rig.service.macDidWake()
        #expect(hasGoneUp(), "same id after sleep")

        // Another one takes its place before the app gets to look.
        for id: AudioObjectID in [180, 186] { rig.hal.remove(id) }
        rig.hal.putSilently(.ids([Rig.builtIn]), .devices, of: .system)
        rig.plugIn(input: 190, output: 191)
        rig.scheduler.settle()
        #expect(rig.service.state.isMuted == false)
        #expect(hasGoneUp())
    }

    @Test func aLateMuteControlIsReported() {
        let rig = Rig(connected: false)
        rig.start()
        rig.addDevice(300, name: "HyperX DuoCast", uid: "duo:1", streams: [kAudioObjectPropertyScopeInput])
        rig.scheduler.settle()
        let before = rig.service.state.connection
        #expect(rig.service.state.isMuted == nil)
        rig.hal.put(.number(0), .mute(kAudioObjectPropertyScopeInput), of: 300, settable: true)
        rig.scheduler.advance(by: 1.5)
        #expect(rig.service.state.isMuted == false)
        #expect(rig.service.state.connection > before)
    }

    @Test func theMacMaySleepWhileTheAppListens() {
        let rig = Rig()
        rig.service.start()
        #expect(rig.hal.writes(to: .sleepingIsAllowed) == [.number(1)])
    }

    @Test func aSilentMeterGetsASecondTry() {
        let rig = Rig()
        rig.service.setMetering(true)
        rig.service.start()
        #expect(rig.meter.starts == 1)
        rig.scheduler.advance(by: 5)
        #expect(rig.meter.starts == 2, "once, not for ever")
    }

    @Test func readsEverythingAgainAfterSleep() {
        let rig = Rig()
        rig.start()
        rig.service.setMetering(true)
        rig.hal.putSilently(.float(0.25), .gain(1), of: 186)
        rig.hal.putSilently(.float(0.25), .gain(2), of: 186)
        rig.hal.putSilently(.number(1), .mute(kAudioObjectPropertyScopeInput), of: 186)
        rig.hal.putSilently(.number(186), .defaultInput, of: .system)
        rig.service.macDidWake()
        #expect(rig.service.state.gain?.value == 0.25)
        #expect(rig.service.state.isMuted == true)
        #expect(rig.service.state.isDefaultInput)
        #expect(rig.meter.starts == 2, "audio starts over")
        #expect(rig.meter.device == 186)
    }

    @Test func stopLetsGoOfEverything() {
        let rig = Rig()
        rig.service.keepsDefaultInput = true
        rig.service.lockedGain = 0.5
        rig.addProcess(501, pid: 1, records: [186])
        rig.start()
        rig.service.setMetering(true)
        rig.service.startMicCheck()
        rig.service.stop()
        #expect(rig.hal.listenerCount == 0)
        #expect(rig.scheduler.plannedCount == 0)
        #expect(rig.meter.device == nil)
        #expect(rig.recorder.device == nil)
        #expect(!rig.service.state.isPresent)
        #expect(rig.service.micCheck == .idle)

        rig.service.start()
        rig.scheduler.advance(by: 2)
        #expect(rig.service.state.isPresent, "and it can start again")
        #expect(rig.meter.device == 186)
    }

    @Test func startTwiceIsStartOnce() {
        let rig = Rig()
        rig.start()
        let listeners = rig.hal.listenerCount
        rig.service.start()
        #expect(rig.hal.listenerCount == listeners)
    }

    // MARK: Level

    @Test func neverListensWithoutPermission() async {
        let rig = Rig()
        rig.permission.status = .notAsked
        rig.start()
        rig.service.setMetering(true)
        #expect(rig.meter.starts == 0)

        rig.permission.answer = false
        #expect(await rig.service.requestPermission() == false)
        #expect(rig.service.permission == .denied)
        #expect(rig.meter.starts == 0)

        rig.permission.answer = true
        #expect(await rig.service.requestPermission())
        #expect(rig.meter.device == 186, "the wish was remembered")
        #expect(rig.meter.keepSeconds == 0)
    }

    @Test func permissionAloneStartsNothing() async {
        let rig = Rig()
        rig.start()
        _ = await rig.service.requestPermission()
        #expect(rig.meter.starts == 0)
    }

    @Test func meteringFollowsTheMic() {
        let rig = Rig()
        rig.start()
        rig.service.setMetering(true)
        rig.service.setMetering(true)
        #expect(rig.meter.starts == 1)
        rig.unplug()
        #expect(rig.meter.device == nil)
        rig.plugIn(input: 190, output: 191)
        rig.scheduler.settle()
        #expect(rig.meter.device == 190)
        rig.service.setMetering(false)
        #expect(rig.meter.device == nil)
    }

    @Test func levelComesFromTheMeter() {
        let rig = Rig()
        rig.meter.reading.level = 0.7
        #expect(rig.service.level() == 0.7)
    }
}
