// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore

/// Time as the engine sees it: a clock and one alarm.
protocol EngineClock: AnyObject {
    /// Same time base as `LightClock`.
    var now: TimeInterval { get }
    /// Calls `action` once at `time`. Replaces the alarm set before. `isFrame` asks for exact timing.
    func setAlarm(at time: TimeInterval, isFrame: Bool, _ action: @escaping () -> Void)
    func cancelAlarm()
}

/// The real clock. The alarm fires on `queue`, and all other calls have to come from there too.
final class DispatchClock: EngineClock {
    private let timer: any DispatchSourceTimer
    private var action: (() -> Void)?
    private var activity: (any NSObjectProtocol)?

    init(queue: DispatchQueue) {
        timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        timer.setEventHandler { [weak self] in self?.fire() }
        timer.schedule(deadline: .distantFuture)
        timer.activate()
    }

    deinit {
        timer.cancel()
        setAppNapAllowed(true)
    }

    var now: TimeInterval { LightClock.now }

    func setAlarm(at time: TimeInterval, isFrame: Bool, _ action: @escaping () -> Void) {
        self.action = action
        setAppNapAllowed(!isFrame)
        timer.schedule(
            deadline: DispatchTime(uptimeNanoseconds: UInt64(max(time, 0) * 1e9)),
            leeway: isFrame ? .milliseconds(1) : .milliseconds(100)
        )
    }

    func cancelAlarm() {
        action = nil
        setAppNapAllowed(true)
        timer.schedule(deadline: .distantFuture)
    }

    private func fire() {
        let action = action
        self.action = nil
        action?()
    }

    /// App Nap would stretch the time between frames, and the mic falls back to its factory rainbow when they are late.
    /// The Mac may still go to sleep, and the app may still be ended at logout.
    private func setAppNapAllowed(_ allowed: Bool) {
        if allowed, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        } else if !allowed, activity == nil {
            let options = ProcessInfo.ActivityOptions.userInitiatedAllowingIdleSystemSleep.subtracting(.suddenTerminationDisabled)
            activity = ProcessInfo.processInfo.beginActivity(options: options, reason: "Sending light to the microphone")
        }
    }
}
