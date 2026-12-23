// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore

extension LightScene {
    /// Changes the style of a zone, or of both while they show the same light.
    mutating func editStyle(of zone: Zone, _ change: (inout ZoneStyle) -> Void) {
        if zone == .bottom, var style = bottom {
            change(&style)
            bottom = style
        } else {
            change(&top)
        }
    }

    /// Values from a file can be anything. Brings them into the range the rest of the app relies on.
    var sanitized: LightScene {
        func clean(_ style: ZoneStyle) -> ZoneStyle {
            ZoneStyle(
                effect: style.effect,
                colors: Array(style.colors.prefix(style.effect.colorRange.upperBound)),
                speed: min(max(style.speed, 0), 1)
            )
        }
        var scene = self
        scene.top = clean(top)
        scene.bottom = bottom.map(clean)
        scene.brightness = min(max(brightness, 0), 1)
        return scene
    }
}

/// Colours to begin with when an effect needs more of them than the user has picked.
enum Palette {
    static func colors(for effect: EffectKind, from current: [RGB]) -> [RGB] {
        // A black half is a light that is off. An effect on it would be invisible, so begin with white.
        let isDark = current.allSatisfy { $0 == .black }
        let current = isDark && effect != .solid ? [RGB(255, 255, 255)] : current
        let base = current.first ?? RGB(0xFF, 0x1E, 0x0A)
        // The colours of the voice effect mean quiet to loud, so a random set would tell nothing.
        if effect == .voice { return LightScene.builtIn.first { $0.top.effect == .voice }?.top.colors ?? current }
        guard current.count < effect.colorRange.lowerBound else {
            return Array(current.prefix(effect.colorRange.upperBound))
        }
        return switch effect {
        case .cycle: shades(of: base, turningBy: 60, count: 6)
        case .wave: shades(of: base, turningBy: 32, count: 3)
        case .aurora: shades(of: base, turningBy: 48, count: 3)
        default: [base]
        }
    }

    /// The next colour for the plus button: a neighbour of the last one.
    static func next(after colors: [RGB]) -> RGB {
        shades(of: colors.last ?? RGB(0xFF, 0x1E, 0x0A), turningBy: 40, count: 2)[1]
    }

    private static func shades(of base: RGB, turningBy degrees: Double, count: Int) -> [RGB] {
        let color = NSColor(
            srgbRed: CGFloat(base.red) / 255, green: CGFloat(base.green) / 255, blue: CGFloat(base.blue) / 255, alpha: 1
        )
        // White, grey and black have no hue to turn: give the copies one.
        let isGrey = color.saturationComponent < 0.15 || color.brightnessComponent < 0.1
        return (0..<count).map { step in
            if step == 0 { return base }
            let hue = (color.hueComponent + CGFloat(step) * degrees / 360).truncatingRemainder(dividingBy: 1)
            let turned = NSColor(
                colorSpace: .sRGB, hue: hue,
                saturation: isGrey ? 0.8 : color.saturationComponent,
                brightness: isGrey ? 1 : color.brightnessComponent, alpha: 1
            )
            func byte(_ value: CGFloat) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
            return RGB(byte(turned.redComponent), byte(turned.greenComponent), byte(turned.blueComponent))
        }
    }
}

/// Remembers what the user had before trying another effect or linking the halves, until the app quits.
struct StyleMemory {
    private struct Key: Hashable { var scene: UUID; var zone: Zone; var effect: EffectKind }
    private var colors: [Key: [RGB]] = [:]
    private var bottoms: [UUID: ZoneStyle] = [:]

    /// The style a zone gets when the user picks `effect`.
    func style(for effect: EffectKind, in scene: LightScene, zone: Zone) -> ZoneStyle {
        var style = scene.style(for: zone)
        guard style.effect != effect else { return style }
        style.colors = colors[Key(scene: scene.id, zone: zone, effect: effect)] ?? Palette.colors(for: effect, from: style.colors)
        style.effect = effect
        return style
    }

    mutating func setEffect(_ effect: EffectKind, in scene: inout LightScene, zone: Zone) {
        let zone = scene.zonesAreLinked ? .top : zone
        let old = scene.style(for: zone)
        guard old.effect != effect else { return }
        let new = style(for: effect, in: scene, zone: zone)
        colors[Key(scene: scene.id, zone: zone, effect: old.effect)] = old.colors
        scene.editStyle(of: zone) { $0 = new }
    }

    mutating func setLinked(_ linked: Bool, in scene: inout LightScene) {
        guard linked != scene.zonesAreLinked else { return }
        if linked {
            bottoms[scene.id] = scene.bottom
            scene.bottom = nil
        } else {
            scene.bottom = bottoms[scene.id] ?? scene.top
        }
    }
}
