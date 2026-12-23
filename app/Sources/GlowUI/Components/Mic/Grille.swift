// SPDX-License-Identifier: GPL-2.0-only
import CoreGraphics
import GlowCore
import SwiftUI

/// The honeycomb: where its holes are and how much of each zone's light comes through them.
enum Grille {
    struct Hole {
        /// Height on the body, before the camera's tilt.
        var y: CGFloat
        var angle: CGFloat
        /// 1 looks straight at the viewer, 0 is seen edge-on.
        var facing: CGFloat
        /// Holes are not all equally clean: 0.92...1.
        var clarity: Double

        /// The six corners lie on the round skin, so holes at the sides get narrow like the real ones.
        func path(scale: CGFloat = 1, offset: CGSize = .zero) -> Path {
            let reach = Grille.holeRadius * scale
            return MicShape.closed((0..<6).map { corner in
                let turn = CGFloat(corner) * .pi / 3
                let point = MicShape.point(angle: min(max(angle + reach * sin(turn) / MicShape.radius, -.pi / 2), .pi / 2), y: y - reach * cos(turn))
                return CGPoint(x: point.x + offset.width, y: point.y + offset.height)
            })
        }

        /// The part of the hole you can look through. From the side the thickness of the metal hides some of it.
        var opening: Path { path(scale: 0.8 + 0.12 * facing, offset: CGSize(width: -0.9 * sin(angle), height: 0.25)) }
    }

    private static let rows = 23
    private static let columns = 42
    /// From the middle to a corner.
    fileprivate static let holeRadius: CGFloat = 4.25

    static let holes: [Hole] = {
        var holes: [Hole] = []
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        let first = MicShape.grilleTop + holeRadius + 0.6, last = MicShape.grilleBottom - holeRadius - 0.6
        for row in 0..<rows {
            let y = first + (last - first) * CGFloat(row) / CGFloat(rows - 1)
            for column in 0..<columns {
                let angle = (CGFloat(column) + (row.isMultiple(of: 2) ? 0.5 : 0)) / CGFloat(columns) * 2 * .pi - .pi
                let facing = cos(angle)
                guard facing > 0.05 else { continue }
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                holes.append(Hole(y: y, angle: angle, facing: facing, clarity: 0.92 + 0.08 * Double(seed >> 40 & 0xFF) / 255))
            }
        }
        return holes
    }()

    /// How much of a zone's light is at a height of the window. Each zone has its LEDs at one end and they mix in the middle.
    static func share(of zone: Zone, at y: CGFloat) -> Double {
        let part = Double((y - MicShape.grilleTop) / (MicShape.grilleBottom - MicShape.grilleTop))
        let mix = min(max((part - 0.2) / 0.6, 0), 1)
        let bottom = mix * mix * (3 - 2 * mix)
        return zone == .bottom ? bottom : 1 - bottom
    }

    static func light(of zone: Zone, at hole: Hole) -> Double {
        let part = Double((hole.y - MicShape.grilleTop) / (MicShape.grilleBottom - MicShape.grilleTop))
        // A little brighter near the LEDs at both ends.
        let along = 0.95 + 0.05 * pow(abs(2 * part - 1), 1.6)
        let across = pow(Double(hole.facing), 0.4)
        return share(of: zone, at: hole.y) * along * across * hole.clarity
    }
}
