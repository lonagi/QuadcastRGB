// SPDX-License-Identifier: GPL-2.0-only
import Foundation

extension LightScene {
    /// The scenes that come with the app. The ids never change: they are how a saved selection
    /// and a restored scene are recognised.
    public static let builtIn: [LightScene] = [
        LightScene(
            id: fixedID(0x01), name: "Studio red",
            top: ZoneStyle(effect: .solid, colors: [RGB(0xFF, 0x1E, 0x0A)])
        ),
        LightScene(
            id: fixedID(0x02), name: "Tungsten",
            top: ZoneStyle(effect: .solid, colors: [RGB(0xFF, 0xA0, 0x4D)])
        ),
        LightScene(
            id: fixedID(0x03), name: "Deep water",
            top: ZoneStyle(effect: .wave, colors: [RGB(0x00, 0x38, 0xFF), RGB(0x00, 0xA2, 0xFF), RGB(0x00, 0xFF, 0xD0)], speed: 0.3)
        ),
        LightScene(
            id: fixedID(0x04), name: "Northern lights",
            top: ZoneStyle(effect: .aurora, colors: [RGB(0x00, 0xFF, 0x9C), RGB(0x00, 0xB3, 0xFF), RGB(0x5B, 0x2B, 0xFF)])
        ),
        LightScene(
            id: fixedID(0x05), name: "Campfire",
            top: ZoneStyle(effect: .candle, colors: [RGB(0xFF, 0x4A, 0x00), RGB(0xFF, 0x9A, 0x1F)])
        ),
        LightScene(
            id: fixedID(0x06), name: "Storm",
            top: ZoneStyle(effect: .lightning, colors: [RGB(0xBF, 0xD7, 0xFF)])
        ),
        LightScene(
            id: fixedID(0x07), name: "Rainbow",
            top: ZoneStyle(effect: .cycle, colors: [
                RGB(0xFF, 0x00, 0x00), RGB(0xFF, 0x00, 0x9E), RGB(0xCD, 0x00, 0xFF),
                RGB(0x2B, 0x00, 0xFF), RGB(0x00, 0x68, 0xFF), RGB(0x00, 0xFF, 0xFF),
                RGB(0x00, 0xFF, 0x67), RGB(0x32, 0xFF, 0x00), RGB(0xCE, 0xFF, 0x00),
            ])
        ),
        LightScene(
            id: fixedID(0x08), name: "Voice meter",
            top: ZoneStyle(effect: .voice, colors: [RGB(0x00, 0x33, 0x1A), RGB(0x00, 0xFF, 0x66), RGB(0xFF, 0xD0, 0x00), RGB(0xFF, 0x1E, 0x0A)])
        ),
    ]

    /// Last byte of an id that is otherwise the same for everything built in. 1...15 are scenes, from 16 on reactions.
    static func fixedID(_ number: UInt8) -> UUID {
        UUID(uuid: (0x6C, 0x0E, 0x3A, 0x52, 0x91, 0xD4, 0x4B, 0x7F, 0xA8, 0x25, 0x47, 0x4C, 0x4F, 0x57, 0x00, number))
    }
}
