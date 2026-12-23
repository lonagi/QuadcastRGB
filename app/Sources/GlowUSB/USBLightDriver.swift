// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
import os

/// Drives the light of a real mic. All USB work happens on one queue of its own, so no call here waits for the mic,
/// except `stop`, and that one only briefly.
///
/// Call `show` before `start` to begin with a scene. Until then the light is dark.
/// `links` says `connecting` before `start` and after `stop`.
public final class USBLightDriver: LightDriver {
    private struct Inbox: Sendable {
        var scene: LightScene?
        /// The engine has not picked up `scene` yet, but it will.
        var sceneIsWaiting = false
        var isStopping = false
        var voiceLevel: @Sendable () -> Double = { 0 }
    }

    /// More than the longest transfer, see `USBLightPort.timeout`.
    private static let stopPatience: DispatchTimeInterval = .milliseconds(400)

    private let inbox: OSAllocatedUnfairLock<Inbox>
    private let broadcaster: LinkBroadcaster
    private let engine: QueueBound<LightEngine>

    public convenience init() {
        self.init(timing: LightEngine.Timing()) { IOKitLightBus(queue: $0) }
    }

    init(timing: LightEngine.Timing, makeBus: @Sendable (DispatchQueue) -> any LightBus) {
        let inbox = OSAllocatedUnfairLock(initialState: Inbox())
        let broadcaster = LinkBroadcaster(.connecting)
        self.inbox = inbox
        self.broadcaster = broadcaster
        engine = QueueBound(queue: DispatchQueue(label: "quadcastlight.light", qos: .userInteractive)) { queue in
            LightEngine(
                bus: makeBus(queue), clock: DispatchClock(queue: queue), timing: timing,
                hooks: LightEngine.Hooks(
                    voiceLevel: {
                        let level = inbox.withLock { $0.voiceLevel }
                        return level()
                    },
                    isStopping: { inbox.withLock { $0.isStopping } },
                    linkChanged: { broadcaster.send($0) }
                )
            )
        }
    }

    deinit {
        engine.async { $0.stop() }
    }

    public var links: AsyncStream<LightLink> { broadcaster.subscribe() }

    public func start() {
        inbox.withLock { $0.isStopping = false }
        engine.async { $0.start() }
    }

    /// Waits until the light is let go, so the mic is free for the next program when the app is gone.
    /// If a transfer hangs it gives up after a moment; the system then closes the light together with the app.
    public func stop() {
        inbox.withLock { $0.isStopping = true }
        let done = DispatchSemaphore(value: 0)
        engine.async {
            $0.stop()
            done.signal()
        }
        _ = done.wait(timeout: .now() + Self.stopPatience)
    }

    public func show(_ scene: LightScene?) {
        // However often this is called, at most one update waits in the queue, and it takes the latest scene.
        let isWaiting = inbox.withLock { inbox in
            inbox.scene = scene
            defer { inbox.sceneIsWaiting = true }
            return inbox.sceneIsWaiting
        }
        guard !isWaiting else { return }
        engine.async { [inbox] engine in
            let scene = inbox.withLock { inbox in
                inbox.sceneIsWaiting = false
                return inbox.scene
            }
            engine.show(scene)
        }
    }

    public func retry() {
        engine.async { $0.retry() }
    }

    public func setVoiceLevelSource(_ source: @escaping @Sendable () -> Double) {
        inbox.withLock { $0.voiceLevel = source }
    }
}
