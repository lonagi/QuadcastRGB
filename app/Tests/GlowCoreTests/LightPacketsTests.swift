// SPDX-License-Identifier: GPL-2.0-only
import Testing
@testable import GlowCore

struct LightPacketsTests {
    @Test func headerBytes() {
        var expected = [UInt8](repeating: 0, count: 64)
        expected[0] = 0x04
        expected[1] = 0xF2
        expected[8] = 0x01
        #expect(LightPackets.header == expected)
    }

    @Test func dataBytes() {
        var expected = [UInt8](repeating: 0, count: 64)
        expected.replaceSubrange(0..<8, with: [0x81, 0x11, 0x22, 0x33, 0x81, 0x44, 0x55, 0x66])
        let frame = LightFrame(top: RGB(0x11, 0x22, 0x33), bottom: RGB(0x44, 0x55, 0x66))
        #expect(LightPackets.data(for: frame) == expected)
    }

    @Test func darkFrameIsStillAFrame() {
        let packet = LightPackets.data(for: .off)
        #expect(packet.count == 64)
        #expect(packet[0] == 0x81 && packet[4] == 0x81)
        #expect(packet.reduce(0) { $0 + Int($1) } == 0x81 * 2)
    }

    @Test func requestIsHIDSetReport() {
        #expect(LightPackets.requestType == 0x21)
        #expect(LightPackets.request == 0x09)
        #expect(LightPackets.value == 0x0300)
        #expect(LightPackets.index == 0)
    }
}
