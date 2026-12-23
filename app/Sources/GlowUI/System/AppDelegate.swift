// SPDX-License-Identifier: GPL-2.0-only
import AppKit

/// Start, quit and what macOS tells the app in between.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Launcher.makeModel()
    private var screenWatcher: ScreenWatcher?
    private var signals: [any DispatchSourceSignal] = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Own handler instead of onOpenURL: SwiftUI would open the window for every link.
        NSAppleEventManager.shared().setEventHandler(
            self, andSelector: #selector(open(event:reply:)),
            forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL)
        )
        NSWindow.allowsAutomaticWindowTabbing = false
        // `kill` and a logout that lost patience end here: give the mic back before going.
        signals = [SIGTERM, SIGINT].map(Self.quit(on:))
    }

    /// Not on the main queue: that one may be the reason why somebody wants the app gone.
    private nonisolated static func quit(on number: Int32) -> any DispatchSourceSignal {
        signal(number, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: number, queue: .global(qos: .userInitiated))
        source.setEventHandler {
            leaveSoon()
            DispatchQueue.main.async { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        }
        source.resume()
        return source
    }

    /// A hanging audio or USB driver must never hold up a logout, so the app goes after a moment whatever happens.
    private nonisolated static func leaveSoon() {
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1.5) { _exit(0) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        screenWatcher = ScreenWatcher { [model] in
            model.screenChanged(isAsleep: $0)
        } onUserChange: { [model] in
            model.userChanged(isInFront: $0)
        }
        if wasOpenedAtLogin {
            mainWindow?.close()
            // Closed before it was ever drawn, so its WindowReader has nothing to report.
            model.mainWindowChanged(isOpen: false, isVisible: false)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) { model.refreshSystemState() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// A click on the Dock icon, or a second start of the app. The menu bar item counts as a visible window for macOS,
    /// so without this nothing would happen.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard let mainWindow, !mainWindow.isVisible else { return true }
        model.prepareToShowWindow()
        if mainWindow.isMiniaturized { mainWindow.deminiaturize(nil) }
        mainWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        return false
    }

    /// Never in the way of a logout or a shutdown.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply { .terminateNow }

    func applicationWillTerminate(_ notification: Notification) {
        Self.leaveSoon()
        model.stop()
    }

    @objc private func open(event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let text = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: text), let command = LinkCommand(url) else { return }
        model.perform(command)
    }

    /// SwiftUI keeps the window when it is closed.
    private var mainWindow: NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue.hasPrefix(QuadCastLightApp.mainWindow) == true }
    }

    private var wasOpenedAtLogin: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}
