// SPDX-License-Identifier: GPL-2.0-only
import AppKit

/// Everything the app asks of macOS besides the mic itself. Demo and tests bring their own.
@MainActor
struct SystemServices {
    var hotKeys: any HotKeyRegistry
    var loginItem: any LoginItem
    /// true shows the app in the Dock, false leaves only the menu bar item.
    var setDockIcon: (Bool) -> Void
    var open: (URL) -> Void
    var checkForUpdates: (AppVersion) async -> UpdateStatus
    /// The background script of the old command line setup, if it is installed.
    var hasOldBackgroundScript: () -> Bool
    var showOldBackgroundScript: () -> Void
    var isUsedBySystem: (KeyShortcut) -> Bool

    static let mac = SystemServices(
        hotKeys: CarbonHotKeys(),
        loginItem: SystemLoginItem(),
        setDockIcon: { visible in
            let policy: NSApplication.ActivationPolicy = visible ? .regular : .accessory
            if NSApp.activationPolicy() != policy { NSApp.setActivationPolicy(policy) }
        },
        open: { NSWorkspace.shared.open($0) },
        checkForUpdates: { await UpdateCheck.run(current: $0) },
        hasOldBackgroundScript: { FileManager.default.fileExists(atPath: oldBackgroundScript.path(percentEncoded: false)) },
        showOldBackgroundScript: { NSWorkspace.shared.activateFileViewerSelecting([oldBackgroundScript]) },
        isUsedBySystem: \.isUsedBySystem
    )

    private static let oldBackgroundScript = URL.homeDirectory.appending(path: "Library/LaunchAgents/com.quadcastrgb.autostart.plist")
}

/// Pages the app links to.
enum Pages {
    static let project = URL(string: "https://github.com/lonagi/QuadcastRGB")!
    static let protocolCredit = URL(string: "https://gitlab.com/Ors1mer/QuadcastRGB")!
    static let microphonePrivacy = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!
}
