// SPDX-License-Identifier: GPL-2.0-only
import AppKit
import GlowCore
import SwiftUI

/// What the light tells about the mic: muted, on air, screen asleep.
struct ReactionsTab: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ReactionPanel(
                model: model, kind: .muted, rule: $model.reactions.muted,
                title: .ui("reactions.muted"), detail: .ui("reactions.muted.detail")
            ) { EmptyView() }
            ReactionPanel(
                model: model, kind: .onAir, rule: $model.reactions.onAir,
                title: .ui("reactions.onAir"), detail: .ui("reactions.onAir.detail")
            ) { ListenersRow(model: model) }
            GlowPanel {
                GlowSwitch(.ui("reactions.sleep"), detail: .ui("reactions.sleep.detail"), isOn: $model.reactions.offWhenScreenSleeps)
            }
            Text(.ui("reactions.order"))
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
        .onDisappear { model.openReaction = nil }
    }
}

private struct ReactionPanel<Extra: View>: View {
    @Bindable var model: AppModel
    var kind: ReactionKind
    @Binding var rule: Reactions.Rule
    var title: LocalizedStringResource
    var detail: LocalizedStringResource
    @ViewBuilder var extra: Extra

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GlowPanel {
            VStack(alignment: .leading, spacing: 14) {
                GlowSwitch(title, detail: detail, isOn: $rule.isOn)
                HStack(spacing: 12) {
                    ScenePreview(scene: rule.scene).frame(width: 52, height: 34)
                    Text(summary).font(.system(size: 13)).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    Spacer(minLength: 8)
                    Button {
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { model.openReaction = isOpen ? nil : kind }
                    } label: { Text(isOpen ? .ui("reactions.done") : .ui("reactions.edit")) }
                        .buttonStyle(.glowQuiet)
                }
                .disabled(!rule.isOn)
                .opacity(rule.isOn ? 1 : 0.5)
                if isOpen {
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                    StyleEditor(scene: $rule.scene, zone: $model.zone, memory: $model.styleMemory, model: model)
                }
                extra
            }
        }
        .onChange(of: rule.isOn) { if !rule.isOn, isOpen { model.openReaction = nil } }
    }

    private var isOpen: Bool { model.openReaction == kind }

    /// "Solid", or "Top: solid, bottom: candle" when the halves have different effects.
    private var summary: String {
        let top = rule.scene.top.effect, bottom = rule.scene.style(for: .bottom).effect
        guard top != bottom else { return String(localized: top.title) }
        func lowercased(_ effect: EffectKind) -> String { String(localized: effect.title).lowercased(with: Words.locale) }
        return .ui("reactions.halves \(lowercased(top)) \(lowercased(bottom))")
    }
}

/// Who records from the mic at the moment.
struct ListenersRow: View {
    var model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            ForEach(model.sound.listeners.prefix(4)) { AppIcon(app: $0) }
            Text(verbatim: model.listenersText ?? .ui("listeners.none"))
                .font(.system(size: 12))
                .foregroundStyle(model.listenersText == nil ? Theme.textSecondary : Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 20)
        .accessibilityElement(children: .combine)
    }
}

private struct AppIcon: View {
    var app: ListeningApp

    var body: some View {
        Image(nsImage: icon).resizable().frame(width: 20, height: 20).accessibilityHidden(true)
    }

    private var icon: NSImage {
        if let bundleID = app.bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false))
        }
        return NSWorkspace.shared.icon(for: .applicationBundle)
    }
}
