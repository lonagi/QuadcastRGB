// SPDX-License-Identifier: GPL-2.0-only
import SwiftUI

/// The gain dial: the whole lower end of the mic turns. Drawn apart from the rest because it moves.
///
/// Like on the real one, dots from large to small go past a fixed arrow. The largest is the most gain.
struct MicDial: View {
    /// 0...1, nil shows a dial without a setting.
    var gain: Double?
    var isHovered: Bool
    var mark: Color
    var layout: StageLayout

    private static let dots: [CGFloat] = [3.6, 3.1, 2.6, 2.1, 1.5]
    /// Degrees between two dots.
    private static let step = 10.5

    var body: some View {
        Canvas { context, _ in
            context.concatenate(layout.transform)
            context.fill(MicShape.dial, with: MicHardware.cylinder(radius: MicShape.dialRadius, from: 0.035, to: isHovered ? 0.26 : 0.17))
            context.fill(MicShape.dial, with: .linearGradient(
                Gradient(stops: [
                    .init(color: .black.opacity(0.55), location: 0), .init(color: .black.opacity(0), location: 0.22),
                    .init(color: .black.opacity(0.05), location: 0.55), .init(color: .black.opacity(0.75), location: 1),
                ]),
                startPoint: CGPoint(x: 0, y: MicShape.bodyBottom + 3), endPoint: CGPoint(x: 0, y: MicShape.dialBottom + 4)
            ))
            drawDots(in: context)
            drawArrow(in: context)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drawDots(in context: GraphicsContext) {
        let turn = ((gain ?? 0.5) - 0.5) * Double(Self.dots.count - 1)
        for (index, radius) in Self.dots.enumerated() {
            let place = Double(index) - 2 + turn
            let angle = place * Self.step * .pi / 180
            let center = MicShape.point(angle: angle, y: MicShape.bodyBottom + 9.5, radius: MicShape.dialRadius)
            let width = radius * cos(angle)
            // The dot under the arrow is the one that counts.
            let nearness = gain == nil ? 0 : max(1 - abs(place), 0)
            let dot = Path(ellipseIn: CGRect(x: center.x - width, y: center.y - radius, width: width * 2, height: radius * 2))
            context.fill(dot, with: .color(MicHardware.grey(gain == nil ? 0.2 : 0.42)))
            context.fill(dot, with: .color(mark.opacity(nearness)))
        }
    }

    private func drawArrow(in context: GraphicsContext) {
        let y = MicShape.bodyBottom - 5.5 + MicShape.radius * MicShape.tilt(at: MicShape.bodyBottom)
        let arrow = MicShape.closed([CGPoint(x: -4.2, y: y), CGPoint(x: 4.2, y: y), CGPoint(x: 0, y: y + 6.6)])
        context.fill(arrow, with: .color(gain == nil ? MicHardware.grey(0.2) : mark.opacity(isHovered ? 1 : 0.75)))
    }
}
