// SPDX-License-Identifier: GPL-2.0-only
import ServiceManagement

enum LoginItemStatus: Hashable, Sendable {
    case off, on
    /// The user has to allow it in System Settings first.
    case needsApproval
    /// Not possible from here, for example when the app does not run from an app bundle.
    case unavailable
}

@MainActor
protocol LoginItem: AnyObject {
    var status: LoginItemStatus { get }
    func setEnabled(_ enabled: Bool)
    func openSystemSettings()
}

@MainActor
final class SystemLoginItem: LoginItem {
    var status: LoginItemStatus {
        guard Bundle.main.bundleIdentifier != nil else { return .unavailable }
        return switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        // macOS says notFound until the app has been registered once.
        case .notRegistered, .notFound: .off
        @unknown default: .off
        }
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("QuadCast Light login item: %@", error.localizedDescription)
        }
    }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}
