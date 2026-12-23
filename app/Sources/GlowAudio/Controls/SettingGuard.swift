// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// When to put a setting back after somebody else changed it.
///
/// Two kinds of "somebody" look very different. Automatic gain in Chrome and Zoom moves the gain again and again
/// but slowly: 433 changes logged on a real Mac were never closer than 2 s, with at most 3 in 10 s, 9 in a minute
/// and 13 in two. Those must always be undone at once. A second guard that wants another value answers within
/// milliseconds or on a short timer, forever. Hence a budget of tries that refills slowly: automatic gain never
/// empties it, another guard does, and then the tries become rare until things calm down.
struct RestorePolicy {
    private static let budget = 6.0
    private static let secondsPerRefill = 10.0
    private static let firstPause: TimeInterval = 5
    private static let longestPause: TimeInterval = 60

    private var tries = budget
    private var lastTry = -TimeInterval.infinity
    /// 0 while tries are free.
    private var pause: TimeInterval = 0

    /// Seconds to wait before the next try, 0 for right now. Ask only when the setting is wrong.
    mutating func wait(at now: TimeInterval) -> TimeInterval {
        guard pause > 0 else { return 0 }
        if now - lastTry >= max(Self.longestPause, 2 * pause) {
            // The last try held for a long time: this is a new story.
            self = RestorePolicy()
            return 0
        }
        return max(0, lastTry + pause - now)
    }

    mutating func noteTry(at now: TimeInterval) {
        if pause > 0 {
            pause = min(2 * pause, Self.longestPause)
        } else {
            tries = min(Self.budget, tries + (now - lastTry) / Self.secondsPerRefill) - 1
            if tries < 1 { pause = Self.firstPause }
        }
        lastTry = now
    }
}

/// Keeps one setting the way the user wants it, following `RestorePolicy`.
@MainActor
final class SettingGuard {
    private let scheduler: any Scheduler
    private let firstWait: TimeInterval
    private let recheckAfter: TimeInterval
    private let isWrong: @MainActor () -> Bool
    private let restore: @MainActor () -> Void

    private var policy = RestorePolicy()
    private var planned: ScheduledWork?

    /// - Parameters:
    ///   - firstWait: lets a change finish before it is undone.
    ///   - recheckAfter: how long a try needs to show its effect. No second try happens before that.
    init(
        scheduler: any Scheduler, firstWait: TimeInterval, recheckAfter: TimeInterval,
        isWrong: @escaping @MainActor () -> Bool, restore: @escaping @MainActor () -> Void
    ) {
        self.scheduler = scheduler
        self.firstWait = firstWait
        self.recheckAfter = recheckAfter
        self.isWrong = isWrong
        self.restore = restore
    }

    /// Call whenever the setting may have changed.
    func check() {
        guard planned == nil, isWrong() else { return }
        let wait = max(firstWait, policy.wait(at: scheduler.now))
        guard wait > 0 else { return tryToRestore() }
        plan(after: wait) { [weak self] in
            guard let self, isWrong() else { return }
            tryToRestore()
        }
    }

    /// Forgets old fights: the user chose something new, or the mic was plugged in again.
    func reset() {
        planned?.cancel()
        planned = nil
        policy = RestorePolicy()
    }

    private func tryToRestore() {
        policy.noteTry(at: scheduler.now)
        // Planned first: `restore` reports its own change and would come back here.
        plan(after: recheckAfter) { [weak self] in self?.check() }
        restore()
    }

    private func plan(after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        planned = scheduler.after(delay) { [weak self] in
            self?.planned = nil
            action()
        }
    }
}
