// SPDX-License-Identifier: GPL-2.0-only
import SwiftUI

/// One choice out of a few that are always visible: the main tabs, or the top / bottom selector.
public struct GlowTabs<Value: Hashable>: View {
    public struct Option {
        var value: Value
        var title: LocalizedStringResource
        var accent: Color?
        /// `accent` replaces the theme's one, for example with the colour of a single zone.
        public init(_ value: Value, _ title: LocalizedStringResource, accent: Color? = nil) {
            self.value = value
            self.title = title
            self.accent = accent
        }
    }

    public enum Size: Sendable { case regular, small }

    private let title: LocalizedStringResource
    @Binding private var selection: Value
    private let options: [Option]
    private let size: Size

    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool
    @State private var hovered: Value?
    @Namespace private var namespace

    /// `title` is only spoken. The options share the width equally.
    public init(_ title: LocalizedStringResource, selection: Binding<Value>, options: [Option], size: Size = .regular) {
        self.title = title
        _selection = selection
        self.options = options
        self.size = size
    }

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { tab(for: $0) }
        }
        .padding(3)
        .background {
            RoundedRectangle(cornerRadius: radius + 3, style: .continuous).fill(Theme.well)
            RoundedRectangle(cornerRadius: radius + 3, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1)
        }
        .focusRing(isFocused, radius: radius + 3)
        .opacity(isEnabled ? 1 : 0.45)
        .focusable(isEnabled, interactions: .activate)
        .focused($isFocused)
        .focusEffectDisabled()
        .onMoveCommand { direction in
            switch direction {
            case .left: move(by: -1)
            case .right: move(by: 1)
            default: break
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(title))
    }

    private var radius: CGFloat { size == .regular ? 7 : 5 }

    private func tab(for option: Option) -> some View {
        let isSelected = option.value == selection
        return Text(option.title)
            .font(.system(size: size == .regular ? 13 : 12, weight: isSelected ? .semibold : .medium))
            .fontWidth(size == .regular ? .expanded : .standard)
            .lineLimit(1)
            .foregroundStyle(isSelected || hovered == option.value ? Theme.textPrimary : Theme.textSecondary)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: size == .regular ? 30 : 22)
            .background {
                if isSelected {
                    selectedSurface(accent: option.accent ?? theme.accent).matchedGeometryEffect(id: "selected", in: namespace)
                }
            }
            .contentShape(Rectangle())
            .onHover { hovered = $0 ? option.value : (hovered == option.value ? nil : hovered) }
            .onTapGesture { select(option.value) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { select(option.value) }
    }

    /// A key that is pressed in, with a lamp under its title.
    private func selectedSurface(accent: Color) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Theme.raisedHover)
            .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1) }
            .overlay(alignment: .bottom) {
                Capsule().fill(accent).frame(width: size == .regular ? 28 : 18, height: 2).padding(.bottom, size == .regular ? 2.5 : 1)
            }
    }

    private func select(_ value: Value) {
        guard isEnabled, value != selection else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { selection = value }
    }

    private func move(by step: Int) {
        guard let index = options.firstIndex(where: { $0.value == selection }), options.indices.contains(index + step) else { return }
        select(options[index + step].value)
    }
}
