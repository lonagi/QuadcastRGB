// SPDX-License-Identifier: GPL-2.0-only
import SwiftUI

/// The mic without its own light, as a dim room shows it: soft light from the upper left, a thin rim on the right.
enum MicHardware {
    static func draw(in context: inout GraphicsContext, isPluggedIn: Bool) {
        drawCable(in: context, isPluggedIn: isPluggedIn)
        drawBase(in: context)
        drawPost(in: context)
        for ring in Ring.all { drawFarSide(of: ring, in: context) }
        drawLugs(in: context)
        drawBody(in: context)
        drawClamps(in: context)
        drawCords(in: context)
        drawSpacers(in: context)
        for ring in Ring.all { drawNearSide(of: ring, in: context) }
    }

    // MARK: Body

    private static func drawBody(in context: GraphicsContext) {
        context.fill(MicShape.body, with: cylinder(radius: MicShape.radius, from: 0.035, to: 0.175))
        drawHoles(in: context)
        drawCap(in: context)
        // The lower part stands in the shadow of the rings.
        context.fill(MicShape.body, with: .linearGradient(
            Gradient(stops: [
                .init(color: .black.opacity(0), location: 0.5), .init(color: .black.opacity(0.28), location: 0.72), .init(color: .black.opacity(0.18), location: 1),
            ]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: MicShape.bodyBottom)
        ))
        context.drawLayer { layer in
            layer.clip(to: MicShape.body)
            layer.addFilter(.blur(radius: 5))
            for part in MicShape.rings + MicShape.clamps {
                layer.fill(MicShape.skin(from: part.lowerBound + 4, to: part.upperBound + 9), with: .color(.black.opacity(0.6)))
            }
        }
        context.stroke(MicShape.open(MicShape.frontArc(y: MicShape.bodyBottom - 0.5)), with: .color(.black.opacity(0.9)), lineWidth: 1.4)
        context.stroke(MicShape.open(MicShape.frontArc(y: MicShape.bodyBottom - 1.8)), with: fadingToSides(0.2, radius: MicShape.radius), lineWidth: 0.8)
        drawRims(in: context)
    }

    private static func drawHoles(in context: GraphicsContext) {
        for hole in Grille.holes {
            let shade = 0.35 + 0.65 * Double(hole.facing)
            // The lower edge of every hole catches the light of the room.
            context.fill(hole.path(offset: CGSize(width: 0, height: 0.7)), with: .color(.white.opacity(0.1 * shade)))
            context.fill(hole.path(), with: .color(Color(.sRGB, red: 0.016, green: 0.014, blue: 0.012, opacity: 0.6 + 0.38 * shade)))
            context.fill(hole.opening, with: .color(.white.opacity(0.03 * shade)))
        }
    }

    private static func drawCap(in context: GraphicsContext) {
        context.fill(MicShape.sensor, with: .linearGradient(
            Gradient(colors: [.white.opacity(0.1), .white.opacity(0.02), .black.opacity(0.1)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: MicShape.capSeam)
        ))
        context.drawLayer { layer in
            layer.clip(to: MicShape.sensor)
            layer.addFilter(.blur(radius: 4))
            layer.fill(Path(ellipseIn: CGRect(x: -46, y: 2, width: 58, height: 9)), with: .color(.white.opacity(0.14)))
        }
        var inside = context
        inside.clip(to: MicShape.body)
        inside.stroke(MicShape.open(MicShape.frontArc(y: MicShape.capSeam)), with: .color(.black.opacity(0.85)), lineWidth: 1.3)
        inside.stroke(MicShape.open(MicShape.frontArc(y: MicShape.capSeam + 1.2)), with: fadingToSides(0.18, radius: MicShape.radius), lineWidth: 0.8)
    }

    private static func drawRims(in context: GraphicsContext) {
        context.drawLayer { layer in
            layer.clip(to: MicShape.body)
            layer.addFilter(.blur(radius: 1.1))
            layer.stroke(MicShape.body, with: .linearGradient(
                Gradient(stops: [
                    .init(color: .white.opacity(0.42), location: 0), .init(color: .white.opacity(0.12), location: 0.3),
                    .init(color: .white.opacity(0.05), location: 0.7), .init(color: .white.opacity(0.32), location: 1),
                ]),
                startPoint: CGPoint(x: -MicShape.radius, y: 0), endPoint: CGPoint(x: MicShape.radius, y: 0)
            ), lineWidth: 2.2)
        }
    }

    // MARK: Clamps

    /// The front plate of a clamp, screwed onto the body.
    static func plate(_ clamp: ClosedRange<CGFloat>) -> Path {
        MicShape.closed(
            MicShape.frontArc(y: clamp.lowerBound, radius: MicShape.radius + 2, from: -42, to: 42)
                + MicShape.frontArc(y: clamp.upperBound, radius: MicShape.radius + 2, from: -42, to: 42).reversed()
        )
    }

    /// Left and right of a clamp, next to the body: what the cords are hooked into.
    static func lugs(_ clamp: ClosedRange<CGFloat>) -> [Path] {
        [-1.0, 1.0].map { side in
            Path(roundedRect: CGRect(x: side > 0 ? 50 : -76.5, y: clamp.lowerBound, width: 26.5, height: clamp.upperBound - clamp.lowerBound + 1), cornerRadius: 2.4)
        }
    }

    private static func drawLugs(in context: GraphicsContext) {
        for clamp in MicShape.clamps {
            for lug in lugs(clamp) {
                let box = lug.boundingRect
                context.fill(lug, with: .linearGradient(
                    Gradient(colors: [grey(0.15), grey(0.075), grey(0.045)]), startPoint: CGPoint(x: box.minX, y: box.minY), endPoint: CGPoint(x: box.maxX, y: box.maxY)
                ))
                context.stroke(MicShape.open([CGPoint(x: box.minX + 2, y: box.minY + 0.5), CGPoint(x: box.maxX - 2, y: box.minY + 0.5)]), with: .color(.white.opacity(0.2)), lineWidth: 0.8)
            }
        }
    }

    private static func drawClamps(in context: GraphicsContext) {
        for clamp in MicShape.clamps {
            // The strap runs around the body behind the plate.
            context.fill(MicShape.side(from: clamp.lowerBound, to: clamp.upperBound, upperRadius: MicShape.radius, lowerRadius: MicShape.radius), with: .color(.black.opacity(0.5)))
            let plate = plate(clamp)
            context.fill(plate, with: cylinder(radius: MicShape.radius + 2, from: 0.04, to: 0.17))
            context.stroke(plate, with: .color(.black.opacity(0.6)), lineWidth: 0.8)
            context.stroke(MicShape.open(MicShape.frontArc(y: clamp.lowerBound + 0.8, radius: MicShape.radius + 2, from: -41, to: 41)), with: fadingToSides(0.26, radius: 46), lineWidth: 0.8)
            drawScrew(at: MicShape.point(angle: 0, y: (clamp.lowerBound + clamp.upperBound) / 2, radius: MicShape.radius + 2), in: context)
        }
    }

    private static func drawScrew(at center: CGPoint, in context: GraphicsContext) {
        func disc(_ radius: CGFloat) -> Path { Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)) }
        context.fill(disc(5.4), with: .color(.black.opacity(0.65)))
        context.stroke(disc(5.4), with: .linearGradient(
            Gradient(colors: [.black.opacity(0.4), .white.opacity(0.16)]), startPoint: CGPoint(x: center.x, y: center.y - 5), endPoint: CGPoint(x: center.x, y: center.y + 5)
        ), lineWidth: 0.7)
        context.fill(disc(3.3), with: .color(grey(0.13)))
        context.fill(disc(1.6), with: .color(.black.opacity(0.85)))
    }

    /// The hooks of the lugs, in front of the body. The cords go around them.
    static func hook(_ clamp: ClosedRange<CGFloat>, side: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: side > 0 ? 51 : -62.5, y: clamp.lowerBound - 0.3, width: 11.5, height: clamp.upperBound - clamp.lowerBound + 1.6), cornerRadius: 1.4)
    }

    // MARK: Cords

    struct Cord {
        var start: CGPoint
        var end: CGPoint
        var line: Path { MicShape.open([start, end]) }
    }

    /// One elastic goes from the ring up to a hook, around it, and straight down to the ring again. The same below, upside down.
    static let cords: [Cord] = [-1.0, 1.0].flatMap { side -> [Cord] in
        let upper = MicShape.clamps[0], lower = MicShape.clamps[1]
        return [
            Cord(start: CGPoint(x: 47 * side, y: upper.lowerBound + 9), end: CGPoint(x: 47 * side, y: MicShape.rings[0].lowerBound + 5)),
            Cord(start: CGPoint(x: 57 * side, y: upper.upperBound - 1), end: CGPoint(x: 99 * side, y: MicShape.rings[0].lowerBound + 2)),
            Cord(start: CGPoint(x: 47 * side, y: lower.upperBound - 8), end: CGPoint(x: 47 * side, y: MicShape.rings[1].upperBound - 4)),
            Cord(start: CGPoint(x: 57 * side, y: lower.lowerBound + 2), end: CGPoint(x: 99 * side, y: MicShape.rings[1].upperBound - 2)),
        ]
    }

    static let cordWidth: CGFloat = 5.2

    private static func drawCords(in context: GraphicsContext) {
        for cord in cords {
            context.stroke(cord.line.offsetBy(dx: 1.5, dy: 1), with: .color(.black.opacity(0.55)), style: StrokeStyle(lineWidth: cordWidth + 1.4, lineCap: .round))
            context.stroke(cord.line, with: .color(Color(.sRGB, red: 0.27, green: 0.25, blue: 0.235)), style: StrokeStyle(lineWidth: cordWidth, lineCap: .round))
            // Round, and woven.
            context.stroke(cord.line.offsetBy(dx: -0.9, dy: 0), with: .color(.white.opacity(0.13)), style: StrokeStyle(lineWidth: cordWidth * 0.4, lineCap: .round))
            context.stroke(cord.line, with: .color(.black.opacity(0.2)), style: StrokeStyle(lineWidth: cordWidth - 0.6, dash: [0.6, 1.1]))
        }
        for clamp in MicShape.clamps {
            for side in [-1.0, 1.0] {
                let hook = hook(clamp, side: side), box = hook.boundingRect
                context.fill(hook, with: .linearGradient(
                    Gradient(stops: [.init(color: grey(0.05), location: 0), .init(color: grey(0.17), location: 0.35), .init(color: grey(0.07), location: 1)]),
                    startPoint: CGPoint(x: box.minX, y: 0), endPoint: CGPoint(x: box.maxX, y: 0)
                ))
                context.stroke(hook, with: .color(.black.opacity(0.7)), lineWidth: 0.7)
                context.fill(Path(CGRect(x: box.minX + 1, y: box.minY + 0.3, width: box.width - 2, height: 0.9)), with: .color(.white.opacity(0.22)))
            }
        }
    }

    // MARK: Rings

    struct Ring {
        var top: CGFloat
        var bottom: CGFloat
        static let all = MicShape.rings.map { Ring(top: $0.lowerBound, bottom: $0.upperBound) }

        private static let outside = MicShape.ringRadius, inside = MicShape.ringRadius - MicShape.ringWidth

        /// The outer face, seen on the near side. Its edges are a little round.
        var face: Path {
            let edge: CGFloat = 1.6
            return MicShape.closed(
                MicShape.frontArc(y: top, radius: Self.outside - edge) + [CGPoint(x: Self.outside, y: top + edge), CGPoint(x: Self.outside - 0.6, y: bottom - edge)]
                    + MicShape.frontArc(y: bottom, radius: Self.outside - edge - 0.6).reversed() + [CGPoint(x: -Self.outside + 0.6, y: bottom - edge), CGPoint(x: -Self.outside, y: top + edge)]
            )
        }

        /// The flat upper side: a narrow strip in front of the body and one behind it.
        var nearLip: Path { MicShape.closed(MicShape.frontArc(y: top, radius: Self.outside) + MicShape.frontArc(y: top, radius: Self.inside).reversed()) }
        var farLip: Path { MicShape.closed(MicShape.farArc(y: top, radius: Self.outside) + MicShape.farArc(y: top, radius: Self.inside).reversed()) }
        /// The inner face, seen on the far side.
        var lining: Path { MicShape.closed(MicShape.farArc(y: top, radius: Self.inside) + MicShape.farArc(y: bottom, radius: Self.inside).reversed()) }
        var upperEdge: Path { MicShape.open(MicShape.frontArc(y: top + 0.4, radius: Self.outside - 1.6)) }
        var lowerEdge: Path { MicShape.open(MicShape.frontArc(y: bottom - 0.5, radius: Self.outside - 2)) }
    }

    private static func drawFarSide(of ring: Ring, in context: GraphicsContext) {
        context.fill(ring.lining, with: cylinder(radius: MicShape.ringRadius, from: 0.02, to: 0.06))
        context.fill(ring.farLip, with: .color(grey(0.11)))
    }

    private static func drawNearSide(of ring: Ring, in context: GraphicsContext) {
        context.fill(ring.nearLip, with: .color(grey(0.13)))
        context.fill(ring.face, with: cylinder(radius: MicShape.ringRadius, from: 0.04, to: 0.165))
        context.fill(ring.face, with: .linearGradient(
            Gradient(colors: [.white.opacity(0.05), .black.opacity(0), .black.opacity(0.45)]),
            startPoint: CGPoint(x: 0, y: ring.top), endPoint: CGPoint(x: 0, y: ring.bottom + 6)
        ))
        context.stroke(ring.upperEdge, with: fadingToSides(0.34, radius: MicShape.ringRadius), lineWidth: 0.9)
        context.stroke(ring.lowerEdge, with: .color(.black.opacity(0.7)), lineWidth: 1)
    }

    /// The two bars that hold the rings apart.
    static let spacers: [Path] = [-77.5, 77.5].map { Path(CGRect(x: $0 - 6.2, y: MicShape.rings[0].upperBound - 1, width: 12.4, height: MicShape.rings[1].lowerBound - MicShape.rings[0].upperBound + 6)) }

    private static func drawSpacers(in context: GraphicsContext) {
        for spacer in spacers {
            let box = spacer.boundingRect
            context.fill(spacer, with: .linearGradient(
                Gradient(stops: [
                    .init(color: grey(0.05), location: 0), .init(color: grey(0.17), location: 0.28), .init(color: grey(0.05), location: 0.62),
                    .init(color: grey(0.03), location: 0.9), .init(color: grey(0.09), location: 1),
                ]),
                startPoint: CGPoint(x: box.minX, y: 0), endPoint: CGPoint(x: box.maxX, y: 0)
            ))
            context.fill(spacer, with: .linearGradient(
                Gradient(colors: [.black.opacity(0.6), .black.opacity(0)]), startPoint: CGPoint(x: 0, y: box.minY), endPoint: CGPoint(x: 0, y: box.minY + 12)
            ))
        }
    }

    // MARK: Stand

    /// A flat bar behind the mic that widens into the base.
    static let post: Path = {
        let half: CGFloat = 22.6, top = MicShape.dialBottom - 12, foot = MicShape.baseY - 5
        var path = Path()
        path.move(to: CGPoint(x: -half, y: top))
        path.addLine(to: CGPoint(x: half, y: top))
        path.addLine(to: CGPoint(x: half, y: foot - 11))
        path.addQuadCurve(to: CGPoint(x: half + 9, y: foot), control: CGPoint(x: half + 0.5, y: foot - 1.5))
        path.addLine(to: CGPoint(x: -half - 9, y: foot))
        path.addQuadCurve(to: CGPoint(x: -half, y: foot - 11), control: CGPoint(x: -half - 0.5, y: foot - 1.5))
        path.closeSubpath()
        return path
    }()
    static let baseTop = MicShape.ellipse(y: MicShape.baseY, radius: MicShape.baseRadius)
    static let baseSide = MicShape.side(
        from: MicShape.baseY, to: MicShape.baseY + MicShape.baseThickness, upperRadius: MicShape.baseRadius, lowerRadius: MicShape.baseRadius - 1
    )

    private static func drawPost(in context: GraphicsContext) {
        let box = post.boundingRect
        context.fill(post, with: .linearGradient(
            Gradient(stops: [
                .init(color: grey(0.12), location: 0.1), .init(color: grey(0.075), location: 0.3), .init(color: grey(0.085), location: 0.32),
                .init(color: grey(0.05), location: 0.66), .init(color: grey(0.035), location: 0.69), .init(color: grey(0.05), location: 0.9),
            ]),
            startPoint: CGPoint(x: box.minX, y: 0), endPoint: CGPoint(x: box.maxX, y: 0)
        ))
        for x in [-12.0, 12.0] {
            context.fill(Path(CGRect(x: x, y: box.minY, width: 0.9, height: box.height - 6)), with: .linearGradient(
                Gradient(colors: [.white.opacity(0.05), .white.opacity(0.2), .white.opacity(0)]), startPoint: CGPoint(x: 0, y: box.minY), endPoint: CGPoint(x: 0, y: box.maxY - 6)
            ))
        }
        // The mic hangs over it.
        context.fill(post, with: .linearGradient(
            Gradient(colors: [.black.opacity(0.8), .black.opacity(0)]), startPoint: CGPoint(x: 0, y: MicShape.dialBottom), endPoint: CGPoint(x: 0, y: MicShape.dialBottom + 34)
        ))
    }

    private static func drawBase(in context: GraphicsContext) {
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: 8))
            layer.fill(MicShape.ellipse(y: MicShape.baseY + MicShape.baseThickness + 4, radius: MicShape.baseRadius + 6), with: .color(.black.opacity(0.85)))
        }
        context.fill(baseSide, with: cylinder(radius: MicShape.baseRadius, from: 0.03, to: 0.12))
        context.fill(baseTop, with: .linearGradient(
            Gradient(colors: [grey(0.16), grey(0.09), grey(0.07)]),
            startPoint: CGPoint(x: -MicShape.baseRadius, y: MicShape.baseY - 12), endPoint: CGPoint(x: MicShape.baseRadius, y: MicShape.baseY + 12)
        ))
        // The shadow of the mic on its own foot.
        context.drawLayer { layer in
            layer.clip(to: baseTop)
            layer.addFilter(.blur(radius: 8))
            layer.fill(MicShape.ellipse(y: MicShape.baseY - 1, radius: 66), with: .color(.black.opacity(0.45)))
        }
        context.stroke(
            MicShape.open(MicShape.frontArc(y: MicShape.baseY, radius: MicShape.baseRadius - 0.5)), with: fadingToSides(0.28, radius: MicShape.baseRadius), lineWidth: 0.9
        )
    }

    // MARK: Cable

    static func cable(isPluggedIn: Bool) -> Path {
        var path = Path()
        if isPluggedIn {
            // Comes out behind the stand and leaves over the far edge of the desk.
            path.move(to: CGPoint(x: 18, y: MicShape.baseY - 22))
            path.addCurve(
                to: CGPoint(x: 134, y: MicShape.deskEdge + 1),
                control1: CGPoint(x: 86, y: MicShape.baseY - 24), control2: CGPoint(x: 144, y: MicShape.deskEdge + 34)
            )
        } else {
            path.move(to: CGPoint(x: 18, y: MicShape.baseY - 20))
            path.addCurve(
                to: CGPoint(x: 122, y: MicShape.baseY + 36),
                control1: CGPoint(x: 116, y: MicShape.baseY - 42), control2: CGPoint(x: 168, y: MicShape.baseY + 8)
            )
        }
        return path
    }

    private static func drawCable(in context: GraphicsContext, isPluggedIn: Bool) {
        let cable = cable(isPluggedIn: isPluggedIn)
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: 2))
            layer.stroke(cable.offsetBy(dx: 0, dy: 2.8), with: .color(.black.opacity(0.7)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
        context.stroke(cable, with: .color(grey(0.075)), style: StrokeStyle(lineWidth: 4.2, lineCap: .round))
        context.stroke(cable.offsetBy(dx: -0.3, dy: -1), with: .color(.white.opacity(0.13)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
        if !isPluggedIn { drawPlug(in: context) }
    }

    /// The loose end, lying where you can see it.
    private static func drawPlug(in context: GraphicsContext) {
        var plug = context
        plug.translateBy(x: 122, y: MicShape.baseY + 36)
        plug.rotate(by: .degrees(163))
        plug.scaleBy(x: 1.25, y: 1.25)
        plug.drawLayer { layer in
            layer.addFilter(.blur(radius: 2))
            layer.fill(Path(roundedRect: CGRect(x: -1, y: -6, width: 34, height: 8), cornerRadius: 3), with: .color(.black.opacity(0.7)))
        }
        plug.fill(Path(roundedRect: CGRect(x: 19, y: -2.6, width: 12, height: 5.2), cornerRadius: 2), with: .linearGradient(
            Gradient(colors: [grey(0.3), grey(0.62)]), startPoint: CGPoint(x: 0, y: -2.6), endPoint: CGPoint(x: 0, y: 2.6)
        ))
        plug.fill(Path(roundedRect: CGRect(x: -1, y: -4.4, width: 21, height: 8.8), cornerRadius: 2.6), with: .linearGradient(
            Gradient(colors: [grey(0.08), grey(0.2)]), startPoint: CGPoint(x: 0, y: -4.4), endPoint: CGPoint(x: 0, y: 4.4)
        ))
    }

    // MARK: Shading

    static func grey(_ value: Double) -> Color { Color(.sRGB, red: value, green: value * 0.955, blue: value * 0.91) }

    /// Light on a vertical cylinder: brightest left of the middle, a little bounce at the right edge.
    static func cylinder(radius: CGFloat, from dark: Double, to bright: Double) -> GraphicsContext.Shading {
        func tone(_ amount: Double) -> Color { grey(dark + (bright - dark) * amount) }
        return .linearGradient(
            Gradient(stops: [
                .init(color: tone(0.12), location: 0), .init(color: tone(0.55), location: 0.1), .init(color: tone(1), location: 0.29),
                .init(color: tone(0.62), location: 0.5), .init(color: tone(0.2), location: 0.78), .init(color: tone(0.05), location: 0.93),
                .init(color: tone(0.3), location: 1),
            ]),
            startPoint: CGPoint(x: -radius, y: 0), endPoint: CGPoint(x: radius, y: 0)
        )
    }

    static func fadingToSides(_ light: Double, radius: CGFloat) -> GraphicsContext.Shading {
        .linearGradient(
            Gradient(stops: [
                .init(color: .white.opacity(light * 0.35), location: 0), .init(color: .white.opacity(light), location: 0.3),
                .init(color: .white.opacity(light * 0.45), location: 0.65), .init(color: .white.opacity(light * 0.2), location: 1),
            ]),
            startPoint: CGPoint(x: -radius, y: 0), endPoint: CGPoint(x: radius, y: 0)
        )
    }
}
