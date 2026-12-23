// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

extension RGB {
    public var color: Color { Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255) }
}

/// Surfaces and accent colours, all lit by what the mic shows right now.
///
/// Make one from a still frame, or let `glowTheme(isAnimated:scene:frame:)` follow a moving light calmly.
public struct Theme: Equatable, Sendable {
    public let light: LightFrame
    /// The light as a control colour: readable on the dark surfaces even when the mic is dark, off or nearly white.
    public let accent: Color
    /// The two zones as control colours, for things that belong to one half of the mic.
    public let topAccent: Color
    public let bottomAccent: Color

    let accentRGB: RGB

    public init(light: LightFrame) {
        self.light = light
        let top = Self.controlColor(for: light.top)
        let bottom = Self.controlColor(for: light.bottom)
        accentRGB = light.top.strength >= light.bottom.strength * 0.4 ? top : bottom
        accent = accentRGB.color
        topAccent = top.color
        bottomAccent = bottom.color
    }

    public func accent(for zone: Zone?) -> Color {
        switch zone {
        case .top: topAccent
        case .bottom: bottomAccent
        case nil: accent
        }
    }

    // MARK: Surfaces, from the darkest

    /// Wells: slider tracks, text fields.
    public static let well = wellRGB.color
    public static let room = roomRGB.color
    public static let panel = panelRGB.color
    /// Buttons and tiles that sit on a panel.
    public static let raised = raisedRGB.color
    public static let raisedHover = raisedHoverRGB.color
    public static let hairline = Color(.sRGB, red: 1, green: 0.95, blue: 0.9, opacity: 0.085)

    // MARK: Text

    public static let textPrimary = textPrimaryRGB.color
    public static let textSecondary = textSecondaryRGB.color
    /// Scales, placeholders and disabled titles.
    public static let textFaint = textFaintRGB.color
    /// Text and marks on top of `accent`.
    public static let ink = inkRGB.color

    // MARK: Shape

    public static let panelRadius: CGFloat = 12
    public static let controlRadius: CGFloat = 7

    static let wellRGB = RGB(0x0B, 0x09, 0x08)
    static let roomRGB = RGB(0x12, 0x10, 0x0E)
    static let panelRGB = RGB(0x1A, 0x17, 0x15)
    static let raisedRGB = RGB(0x26, 0x22, 0x1F)
    static let raisedHoverRGB = RGB(0x30, 0x2B, 0x27)
    static let textPrimaryRGB = RGB(0xF2, 0xED, 0xE7)
    static let textSecondaryRGB = RGB(0xA8, 0xA0, 0x98)
    static let textFaintRGB = RGB(0x89, 0x81, 0x7A)
    static let inkRGB = RGB(0x0D, 0x0A, 0x08)
    /// What controls look like when there is no light to borrow a colour from.
    static let unlitRGB = RGB(0xC9, 0xC0, 0xB6)

    /// Dark text on it has 4.6:1, which also keeps it at 3.9:1 or more on a panel.
    private static let inkContrast = 4.6

    static func controlColor(for light: RGB) -> RGB {
        let strength = light.strength
        guard strength > 0.03 else { return unlitRGB }
        var color = light.atFullPower
        if color.contrast(with: inkRGB) < inkContrast {
            var tone = PerceptualColor(color)
            var low = tone.lightness, high = 1.0
            for _ in 0..<12 {
                tone.lightness = (low + high) / 2
                if tone.rgb.contrast(with: inkRGB) < inkContrast { low = tone.lightness } else { high = tone.lightness }
            }
            tone.lightness = high
            color = tone.rgb
        }
        // Fades to the unlit colour instead of jumping when the light goes out.
        return unlitRGB.mixed(with: color, (strength - 0.03) / 0.09)
    }
}

extension EnvironmentValues {
    @Entry public var theme = Theme(light: .off)
}
