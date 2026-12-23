// SPDX-License-Identifier: GPL-2.0-only
import AppKit

/// Two copies would fight over the light, so the second one shows the first and leaves.
@MainActor
enum SingleInstance {
    static var isAnotherRunning: Bool { other != nil }

    static func showOther() -> Never {
        guard let other, let url = other.bundleURL else { exit(0) }
        // Opening a running app sends it a reopen event, which brings back a closed window.
        let isDone = DispatchSemaphore(value: 0)
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in isDone.signal() }
        _ = isDone.wait(timeout: .now() + 2)
        exit(0)
    }

    private static var other: NSRunningApplication? {
        guard let id = Bundle.main.bundleIdentifier else { return nil }
        let own = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .first { $0.processIdentifier != own && !$0.isTerminated }
    }
}
