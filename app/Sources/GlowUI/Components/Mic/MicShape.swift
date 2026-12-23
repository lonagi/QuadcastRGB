// SPDX-License-Identifier: GPL-2.0-only
import CoreGraphics
import GlowCore
import SwiftUI

/// Measurements and outlines of the QuadCast S, taken from photos of the real one.
/// In its own units: x = 0 is the axis, y = 0 the top of the mic, y grows down. The body is 124 wide.
/// The camera stands in front of it, level with the lower half of the light: parts above are seen a little
/// from below, parts under it a little from above.
enum MicShape {
    static let radius: CGFloat = 62

    /// The cap you tap to mute: a nearly flat top with round shoulders.
    static let shoulder: CGFloat = 20
    static let capSeam: CGFloat = 29.5
    /// The one window with holes. Both zones shine through it, from its upper and from its lower end.
    static let grilleTop: CGFloat = 51
    static let grilleBottom: CGFloat = 239.5
    static let grilleMiddle = (grilleTop + grilleBottom) / 2

    /// The shock mount: a clamp around the body above and below, two rings between them, elastic cords in between.
    static let clamps: [ClosedRange<CGFloat>] = [260...283, 389.5...412.5]
    static let rings: [ClosedRange<CGFloat>] = [309...320.5, 352.5...364]
    static let ringRadius: CGFloat = 117.5
    static let ringWidth: CGFloat = 19

    static let bodyBottom: CGFloat = 466
    static let dialRadius: CGFloat = 59.7
    static let dialBottom: CGFloat = 494
    static let dialCorner: CGFloat = 14

    static let deskEdge: CGFloat = 474
    static let baseY: CGFloat = 553
    static let baseRadius: CGFloat = 118.5
    static let baseThickness: CGFloat = 13
    /// Where the base touches the desk, at its front.
    static let height: CGFloat = 581

    /// What the detailed drawing covers.
    static let bounds = CGRect(x: -200, y: -20, width: 400, height: 640)
    /// The part with holes, plus room for its glow.
    static let grilleBounds = CGRect(x: -80, y: 36, width: 160, height: 220)
    /// What the light in the room covers.
    static let room = CGRect(x: -700, y: -400, width: 1400, height: 1400)

    /// Height of a horizontal circle divided by its width: 0 at the height of the camera, negative above it.
    static func tilt(at y: CGFloat) -> CGFloat { (y - 215) * 0.00037 }

    /// Half the width of the body at a height.
    static func radius(at y: CGFloat) -> CGFloat {
        guard y < shoulder else { return radius }
        guard y > 0 else { return 0 }
        let crown: CGFloat = 2, flat: CGFloat = 42
        guard y > crown else { return flat * (y / crown).squareRoot() }
        let part = (shoulder - y) / (shoulder - crown)
        return flat + (radius - flat) * (1 - part * part).squareRoot()
    }

    /// Half the width of the dial, which is round at its lower edge.
    static func dialRadius(at y: CGFloat) -> CGFloat {
        let part = max(y - (dialBottom - dialCorner), 0) / dialCorner
        return dialRadius - dialCorner * (1 - (1 - min(part * part, 1)).squareRoot())
    }

    /// A point on the skin: `angle` 0 faces the viewer, +-90 degrees is the silhouette.
    static func point(angle: CGFloat, y: CGFloat, radius: CGFloat? = nil) -> CGPoint {
        let r = radius ?? self.radius(at: y)
        return CGPoint(x: r * sin(angle), y: y + r * tilt(at: y) * cos(angle))
    }

    /// The front half of a horizontal circle, from left to right.
    static func frontArc(y: CGFloat, radius: CGFloat? = nil, from start: CGFloat = -90, to end: CGFloat = 90) -> [CGPoint] {
        stride(from: start, through: end, by: (end - start) / 60).map { point(angle: $0 * .pi / 180, y: y, radius: radius) }
    }

    /// The far half of it, also from left to right.
    static func farArc(y: CGFloat, radius: CGFloat) -> [CGPoint] {
        frontArc(y: y, radius: radius).map { CGPoint(x: $0.x, y: 2 * y - $0.y) }
    }

    static func ellipse(y: CGFloat, radius: CGFloat) -> Path {
        let half = radius * abs(tilt(at: y))
        return Path(ellipseIn: CGRect(x: -radius, y: y - half, width: radius * 2, height: half * 2))
    }

    /// The skin between two heights, with curved upper and lower edges.
    static func skin(from top: CGFloat, to bottom: CGFloat) -> Path { side(from: top, to: bottom, upperRadius: radius, lowerRadius: radius) }

    /// The clickable part for a zone: its half of the light and the dark skin next to it.
    static func zone(_ zone: Zone) -> Path {
        zone == .top ? skin(from: capSeam, to: grilleMiddle) : skin(from: grilleMiddle, to: clamps[0].lowerBound)
    }

    /// Everything above a height.
    static func cap(downTo bottom: CGFloat) -> Path {
        let side = stride(from: 0, through: shoulder, by: 0.5).map { CGPoint(x: radius(at: $0), y: $0) }
        return closed(side + frontArc(y: bottom).reversed() + side.reversed().map { CGPoint(x: -$0.x, y: $0.y) })
    }

    static let sensor = cap(downTo: capSeam)
    static let body = cap(downTo: bodyBottom)
    static let grille = skin(from: grilleTop, to: grilleBottom)
    static let dial: Path = {
        // Seen from above, the round lower edge hides a part of itself: the outline is the lowest of all its circles.
        let circles = stride(from: dialBottom - dialCorner, through: dialBottom, by: 0.5)
        let lower = stride(from: -dialRadius, through: dialRadius, by: 0.5).map { x -> CGPoint in
            let lowest = circles.compactMap { y -> CGFloat? in
                let r = dialRadius(at: y)
                return abs(x) <= r ? y + tilt(at: y) * (r * r - x * x).squareRoot() : nil
            }.max()
            return CGPoint(x: x, y: lowest ?? dialBottom - dialCorner)
        }
        return closed(frontArc(y: bodyBottom, radius: dialRadius) + lower.reversed())
    }()

    /// The side of a round part that may get narrower.
    static func side(from top: CGFloat, to bottom: CGFloat, upperRadius: CGFloat, lowerRadius: CGFloat) -> Path {
        closed(frontArc(y: top, radius: upperRadius) + frontArc(y: bottom, radius: lowerRadius).reversed())
    }

    static func closed(_ points: [CGPoint]) -> Path {
        var path = open(points)
        path.closeSubpath()
        return path
    }

    static func open(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        return path
    }
}
