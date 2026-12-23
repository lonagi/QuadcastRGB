// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// The bytes one frame consists of: the header, then the colours. Protocol by Ors1mer's quadcastrgb.
/// The mic shows a frame only for a moment and stores nothing, so frames have to keep coming.
public enum LightPackets {
    public static let length = 64

    /// The control request (HID "set report") that carries each packet.
    public static let requestType: UInt8 = 0x21
    public static let request: UInt8 = 0x09
    public static let value: UInt16 = 0x0300
    public static let index: UInt16 = 0

    /// Announces one packet of colours.
    public static let header = packet([0: 0x04, 1: 0xF2, 8: 0x01])

    public static func data(for frame: LightFrame) -> [UInt8] {
        packet([
            0: 0x81, 1: frame.top.red, 2: frame.top.green, 3: frame.top.blue,
            4: 0x81, 5: frame.bottom.red, 6: frame.bottom.green, 7: frame.bottom.blue,
        ])
    }

    private static func packet(_ bytes: KeyValuePairs<Int, UInt8>) -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: length)
        for (offset, byte) in bytes { packet[offset] = byte }
        return packet
    }
}
