// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import Testing
@testable import GlowAudio

@MainActor
struct MicFinderTests {
    let input = kAudioObjectPropertyScopeInput
    let output = kAudioObjectPropertyScopeOutput

    @Test func pairsBothHalvesOfTheMic() {
        let mic = MicFinder.find(in: Rig().hal, current: nil)
        #expect(mic == MicDevices(
            name: "HyperX QuadCast S", uid: "AppleUSBAudioEngine:HP, Inc:HyperX QuadCast S:4103:2", input: 186, output: 180))
    }

    @Test func worksWithoutTheHeadphoneSide() {
        let rig = Rig(connected: false)
        rig.plugIn(output: nil)
        let mic = MicFinder.find(in: rig.hal, current: nil)
        #expect(mic?.input == 186)
        #expect(mic?.output == nil)
    }

    @Test func ignoresOtherMicsAndVirtualCopies() {
        let rig = Rig(connected: false)
        rig.addDevice(300, name: "HyperX QuadCast S", uid: "aggregate", transport: kAudioDeviceTransportTypeAggregate, streams: [input])
        rig.addDevice(301, name: "Blue Yeti", uid: "yeti:1", streams: [input])
        #expect(MicFinder.find(in: rig.hal, current: nil) == nil)
        rig.addDevice(302, name: "HyperX DuoCast", uid: "duo:1", streams: [input])
        #expect(MicFinder.find(in: rig.hal, current: nil)?.input == 302)
    }

    @Test func anOutputWithoutAMicIsNoMic() {
        let rig = Rig(connected: false)
        rig.addDevice(180, name: "HyperX QuadCast S", uid: "a:1", streams: [output])
        #expect(MicFinder.find(in: rig.hal, current: nil) == nil)
    }

    @Test func oneDeviceCanBeBoth() {
        let rig = Rig(connected: false)
        rig.addDevice(300, name: "HyperX DuoCast", uid: "duo:1", streams: [input, output])
        #expect(MicFinder.find(in: rig.hal, current: nil)?.output == 300)
    }

    @Test func withTwoMicsKeepsTheCurrentOneThenPrefersTheDefault() {
        let rig = Rig()
        rig.plugIn(input: 286, output: 280, port: 9999)
        let first = MicFinder.find(in: rig.hal, current: nil)
        #expect(first?.input == 186)
        #expect(first?.output == 180)
        rig.hal.put(.number(286), .defaultInput)
        let second = MicFinder.find(in: rig.hal, current: nil)
        #expect(second?.input == 286)
        #expect(second?.output == 280)
        #expect(MicFinder.find(in: rig.hal, current: first?.uid)?.input == 186)
    }

    @Test func pairsByModelOnlyWhenThereIsNoDoubt() {
        let rig = Rig(connected: false)
        rig.addDevice(180, name: "HyperX QuadCast S", uid: "x:1", model: "M", streams: [output])
        rig.addDevice(186, name: "HyperX QuadCast S", uid: "y:2", model: "M", streams: [input])
        #expect(MicFinder.find(in: rig.hal, current: nil)?.output == 180)
        rig.addDevice(286, name: "HyperX QuadCast S", uid: "z:2", model: "M", streams: [input])
        #expect(MicFinder.find(in: rig.hal, current: nil)?.output == nil)
    }
}
