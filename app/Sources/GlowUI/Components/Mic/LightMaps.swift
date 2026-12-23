// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// Where the light of one zone lands, drawn in white. Light adds up, so the picture of any colour is
/// the unlit mic plus these maps, each multiplied by the colour of its zone. Nothing has to be drawn again.
enum LightMaps {
    /// Light coming through the holes and catching the parts around them.
    static func drawMic(_ zone: Zone, in context: inout GraphicsContext) {
        drawGlow(zone, in: context)
        drawHoles(zone, in: context)
        // Below the window the lower zone is close and the upper one far away.
        let light = zone == .bottom ? 1.0 : 0.4
        drawShockMount(light, in: context)
        drawStand(light, in: context)
    }

    /// The hottest part of the holes: tinted almost white, the way a camera sees an LED.
    static func drawCore(_ zone: Zone, in context: inout GraphicsContext) {
        for hole in Grille.holes {
            // Only in the middle of the round body and near the LEDs, so the window keeps its shape.
            let light = Grille.light(of: zone, at: hole) * pow(Double(hole.facing), 1.6)
            guard light > 0.02 else { continue }
            context.fill(hole.path(scale: 0.74), with: .color(.white.opacity(0.8 * light * light)))
        }
    }

    private static func drawHoles(_ zone: Zone, in context: GraphicsContext) {
        for hole in Grille.holes {
            let light = Grille.light(of: zone, at: hole)
            guard light > 0.004 else { continue }
            // The walls of the hole are lit too, just less.
            context.fill(hole.path(), with: .color(.white.opacity(light * 0.3)))
            context.fill(hole.opening, with: .color(.white.opacity(light)))
        }
    }

    /// Light scattered in the honeycomb itself and in the air around it.
    private static func drawGlow(_ zone: Zone, in context: GraphicsContext) {
        context.drawLayer { layer in
            layer.clip(to: MicShape.body)
            layer.opacity = 0.2
            layer.addFilter(.blur(radius: 6))
            drawHoles(zone, in: layer)
        }
        context.drawLayer { layer in
            layer.opacity = 0.3
            layer.addFilter(.blur(radius: 15))
            drawHoles(zone, in: layer)
        }
    }

    private static func drawShockMount(_ light: Double, in context: GraphicsContext) {
        // What sticks out from the body looks up into the light.
        for lug in MicHardware.lugs(MicShape.clamps[0]) {
            let box = lug.boundingRect
            context.fill(lug, with: .linearGradient(
                Gradient(colors: [.white.opacity(0.42 * light), .white.opacity(0)]), startPoint: CGPoint(x: 0, y: box.minY), endPoint: CGPoint(x: 0, y: box.minY + 9)
            ))
            context.fill(Path(CGRect(x: box.minX + 1.5, y: box.minY, width: box.width - 3, height: 1.2)), with: .color(.white.opacity(0.8 * light)))
        }
        let plate = MicShape.frontArc(y: MicShape.clamps[0].lowerBound + 0.7, radius: MicShape.radius + 2, from: -41, to: 41)
        context.stroke(MicShape.open(plate), with: middle(0.6 * light, radius: 46), lineWidth: 1.2)

        // The near side of the rings hides what is behind it.
        var past = context
        for ring in MicHardware.Ring.all { past.clip(to: ring.face, options: .inverse) }
        for clamp in MicShape.clamps { for side in [-1.0, 1.0] { past.clip(to: MicHardware.hook(clamp, side: side), options: .inverse) } }
        for (index, cord) in MicHardware.cords.enumerated() {
            let share = index % 4 < 2 ? 0.55 : 0.16
            past.stroke(cord.line.offsetBy(dx: cord.start.x == cord.end.x ? 0 : -0.6, dy: -0.8), with: .linearGradient(
                Gradient(colors: [.white.opacity(share * light), .white.opacity(share * light * 0.5)]), startPoint: cord.start, endPoint: cord.end
            ), style: StrokeStyle(lineWidth: MicHardware.cordWidth * 0.62, lineCap: .round))
        }

        for (ring, share) in zip(MicHardware.Ring.all, [1.0, 0.42]) {
            var behind = past
            behind.clip(to: MicShape.body, options: .inverse)
            behind.fill(ring.farLip, with: middle(0.5 * light * share, radius: MicShape.ringRadius, sides: 0.5))
            behind.fill(ring.lining, with: middle(0.2 * light * share, radius: MicShape.ringRadius, sides: 0.5))
            context.fill(ring.nearLip, with: middle(0.4 * light * share, radius: MicShape.ringRadius, sides: 0.5))
            context.stroke(ring.upperEdge, with: middle(0.85 * light * share, radius: MicShape.ringRadius, sides: 0.55), lineWidth: 1.2)
            context.drawLayer { layer in
                layer.clip(to: ring.face)
                layer.fill(ring.face, with: .linearGradient(
                    Gradient(colors: [.white.opacity(0.2 * light * share), .white.opacity(0)]), startPoint: CGPoint(x: 0, y: ring.top), endPoint: CGPoint(x: 0, y: ring.bottom)
                ))
            }
        }
        for spacer in MicHardware.spacers {
            let box = spacer.boundingRect
            // The side that faces the body.
            past.fill(Path(CGRect(x: box.midX > 0 ? box.minX : box.maxX - 1.2, y: box.minY, width: 1.2, height: box.height)), with: .color(.white.opacity(0.2 * light)))
        }
    }

    /// Stand and cable get what comes past the rings and back from the desk.
    private static func drawStand(_ light: Double, in context: GraphicsContext) {
        var foot = context
        foot.clip(to: MicHardware.post, options: .inverse)
        foot.fill(MicHardware.baseTop, with: .linearGradient(
            Gradient(stops: [
                .init(color: .white.opacity(0.34 * light), location: 0), .init(color: .white.opacity(0.34 * light), location: 0.14),
                .init(color: .white.opacity(0.1 * light), location: 0.38), .init(color: .white.opacity(0.1 * light), location: 0.62),
                .init(color: .white.opacity(0.34 * light), location: 0.86), .init(color: .white.opacity(0.34 * light), location: 1),
            ]),
            startPoint: CGPoint(x: -MicShape.baseRadius, y: 0), endPoint: CGPoint(x: MicShape.baseRadius, y: 0)
        ))
        context.stroke(
            MicShape.open(MicShape.frontArc(y: MicShape.baseY, radius: MicShape.baseRadius - 0.6)), with: middle(0.65 * light, radius: MicShape.baseRadius, sides: 1), lineWidth: 1.2
        )
        for x in [-22.6, 21.4] {
            context.fill(Path(CGRect(x: x, y: MicShape.dialBottom, width: 1.2, height: 42)), with: .linearGradient(
                Gradient(colors: [.white.opacity(0), .white.opacity(0.4 * light), .white.opacity(0.2 * light)]),
                startPoint: CGPoint(x: 0, y: MicShape.dialBottom), endPoint: CGPoint(x: 0, y: MicShape.dialBottom + 42)
            ))
        }
        var behind = context
        behind.clip(to: MicHardware.baseTop, options: .inverse)
        behind.clip(to: MicHardware.post, options: .inverse)
        behind.stroke(MicHardware.cable(isPluggedIn: true).offsetBy(dx: 0, dy: -1.2), with: .color(.white.opacity(0.42 * light)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
    }

    private static func middle(_ light: Double, radius: CGFloat, sides: Double = 0.25) -> GraphicsContext.Shading {
        .linearGradient(
            Gradient(stops: [
                .init(color: .white.opacity(light * sides), location: 0), .init(color: .white.opacity(light), location: 0.36),
                .init(color: .white.opacity(light), location: 0.64), .init(color: .white.opacity(light * sides), location: 1),
            ]),
            startPoint: CGPoint(x: -radius, y: 0), endPoint: CGPoint(x: radius, y: 0)
        )
    }

    // MARK: Room

    /// Wall and desk. Soft everywhere, so it is drawn small and scaled up.
    static func drawRoom(_ zone: Zone, in context: inout GraphicsContext) {
        let room = MicShape.room
        let lampY = zone == .top ? MicShape.grilleTop + 34 : MicShape.grilleBottom - 30
        let wall = Path(CGRect(x: room.minX, y: room.minY, width: room.width, height: MicShape.deskEdge - room.minY))
        context.drawLayer { layer in
            layer.clip(to: wall)
            glow(center: CGPoint(x: 0, y: lampY), radius: CGSize(width: 440, height: 440), light: 0.4, falloff: 0.95, in: layer)
            glow(center: CGPoint(x: 0, y: lampY), radius: CGSize(width: 200, height: 210), light: 0.3, falloff: 1.4, in: layer)
        }

        let desk = Path(CGRect(x: room.minX, y: MicShape.deskEdge, width: room.width, height: room.maxY - MicShape.deskEdge))
        let light = zone == .bottom ? 1.0 : 0.42
        context.drawLayer { layer in
            layer.clip(to: desk)
            glow(center: CGPoint(x: 0, y: MicShape.baseY - 6), radius: CGSize(width: 430, height: 112), light: 0.36 * light, falloff: 1.2, in: layer)
            // The desk is polished: the light smears towards the viewer.
            glow(center: CGPoint(x: 0, y: MicShape.height + 4), radius: CGSize(width: 270, height: 104), light: 0.12 * light, falloff: 0.7, in: layer)
        }
        // The far edge of the desk catches a little.
        for (height, share) in [(CGFloat(4.4), 0.07), (1.5, 0.15)] {
            context.fill(Path(CGRect(x: -430, y: MicShape.deskEdge - height * 0.3, width: 860, height: height)), with: .radialGradient(
                Gradient(colors: [.white.opacity(share * light), .white.opacity(0)]), center: CGPoint(x: 0, y: MicShape.deskEdge), startRadius: 0, endRadius: 370
            ))
        }
    }

    private static func glow(center: CGPoint, radius: CGSize, light: Double, falloff: Double, in context: GraphicsContext) {
        var layer = context
        layer.translateBy(x: center.x, y: center.y)
        layer.scaleBy(x: 1, y: radius.height / radius.width)
        let stops = (0...16).map { step -> Gradient.Stop in
            let distance = Double(step) / 16
            // Smooth to zero at the rim, so no edge can be seen.
            let value = pow(1 - distance * distance, 2) / (1 + distance * distance * 6 * falloff)
            return .init(color: .white.opacity(light * value), location: distance)
        }
        layer.fill(
            Path(ellipseIn: CGRect(x: -radius.width, y: -radius.width, width: radius.width * 2, height: radius.width * 2)),
            with: .radialGradient(Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: radius.width)
        )
    }
}
