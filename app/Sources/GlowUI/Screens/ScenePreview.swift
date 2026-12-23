// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

extension EnvironmentValues {
    /// true for screenshots: every preview shows a typical moment, so the pictures come out the same each time.
    @Entry var lightStandsStill = false
}

/// A small live picture of a scene.
struct ScenePreview: View {
    var scene: LightScene
    var cornerRadius: CGFloat = 6

    @Environment(\.lightStandsStill) private var lightStandsStill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isStill = lightStandsStill || reduceMotion
        LightSwatch(scene: isStill ? lit : scene, isAnimated: !isStill, cornerRadius: cornerRadius)
    }

    /// Blink and lightning are dark most of the time. A still picture shows the moment of light instead.
    private var lit: LightScene {
        func lit(_ style: ZoneStyle) -> ZoneStyle {
            style.effect == .blink || style.effect == .lightning ? ZoneStyle(effect: .solid, colors: style.colors) : style
        }
        var scene = scene
        scene.top = lit(scene.top)
        scene.bottom = scene.bottom.map(lit)
        return scene
    }
}
