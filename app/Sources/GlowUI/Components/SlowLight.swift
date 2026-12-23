// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore
import SwiftUI

/// Follows a moving light calmly: the hue drifts over a second or two, dark gaps of blink or lightning
/// barely dim it. What the controls are lit with, so they never flicker.
struct SlowLight: Equatable, Sendable {
    private var top: SlowColor
    private var bottom: SlowColor

    init(_ frame: LightFrame) {
        top = SlowColor(frame.top)
        bottom = SlowColor(frame.bottom)
    }

    var frame: LightFrame { LightFrame(top: top.color, bottom: bottom.color) }

    mutating func follow(_ frame: LightFrame, for seconds: TimeInterval) {
        top.follow(frame.top, for: seconds)
        bottom.follow(frame.bottom, for: seconds)
    }
}

private struct SlowColor: Equatable, Sendable {
    /// Linear light at full power, so a dim moment does not count as a dark hue.
    private var hue: SIMD3<Double>
    private var strength: Double

    init(_ color: RGB) {
        hue = SIMD3(color.atFullPower)
        strength = color.strength
    }

    var color: RGB {
        let peak = max(hue.max(), 0.0001)
        return RGB(linear: (hue.x / peak, hue.y / peak, hue.z / peak)).scaled(by: strength)
    }

    mutating func follow(_ color: RGB, for seconds: TimeInterval) {
        let target = color.strength
        // The brighter the moment, the more it says about the colour.
        hue += (SIMD3(color.atFullPower) - hue) * (1 - exp(-seconds * target / 1.2))
        // Quick to notice light, slow to believe it is gone.
        strength += (target - strength) * (1 - exp(-seconds / (target > strength ? 0.35 : 2.4)))
    }
}

private extension SIMD3<Double> {
    init(_ color: RGB) {
        let (red, green, blue) = color.linear
        self.init(red, green, blue)
    }
}

extension View {
    /// Lights everything inside with the mic's colours: puts a calm `theme` into the environment.
    /// Apply once, at the root of a window or popover.
    ///
    /// Within one `scene` the theme follows slowly, so fast effects do not make the controls flicker. Another scene is
    /// the user's own choice: the theme takes its light at once.
    public func glowTheme(isAnimated: Bool, scene: UUID?, frame: @escaping (TimeInterval) -> LightFrame) -> some View {
        modifier(GlowThemeModifier(isAnimated: isAnimated, scene: scene, frame: { frame($0).onScreen }))
    }
}

private struct GlowThemeModifier: ViewModifier {
    var isAnimated: Bool
    var scene: UUID?
    var frame: (TimeInterval) -> LightFrame

    @State private var calm: LightFrame?

    func body(content: Content) -> some View {
        content
            .environment(\.theme, Theme(light: isAnimated ? (calm ?? frame(LightClock.now)) : frame(LightClock.now)))
            .background(ThemeFollower(frame: frame, isAnimated: isAnimated, scene: scene, calm: $calm))
    }
}

private struct ThemeFollower: NSViewRepresentable {
    var frame: (TimeInterval) -> LightFrame
    var isAnimated: Bool
    var scene: UUID?
    @Binding var calm: LightFrame?

    func makeNSView(context: Context) -> ThemeFollowerView { ThemeFollowerView() }

    func updateNSView(_ view: ThemeFollowerView, context: Context) {
        view.source = frame
        view.onChange = { calm = $0 }
        view.scene = scene
        view.isMoving = isAnimated
    }
}

private final class ThemeFollowerView: LightView {
    var source: ((TimeInterval) -> LightFrame)?
    var onChange: ((LightFrame) -> Void)?
    var scene: UUID? { didSet { if scene != oldValue { slow = nil } } }
    private var slow: SlowLight?
    private var last: (light: LightFrame, time: TimeInterval)?

    /// Every change redraws all controls, so it comes about twice a second.
    override var ticksPerFrame: Int { 14 }

    override func show(at time: TimeInterval) {
        guard let light = source?(time) else { return }
        let seconds = last.map { time - $0.time } ?? 0
        // After a pause the old colour says nothing about the new one.
        var next = seconds < 3 ? (slow ?? SlowLight(light)) : SlowLight(light)
        next.follow(light, for: seconds)
        slow = next
        let isVisible = last.map { next.frame.difference(to: $0.light) >= 4 } ?? true
        last = (isVisible ? next.frame : last?.light ?? next.frame, time)
        if isVisible { onChange?(next.frame) }
    }
}

private extension LightFrame {
    /// The largest difference of any channel, 0...255.
    func difference(to other: LightFrame) -> Int {
        zip([top.red, top.green, top.blue, bottom.red, bottom.green, bottom.blue],
            [other.top.red, other.top.green, other.top.blue, other.bottom.red, other.bottom.green, other.bottom.blue])
            .map { abs(Int($0) - Int($1)) }.max() ?? 0
    }
}
