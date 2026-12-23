// SPDX-License-Identifier: GPL-2.0-only
import SwiftUI

/// The most important button of the app: large, and it says in words whether you can be heard.
struct MuteButton: View {
    var model: AppModel
    var isCompact = false

    var body: some View {
        Button { model.toggleMute() } label: {
            HStack(spacing: 12) {
                Image(systemName: model.isMuted ? "mic.slash.fill" : "mic.fill")
                    .font(.system(size: isCompact ? 16 : 20, weight: .medium))
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: isCompact ? 13 : 15, weight: .semibold))
                    Text(detail).font(.system(size: 12)).opacity(0.7)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if let shortcut = model.settings.shortcuts[.toggleMute] {
                    ShortcutCaps(shortcut: shortcut)
                }
            }
            .padding(.horizontal, isCompact ? 10 : 14)
            .padding(.vertical, 7)
            .frame(minHeight: isCompact ? 48 : 60)
        }
        .buttonStyle(MuteButtonStyle(isMuted: model.canMute && model.isMuted))
        .disabled(!model.canMute)
    }

    private var title: LocalizedStringResource {
        if !model.canMute { return .ui("mute.unavailable") }
        return model.isMuted ? .ui("mute.muted") : .ui("mute.live")
    }

    private var detail: LocalizedStringResource {
        if !model.canMute { return .ui("mute.unavailable.detail") }
        if model.settings.pushToTalkIsOn, let shortcut = model.settings.shortcuts[.pushToTalk] {
            if model.isMuted { return .ui("mute.pushToTalk \(shortcut.title)") }
            // Another app may have opened the mic: then there is no key to let go.
            if model.isHoldingToTalk { return .ui("mute.pushToTalk.live") }
        }
        if !model.isMuted { return .ui("mute.live.detail") }
        return isCompact ? .ui("mute.muted.short") : .ui("mute.muted.detail")
    }
}

/// Live is lit by the mic. Muted is a white sign, the same as the one over the mic in the picture.
private struct MuteButtonStyle: ButtonStyle {
    var isMuted: Bool

    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        PhaseReader(isPressed: configuration.isPressed) { phase in
            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
            configuration.label
                .foregroundStyle(isMuted ? Theme.ink : Theme.textPrimary)
                .background {
                    if isMuted {
                        shape.fill(phase.contains(.hovered) ? .white : Theme.textPrimary)
                    } else {
                        shape.fill(phase.contains(.hovered) ? Theme.raisedHover : Theme.raised)
                        shape.fill(theme.accent.opacity(phase.contains(.disabled) ? 0 : 0.13))
                    }
                }
                .overlay {
                    if !isMuted { shape.strokeBorder(phase.contains(.disabled) ? Theme.hairline : theme.accent, lineWidth: 1.5) }
                }
                .overlay { shape.fill(.black.opacity(phase.contains(.pressed) ? 0.2 : 0)) }
                .opacity(phase.contains(.disabled) ? 0.5 : 1)
                .contentShape(shape)
                .focusRing(phase.contains(.focused), radius: 10)
        }
    }
}

/// A shortcut drawn as a key.
struct ShortcutCaps: View {
    var shortcut: KeyShortcut

    var body: some View {
        Text(verbatim: shortcut.title)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 7)
            .frame(minHeight: 22)
            .background {
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.well)
                RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1)
            }
            .fixedSize()
    }
}
