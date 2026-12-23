// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import GlowCore
import Testing
@testable import GlowAudio

@MainActor
struct ControlsTests {
    let input = kAudioObjectPropertyScopeInput
    let output = kAudioObjectPropertyScopeOutput
    let playThrough = kAudioObjectPropertyScopePlayThrough

    @Test func readsEverythingTheMicHas() {
        let rig = Rig()
        rig.start()
        var expected = MicAudioState()
        expected.isPresent = true
        expected.connection = rig.service.state.connection
        expected.name = "HyperX QuadCast S"
        expected.gain = LevelControl(value: 1, decibels: 7)
        expected.isMuted = false
        expected.monitorIsOn = false
        expected.monitorLevel = LevelControl(value: 0.875, decibels: -9)
        expected.headphones = LevelControl(value: 0.8125, decibels: -6.625)
        #expect(rig.service.state == expected)
    }

    @Test func missingControlsAreNil() {
        let rig = Rig(connected: false)
        rig.addDevice(300, name: "HyperX DuoCast", uid: "duo:1", streams: [input])
        rig.hal.put(.float(0.5), .volume(input, 0), of: 300)
        rig.start()
        #expect(rig.service.state.isPresent)
        #expect(rig.service.state.gain == nil, "a volume that can not be changed is no control")
        #expect(rig.service.state.isMuted == nil)
        #expect(rig.service.state.monitorIsOn == nil)
        #expect(rig.service.state.monitorLevel == nil)
        #expect(rig.service.state.headphones == nil)
        rig.service.setGain(0.5)
        rig.service.setMuted(true)
        rig.service.setMonitor(on: true)
        rig.service.setHeadphones(0.5)
        #expect(rig.hal.writes.isEmpty)
    }

    @Test func prefersTheMainElement() {
        let rig = Rig(connected: false)
        rig.addDevice(300, name: "HyperX DuoCast", uid: "duo:1", streams: [input])
        for element in UInt32(0)...2 { rig.hal.put(.float(0.5), .volume(input, element), of: 300, settable: true) }
        rig.start()
        rig.service.setGain(0.25)
        #expect(rig.hal.writes.map(\.key.property) == [.volume(input, 0)])
    }

    @Test func writesReachBothChannelsOfTheRightDevice() {
        let rig = Rig()
        rig.start()
        rig.service.setGain(0.5)
        rig.service.setMonitorLevel(0.25)
        rig.service.setHeadphones(2)
        rig.service.setMuted(true)
        rig.service.setMonitor(on: true)
        #expect(rig.hal.writes.map(\.key) == [
            .init(object: 186, property: .volume(input, 1)), .init(object: 186, property: .volume(input, 2)),
            .init(object: 186, property: .volume(playThrough, 1)), .init(object: 186, property: .volume(playThrough, 2)),
            .init(object: 180, property: .volume(output, 1)), .init(object: 180, property: .volume(output, 2)),
            .init(object: 186, property: .mute(input)), .init(object: 186, property: .mute(playThrough)),
        ])
        #expect(rig.hal.writes.map(\.value) == [
            .float(0.5), .float(0.5), .float(0.25), .float(0.25), .float(1), .float(1), .number(1), .number(0),
        ])
        #expect(rig.service.state.isMuted == true)
        #expect(rig.service.state.monitorIsOn == true)
    }

    @Test func nonsenseIsNotWritten() {
        let rig = Rig()
        rig.start()
        rig.service.setGain(.nan)
        #expect(rig.hal.writes.isEmpty)
        rig.service.setGain(-3)
        #expect(rig.hal.writes(to: .gain(1)) == [.float(0)])
    }

    @Test func showsChangesMadeElsewhere() {
        let rig = Rig()
        rig.start()
        rig.someoneSetsGain(0.5)
        #expect(rig.service.state.gain?.value == 0.5)
        #expect(rig.changes == 1, "two channels, one change")
        rig.hal.put(.number(1), .mute(input), of: 186)
        rig.scheduler.settle()
        #expect(rig.service.state.isMuted == true)
        #expect(rig.changes == 2)
    }

    /// The device answers 80 ms late while the finger moves on.
    @Test func sliderNeverJumpsBackDuringADrag() {
        let rig = Rig()
        rig.hal.answerDelay = 0.08
        rig.start()
        for step in 1...60 {
            let value = 1 - Double(step) / 100
            rig.service.setGain(value)
            #expect(rig.service.state.gain?.value == value)
            rig.scheduler.advance(by: 1.0 / 120)
            #expect(rig.service.state.gain?.value == value)
        }
        rig.scheduler.advance(by: 2)
        #expect(rig.service.state.gain?.value == 0.4)
        #expect(abs(Double(rig.gain ?? 0) - 0.4) < 0.0001, "the last position always reaches the mic")
        let writes = rig.hal.writes(to: .gain(1)).count
        #expect(writes < 25, "half a second of dragging, got \(writes) writes")
    }

    @Test func roundingByTheDeviceDoesNotMoveTheSlider() {
        let rig = Rig()
        rig.hal.rounding = { ($0 * 15).rounded() / 15 }
        rig.start()
        rig.service.setGain(0.5)
        rig.scheduler.advance(by: 5)
        #expect(rig.service.state.gain?.value == 0.5)
        rig.hal.notify(.gain(1), of: 186)
        rig.scheduler.settle()
        #expect(rig.service.state.gain?.value == 0.5)
        rig.someoneSetsGain(0.6)
        #expect(abs((rig.service.state.gain?.value ?? 0) - 0.6) < 0.0001)
    }

    @Test func aRefusedChangeIsTakenBack() {
        let rig = Rig()
        rig.start()
        rig.hal.ignoresWrites = true
        rig.service.setGain(0.2)
        rig.service.setMuted(true)
        rig.scheduler.advance(by: 1)
        #expect(rig.service.state.gain?.value == 1)
        #expect(rig.service.state.isMuted == false)
    }

    @Test func fastMuteAndUnmuteEndsUnmuted() {
        let rig = Rig()
        rig.hal.answerDelay = 0.05
        rig.start()
        rig.service.setMuted(true)
        rig.scheduler.advance(by: 0.02)
        rig.service.setMuted(false)
        for _ in 0..<20 {
            rig.scheduler.advance(by: 0.05)
            #expect(rig.service.state.isMuted == false)
        }
    }
}
