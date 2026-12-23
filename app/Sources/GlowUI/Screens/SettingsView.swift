// SPDX-License-Identifier: GPL-2.0-only
import SwiftUI

/// The standard Settings window.
struct SettingsView: View {
    @Bindable var model: AppModel

    static let width: CGFloat = 520

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            general
            shortcuts
            updates
            about
        }
        .padding(20)
        .frame(width: Self.width)
        .background(Theme.room)
        .glowTheme(isAnimated: model.decision.scene?.isAnimated ?? false, scene: model.decision.scene?.id) { model.frame(at: $0) }
        .preferredColorScheme(.dark)
        .onAppear { model.refreshSystemState() }
    }

    private var general: some View {
        GlowPanel {
            VStack(alignment: .leading, spacing: 14) {
                if model.loginItemStatus != .unavailable {
                    GlowSwitch(.ui("settings.login"), detail: .ui("settings.login.detail"), isOn: $model.opensAtLogin)
                    if model.loginItemStatus == .needsApproval {
                        Notice(title: .ui("settings.login.approval"), text: .ui("settings.login.approval.detail")) {
                            Button { model.system.loginItem.openSystemSettings() } label: { Text(.ui("permission.openSettings")) }
                                .buttonStyle(.glowPrimary)
                        }
                    }
                }
                GlowSwitch(.ui("settings.menuBar"), detail: .ui("settings.menuBar.detail"), isOn: $model.settings.showsMenuBarIcon)
                    .disabled(!model.settings.keepsDockIcon)
                GlowSwitch(.ui("settings.dock"), detail: .ui("settings.dock.detail"), isOn: $model.settings.keepsDockIcon)
                    .disabled(!model.settings.showsMenuBarIcon)
                hint(.ui("settings.oneStays"))
            }
        }
    }

    private var shortcuts: some View {
        GlowPanel {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(.ui("settings.shortcuts"), detail: .ui("settings.shortcuts.detail"))
                ForEach(ShortcutAction.allCases, id: \.self) { action in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            Text(action.title).font(.system(size: 13)).foregroundStyle(Theme.textPrimary)
                            Spacer(minLength: 0)
                            ShortcutRecorder(model: model, action: action)
                        }
                        if action == .pushToTalk, model.settings.shortcuts[action] != nil, !model.settings.pushToTalkIsOn {
                            hint(.ui("settings.pushToTalk.off"))
                        }
                    }
                }
            }
        }
    }

    private func hint(_ text: LocalizedStringResource) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Theme.textSecondary).fixedSize(horizontal: false, vertical: true)
    }

    private var updates: some View {
        GlowPanel {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(.ui("settings.version \(model.version.description)")).font(.system(size: 13)).foregroundStyle(Theme.textPrimary)
                    Text(updateText).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if case .available(_, let page) = model.updateStatus {
                    Button { model.system.open(page) } label: { Text(.ui("updates.download")) }.buttonStyle(.glowPrimary)
                } else {
                    Button { Task { await model.checkForUpdates() } } label: { Text(.ui("updates.check")) }
                        .buttonStyle(.glowQuiet)
                        .disabled(model.updateStatus == .checking)
                }
            }
        }
    }

    private var updateText: LocalizedStringResource {
        switch model.updateStatus {
        case .notChecked: .ui("updates.detail")
        case .checking: .ui("updates.checking")
        case .upToDate: .ui("updates.upToDate")
        case .failed: .ui("updates.failed")
        case .available(let version, _): .ui("updates.available \(version)")
        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(.ui("about.licence"))
            Text(.ui("about.credit"))
            Text(.ui("about.unofficial"))
            HStack(spacing: 8) {
                Button { model.system.open(Pages.project) } label: { Text(.ui("about.source")) }.buttonStyle(.glowQuiet)
                Button { model.system.open(Pages.protocolCredit) } label: { Text(verbatim: "quadcastrgb") }.buttonStyle(.glowQuiet)
            }
            .padding(.top, 4)
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 4)
    }
}
