// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// The vector drawing turned into bitmaps once per size. While the light moves only their tint changes.
@MainActor
struct StageArt {
    struct Layer {
        var image: CGImage
        /// Where it belongs, in the mic's units.
        var rect: CGRect
    }

    struct PerZone {
        var top: Layer
        var bottom: Layer
        subscript(zone: Zone) -> Layer { zone == .top ? top : bottom }
    }

    let pixelsPerUnit: CGFloat
    let hardware: Layer
    let hardwareUnplugged: Layer
    let mic: PerZone
    let core: PerZone
    let room: PerZone

    init(pixelsPerUnit scale: CGFloat) {
        pixelsPerUnit = scale
        hardware = Self.layer(MicShape.bounds, scale) { MicHardware.draw(in: &$0, isPluggedIn: true) }
        hardwareUnplugged = Self.layer(MicShape.bounds, scale) { MicHardware.draw(in: &$0, isPluggedIn: false) }
        mic = Self.perZone { zone in Self.layer(MicShape.bounds, scale) { LightMaps.drawMic(zone, in: &$0) } }
        core = Self.perZone { zone in Self.layer(MicShape.grilleBounds, scale) { LightMaps.drawCore(zone, in: &$0) } }
        room = Self.perZone { zone in Self.layer(MicShape.room, min(scale, 1)) { LightMaps.drawRoom(zone, in: &$0) } }
    }

    private static func perZone(_ make: (Zone) -> Layer) -> PerZone { PerZone(top: make(.top), bottom: make(.bottom)) }

    private static func layer(_ rect: CGRect, _ scale: CGFloat, draw: @escaping (inout GraphicsContext) -> Void) -> Layer {
        let renderer = ImageRenderer(content: Canvas { context, _ in
            context.translateBy(x: -rect.minX, y: -rect.minY)
            draw(&context)
        }.frame(width: rect.width, height: rect.height))
        renderer.scale = scale
        guard let image = renderer.cgImage else { preconditionFailure("A drawing of a fixed size can always be rendered") }
        return Layer(image: image, rect: rect)
    }
}
