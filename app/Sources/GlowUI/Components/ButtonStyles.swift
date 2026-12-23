// SPDX-License-Identifier: GPL-2.0-only
import SwiftUI

/// What the pointer, the keyboard and the app say about a control at the moment.
struct ControlPhase: OptionSet, Sendable {
    let rawValue: Int
    static let hovered = ControlPhase(rawValue: 1)
    static let pressed = ControlPhase(rawValue: 2)
    static let focused = ControlPhase(rawValue: 4)
    static let disabled = ControlPhase(rawValue: 8)
    static let selected = ControlPhase(rawValue: 16)
}

/// Buttons: `.buttonStyle(.glowPrimary)`, `.glowQuiet`, `.glowIcon`.
public struct GlowButtonStyle: ButtonStyle {
    enum Kind { case primary, quiet, icon }
    var kind: Kind

    public func makeBody(configuration: Configuration) -> some View {
        PhaseReader(isPressed: configuration.isPressed) { phase in
            GlowButtonFace(kind: kind, phase: phase) { configuration.label }
        }
    }
}

extension ButtonStyle where Self == GlowButtonStyle {
    /// The one main action of a view, filled with the light.
    public static var glowPrimary: GlowButtonStyle { GlowButtonStyle(kind: .primary) }
    /// Everything else.
    public static var glowQuiet: GlowButtonStyle { GlowButtonStyle(kind: .quiet) }
    /// A square button for one symbol. Give the button a text label for VoiceOver and `.help`.
    public static var glowIcon: GlowButtonStyle { GlowButtonStyle(kind: .icon) }
}

/// A selectable tile: `.buttonStyle(.glowTile(isSelected:))`. The label brings its own size and padding.
public struct GlowTileStyle: ButtonStyle {
    var isSelected: Bool

    public func makeBody(configuration: Configuration) -> some View {
        PhaseReader(isPressed: configuration.isPressed) { phase in
            GlowTileFace(phase: isSelected ? phase.union(.selected) : phase) { configuration.label }
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension ButtonStyle where Self == GlowTileStyle {
    public static func glowTile(isSelected: Bool) -> GlowTileStyle { GlowTileStyle(isSelected: isSelected) }
}

/// Collects hover, press, focus and enabled state for a button style.
struct PhaseReader<Content: View>: View {
    var isPressed: Bool
    @ViewBuilder var content: (ControlPhase) -> Content

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var isHovered = false

    var body: some View {
        content(phase)
            .onHover { isHovered = $0 }
            .focusEffectDisabled()
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }

    private var phase: ControlPhase {
        guard isEnabled else { return .disabled }
        var phase: ControlPhase = []
        if isHovered { phase.insert(.hovered) }
        if isPressed { phase.insert(.pressed) }
        if isFocused { phase.insert(.focused) }
        return phase
    }
}

struct GlowButtonFace<Label: View>: View {
    var kind: GlowButtonStyle.Kind
    var phase: ControlPhase
    @ViewBuilder var label: Label

    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
        sizedLabel
            .foregroundStyle(textColor)
            .background { shape.fill(fill) }
            .overlay { shape.strokeBorder(edge, lineWidth: 1) }
            .overlay { shape.fill(.black.opacity(phase.contains(.pressed) ? 0.18 : 0)) }
            .contentShape(shape)
            .focusRing(phase.contains(.focused), radius: Theme.controlRadius)
    }

    @ViewBuilder private var sizedLabel: some View {
        switch kind {
        case .primary:
            label.font(.system(size: 13, weight: .semibold)).lineLimit(1).padding(.horizontal, 14).frame(minHeight: 30)
        case .quiet:
            label.font(.system(size: 13, weight: .medium)).lineLimit(1).padding(.horizontal, 12).frame(minHeight: 30)
        case .icon:
            label.labelStyle(.iconOnly).font(.system(size: 13, weight: .medium)).frame(width: 30, height: 30)
        }
    }

    private var isDisabled: Bool { phase.contains(.disabled) }
    private var isHovered: Bool { phase.contains(.hovered) }

    private var textColor: Color {
        if isDisabled { return Theme.textFaint.opacity(0.75) }
        switch kind {
        case .primary: return Theme.ink
        case .quiet: return Theme.textPrimary
        case .icon: return isHovered ? Theme.textPrimary : Theme.textSecondary
        }
    }

    private var fill: Color {
        switch kind {
        case .primary:
            if isDisabled { return Theme.raised.opacity(0.6) }
            return isHovered ? theme.accentRGB.mixed(with: .init(255, 255, 255), 0.18).color : theme.accent
        case .quiet:
            if isDisabled { return Theme.raised.opacity(0.4) }
            return isHovered ? Theme.raisedHover : Theme.raised
        case .icon:
            return isHovered ? Theme.raisedHover : .clear
        }
    }

    private var edge: Color {
        switch kind {
        case .primary: isDisabled ? Theme.hairline : .white.opacity(0.22)
        case .quiet: Theme.hairline
        case .icon: isHovered ? Theme.hairline : .clear
        }
    }
}

struct GlowTileFace<Label: View>: View {
    var phase: ControlPhase
    @ViewBuilder var label: Label

    @Environment(\.theme) private var theme

    private static var radius: CGFloat { 10 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        let isSelected = phase.contains(.selected)
        label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isSelected || phase.contains(.hovered) ? Theme.textPrimary : Theme.textSecondary)
            .background {
                shape.fill(phase.contains(.hovered) ? Theme.raisedHover : Theme.raised)
                shape.fill(theme.accent.opacity(isSelected ? 0.13 : 0))
            }
            .overlay { shape.strokeBorder(isSelected ? theme.accent : Theme.hairline, lineWidth: isSelected ? 1.5 : 1) }
            .overlay { shape.fill(.black.opacity(phase.contains(.pressed) ? 0.2 : 0)) }
            .opacity(phase.contains(.disabled) ? 0.42 : 1)
            .contentShape(shape)
            .focusRing(phase.contains(.focused), radius: Self.radius)
    }
}

extension View {
    /// Keyboard focus: a light outline outside the control, so it is seen on any fill.
    func focusRing(_ isOn: Bool, radius: CGFloat) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: radius + 3, style: .continuous)
                .strokeBorder(Theme.textPrimary, lineWidth: 2)
                .padding(-4)
                .opacity(isOn ? 1 : 0)
                .allowsHitTesting(false)
        }
    }
}
