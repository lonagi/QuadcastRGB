// SPDX-License-Identifier: GPL-2.0-only
import SwiftUI

/// A row with a title, an optional one-line explanation and a switch. The whole row can be clicked.
public struct GlowSwitch: View {
    private let title: LocalizedStringResource
    private let detail: LocalizedStringResource?
    @Binding private var isOn: Bool

    public init(_ title: LocalizedStringResource, detail: LocalizedStringResource? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        _isOn = isOn
    }

    public var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13)).foregroundStyle(Theme.textPrimary)
                    if let detail {
                        Text(detail).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(SwitchRowStyle(isOn: isOn))
        .accessibilityRepresentation {
            let toggle = Toggle(isOn: $isOn) { Text(title) }
                .toggleStyle(.switch)
                .labelsHidden()
                .accessibilityLabel(Text(title))
            if let detail { toggle.accessibilityHint(Text(detail)) } else { toggle }
        }
    }
}

private struct SwitchRowStyle: ButtonStyle {
    var isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        PhaseReader(isPressed: configuration.isPressed) { phase in
            HStack(spacing: 0) {
                configuration.label
                SwitchFace(isOn: isOn, phase: phase)
            }
            .contentShape(Rectangle())
            .opacity(phase.contains(.disabled) ? 0.42 : 1)
        }
    }
}

/// The picture of the switch.
struct SwitchFace: View {
    var isOn: Bool
    var phase: ControlPhase = []

    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let track = RoundedRectangle(cornerRadius: 10, style: .circular)
        track
            .fill(isOn ? theme.accent : Theme.well)
            .overlay { track.inset(by: 0.5).stroke(isOn ? .white.opacity(0.22) : .white.opacity(phase.contains(.hovered) ? 0.26 : 0.16), lineWidth: 1) }
            .overlay(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? Theme.ink : (phase.contains(.hovered) ? Theme.textPrimary : Theme.textSecondary))
                    .frame(width: phase.contains(.pressed) ? 17 : 14, height: 14)
                    .padding(3)
            }
            .frame(width: 36, height: 20)
            .focusRing(phase.contains(.focused), radius: 10)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isOn)
    }
}
