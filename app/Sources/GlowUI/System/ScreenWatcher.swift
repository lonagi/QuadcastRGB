// SPDX-License-Identifier: GPL-2.0-only
import AppKit

/// Tells when nobody can see the screen (display asleep, screen locked or another user in front), and when another user
/// takes over the Mac.
@MainActor
final class ScreenWatcher: NSObject {
    private enum Reason: Hashable { case asleep, locked, otherUser }
    private var reasons: Set<Reason> = []
    private let onChange: (Bool) -> Void
    private let onUserChange: (Bool) -> Void

    init(onChange: @escaping (_ isAsleep: Bool) -> Void, onUserChange: @escaping (_ isInFront: Bool) -> Void) {
        self.onChange = onChange
        self.onUserChange = onUserChange
        super.init()
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(screensSlept), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(screensWoke), name: NSWorkspace.screensDidWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(userLeft), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(userCameBack), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(
            self, selector: #selector(screenLocked), name: Notification.Name("com.apple.screenIsLocked"), object: nil,
            suspensionBehavior: .deliverImmediately
        )
        distributed.addObserver(
            self, selector: #selector(screenUnlocked), name: Notification.Name("com.apple.screenIsUnlocked"), object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    @objc private func screensSlept() { update { $0.insert(.asleep) } }
    @objc private func screensWoke() { update { $0.remove(.asleep) } }
    @objc private func userLeft() {
        update { $0.insert(.otherUser) }
        onUserChange(false)
    }

    @objc private func userCameBack() {
        update { $0.remove(.otherUser) }
        onUserChange(true)
    }

    @objc private func screenLocked() { update { $0.insert(.locked) } }
    @objc private func screenUnlocked() { update { $0.remove(.locked) } }

    private func update(_ change: (inout Set<Reason>) -> Void) {
        let before = reasons.isEmpty
        change(&reasons)
        if reasons.isEmpty != before { onChange(!reasons.isEmpty) }
    }
}
