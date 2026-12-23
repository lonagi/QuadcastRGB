// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// A group of controls on one surface. Its left edge catches the light of the mic.
public struct GlowPanel<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    public init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LitSurface(fill: Theme.panel, radius: Theme.panelRadius))
    }
}

/// A rounded surface with a hairline edge that is lit from the left.
public struct LitSurface: View {
    @Environment(\.theme) private var theme
    private let fill: Color
    private let radius: CGFloat
    private let intensity: Double

    public init(fill: Color = Theme.panel, radius: CGFloat = Theme.panelRadius, intensity: Double = 1) {
        self.fill = fill
        self.radius = radius
        self.intensity = intensity
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape.fill(fill)
            light(opacity: 0.075, reach: 0.55).clipShape(shape)
            shape.strokeBorder(Theme.hairline, lineWidth: 1)
            shape.strokeBorder(lightFromTopToBottom(opacity: 0.62), lineWidth: 1).mask(fade(reach: 0.7))
        }
        .accessibilityHidden(true)
    }

    private func light(opacity: Double, reach: Double) -> some View {
        Rectangle().fill(lightFromTopToBottom(opacity: opacity)).mask(fade(reach: reach))
    }

    private func lightFromTopToBottom(opacity: Double) -> LinearGradient {
        func glow(_ color: RGB) -> Color { color.atFullPower.color.opacity(color.strength * opacity * intensity) }
        return LinearGradient(colors: [glow(theme.light.top), glow(theme.light.bottom)], startPoint: .top, endPoint: .bottom)
    }

    private func fade(reach: Double) -> LinearGradient {
        LinearGradient(
            stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.28), location: reach * 0.4), .init(color: .clear, location: reach)],
            startPoint: .leading, endPoint: .trailing
        )
    }
}

/// Title of a group. Put controls that belong to the whole group into `accessory`.
public struct SectionTitle<Accessory: View>: View {
    private let title: LocalizedStringResource
    private let detail: LocalizedStringResource?
    private let accessory: Accessory

    public init(_ title: LocalizedStringResource, detail: LocalizedStringResource? = nil, @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self.detail = detail
        self.accessory = accessory()
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .fontWidth(.expanded)
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if let detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            accessory
        }
    }
}

extension SectionTitle where Accessory == EmptyView {
    public init(_ title: LocalizedStringResource, detail: LocalizedStringResource? = nil) {
        self.init(title, detail: detail) { EmptyView() }
    }
}

/// A number that changes while you look at it: digits keep their width.
public struct ValueText: View {
    private let value: String
    public init(_ value: String) { self.value = value }

    public var body: some View {
        Text(verbatim: value)
            .font(.system(size: 12, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
    }
}
