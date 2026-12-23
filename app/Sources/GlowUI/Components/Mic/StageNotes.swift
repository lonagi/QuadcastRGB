// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// What is written around the mic: which half is being edited, what the part under the pointer does, "Muted".
struct StageNotes: View {
    var layout: StageLayout
    var hovered: StageLayout.Part?
    var selectedZone: Zone?
    var isMuted: Bool
    /// As text, ready to show.
    var gain: String?

    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            if let hovered { outline(of: hovered) }
            if let selectedZone {
                ForEach(Zone.allCases, id: \.self) { bracket(for: $0, isSelected: $0 == selectedZone) }
            }
            if let hovered { hint(for: hovered) }
            if isMuted { mutedLabel }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Pointer

    @ViewBuilder private func outline(of part: StageLayout.Part) -> some View {
        // The dial brightens by itself.
        let shape: Path? = switch part {
        case .sensor: MicShape.sensor
        case .top: MicShape.skin(from: MicShape.grilleTop - 2, to: MicShape.grilleMiddle - 0.5)
        case .bottom: MicShape.skin(from: MicShape.grilleMiddle + 0.5, to: MicShape.grilleBottom + 2)
        case .dial: nil
        }
        if let path = shape?.applying(layout.transform) {
            path.fill(.white.opacity(part == .sensor ? 0.08 : 0.035))
            path.stroke(.white.opacity(0.55), lineWidth: 1)
        }
    }

    private func hint(for part: StageLayout.Part) -> some View {
        let anchor: CGPoint, words: (title: String, action: String)
        switch part {
        case .sensor:
            anchor = layout.point(MicShape.radius - 1, 13)
            words = (ComponentText.sensor.text, (isMuted ? ComponentText.sensorUnmute : .sensorMute).text)
        case .top:
            anchor = layout.point(MicShape.radius + 3, 98)
            words = (ComponentText.zoneTop.text, ComponentText.zoneHint.text)
        case .bottom:
            anchor = layout.point(MicShape.radius + 3, 192)
            words = (ComponentText.zoneBottom.text, ComponentText.zoneHint.text)
        case .dial:
            anchor = layout.point(MicShape.dialRadius + 5, MicShape.bodyBottom + 10)
            words = ([ComponentText.gain.text, gain].compactMap(\.self).joined(separator: " "), ComponentText.gainHint.text)
        }
        return HintLabel(title: words.title, action: words.action)
            .frame(width: max(layout.size.width - anchor.x - 26, 60), alignment: .leading)
            .modifier(Pinned(to: CGPoint(x: anchor.x + 18, y: anchor.y)))
            .background { Leader(from: anchor, to: CGPoint(x: anchor.x + 13, y: anchor.y)) }
    }

    // MARK: State

    private func bracket(for zone: Zone, isSelected: Bool) -> some View {
        let x = -MicShape.radius - 11
        let range = zone == .top ? MicShape.grilleTop...MicShape.grilleMiddle - 5 : MicShape.grilleMiddle + 5...MicShape.grilleBottom
        let color = isSelected ? theme.accent(for: zone) : Color.white.opacity(0.2)
        let top = layout.point(x, range.lowerBound), bottom = layout.point(x, range.upperBound)
        return ZStack {
            Path { path in
                path.move(to: CGPoint(x: top.x + 5, y: top.y))
                path.addLine(to: top)
                path.addLine(to: bottom)
                path.addLine(to: CGPoint(x: bottom.x + 5, y: bottom.y))
            }
            .stroke(color, lineWidth: isSelected ? 2 : 1)
            Text(verbatim: (zone == .top ? ComponentText.zoneTop : .zoneBottom).text)
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                .multilineTextAlignment(.trailing)
                .frame(width: max(top.x - 20, 40), alignment: .trailing)
                .modifier(Pinned(to: CGPoint(x: top.x - 9, y: (top.y + bottom.y) / 2), edge: .trailing))
        }
    }

    private var mutedLabel: some View {
        let top = layout.point(0, -5)
        return HStack(spacing: 5) {
            Image(systemName: "mic.slash.fill").font(.system(size: 10, weight: .semibold))
            Text(verbatim: ComponentText.stateMuted.text).font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 9)
        .frame(height: 22)
        .background(Theme.textPrimary, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .fixedSize()
        .position(x: top.x, y: top.y - 14)
    }
}

private struct HintLabel: View {
    var title: String
    var action: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textPrimary).monospacedDigit()
            Text(verbatim: action).font(.system(size: 11)).foregroundStyle(Theme.textPrimary.opacity(0.78))
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Leader: View {
    var from: CGPoint
    var to: CGPoint

    var body: some View {
        Path { path in
            path.move(to: from)
            path.addLine(to: to)
        }
        .stroke(Theme.textPrimary.opacity(0.7), lineWidth: 1)
    }
}

/// Places a view by the middle of its leading or trailing edge.
private struct Pinned: ViewModifier {
    var point: CGPoint
    var edge: HorizontalAlignment

    init(to point: CGPoint, edge: HorizontalAlignment = .leading) {
        self.point = point
        self.edge = edge
    }

    func body(content: Content) -> some View {
        Color.clear.overlay(alignment: .topLeading) {
            content
                .alignmentGuide(.leading) { $0[edge] }
                .alignmentGuide(.top) { $0[VerticalAlignment.center] }
                .offset(x: point.x, y: point.y)
        }
    }
}
