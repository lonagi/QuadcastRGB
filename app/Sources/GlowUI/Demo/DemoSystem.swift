// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// Takes shortcuts without claiming them from other apps.
@MainActor
final class DemoHotKeys: HotKeyRegistry {
    var onPress: ((ShortcutAction) -> Void)?
    var onRelease: ((ShortcutAction) -> Void)?
    private(set) var registered: [ShortcutAction: KeyShortcut] = [:]
    var refused: Set<ShortcutAction> = []

    func register(_ shortcuts: [ShortcutAction: KeyShortcut]) -> Set<ShortcutAction> {
        registered = shortcuts
        return refused.intersection(shortcuts.keys)
    }
}

@MainActor
final class DemoLoginItem: LoginItem {
    var status: LoginItemStatus = .off
    func setEnabled(_ enabled: Bool) { status = enabled ? .on : .off }
    func openSystemSettings() {}
}

extension SystemServices {
    /// The real app without its lasting effects: no global shortcuts, no login item, no network.
    static func demo(hasOldBackgroundScript: Bool = false, setDockIcon: @escaping (Bool) -> Void = { _ in }) -> SystemServices {
        SystemServices(
            hotKeys: DemoHotKeys(),
            loginItem: DemoLoginItem(),
            setDockIcon: setDockIcon,
            open: { _ in },
            checkForUpdates: { _ in .upToDate },
            hasOldBackgroundScript: { hasOldBackgroundScript },
            showOldBackgroundScript: {},
            isUsedBySystem: { _ in false }
        )
    }
}
