// SPDX-License-Identifier: GPL-2.0-only
import GlowCore
import SwiftUI

/// Says what is wrong or missing and offers the way out.
struct Notice<Actions: View>: View {
    var title: LocalizedStringResource
    var text: LocalizedStringResource
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                Text(text).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            if Actions.self != EmptyView.self { HStack(spacing: 8) { actions } }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LitSurface(fill: Theme.raised, radius: 10))
    }
}

/// Asks for the microphone at the place that needs it. Empty once it is allowed.
struct PermissionNotice: View {
    var model: AppModel
    var title: LocalizedStringResource
    var reason: LocalizedStringResource

    var body: some View {
        switch model.permission {
        case .granted: EmptyView()
        case .notAsked:
            Notice(title: title, text: reason) { button(.ui("permission.allow")) }
        case .denied:
            Notice(title: .ui("permission.denied.title"), text: .ui("permission.denied")) { button(.ui("permission.openSettings")) }
        }
    }

    private func button(_ title: LocalizedStringResource) -> some View {
        Button { Task { await model.askForMicrophone() } } label: { Text(title) }.buttonStyle(.glowPrimary)
    }
}

/// Why the light does not follow the app. Empty while it does.
struct LightProblemNotice: View {
    var model: AppModel

    var body: some View {
        switch model.problem {
        case .busy(byOldScript: true):
            Notice(title: .ui("status.busy"), text: .ui("problem.busy.script")) {
                Button { model.system.showOldBackgroundScript() } label: { Text(.ui("problem.busy.script.show")) }.buttonStyle(.glowPrimary)
                retry.buttonStyle(.glowQuiet)
            }
        case .busy(byOldScript: false):
            Notice(title: .ui("status.busy"), text: .ui("problem.busy")) { retry.buttonStyle(.glowPrimary) }
        case .failed(let reason):
            Notice(title: .ui("status.failed"), text: .ui("problem.failed \(reason)")) { retry.buttonStyle(.glowPrimary) }
        case .lightMissing:
            Notice(title: .ui("status.lightMissing"), text: .ui("problem.lightMissing")) { retry.buttonStyle(.glowPrimary) }
        case nil:
            if model.link == .noMic {
                Notice(title: .ui("status.noMic"), text: .ui("problem.noMic")) { EmptyView() }
            }
        }
    }

    private var retry: some View {
        Button { model.retryLight() } label: { Text(.ui("problem.retry")) }
    }
}
