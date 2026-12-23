// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// Time for everything that waits. Tests move it by hand.
@MainActor
protocol Scheduler: AnyObject {
    /// Seconds, does not run while the Mac sleeps.
    var now: TimeInterval { get }
    func after(_ delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> ScheduledWork
}

@MainActor
final class ScheduledWork {
    private var onCancel: (@MainActor () -> Void)?
    init(onCancel: @escaping @MainActor () -> Void) { self.onCancel = onCancel }
    func cancel() {
        onCancel?()
        onCancel = nil
    }
}

@MainActor
final class MainScheduler: Scheduler {
    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func after(_ delay: TimeInterval, _ action: @escaping @MainActor () -> Void) -> ScheduledWork {
        let item = DispatchWorkItem { MainActor.assumeIsolated { action() } }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        return ScheduledWork { item.cancel() }
    }
}

/// One change often arrives as several notifications (one per channel). This answers all of them once.
@MainActor
final class Coalesced {
    private let scheduler: any Scheduler
    private let action: @MainActor () -> Void
    private var pending: ScheduledWork?

    init(_ scheduler: any Scheduler, _ action: @escaping @MainActor () -> Void) {
        self.scheduler = scheduler
        self.action = action
    }

    func trigger() {
        guard pending == nil else { return }
        pending = scheduler.after(0) { [weak self] in
            self?.pending = nil
            self?.action()
        }
    }

    func cancel() {
        pending?.cancel()
        pending = nil
    }
}
