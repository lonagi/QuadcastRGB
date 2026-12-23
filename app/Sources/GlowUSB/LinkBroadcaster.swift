// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
import os

/// Remembers the current link and tells every subscriber about changes.
final class LinkBroadcaster: Sendable {
    private struct State {
        var link: LightLink
        var subscribers: [UUID: AsyncStream<LightLink>.Continuation] = [:]
    }
    private let state: OSAllocatedUnfairLock<State>

    init(_ link: LightLink) { state = OSAllocatedUnfairLock(initialState: State(link: link)) }

    deinit {
        // Outside of the lock: finishing a stream calls back into `unsubscribe`.
        let subscribers = state.withLock { $0.subscribers }
        for continuation in subscribers.values { continuation.finish() }
    }

    func send(_ link: LightLink) {
        // Inside the lock, so that nobody sees two changes in the wrong order.
        state.withLock { state in
            guard state.link != link else { return }
            state.link = link
            for continuation in state.subscribers.values { continuation.yield(link) }
        }
    }

    /// A new stream that starts with the current link.
    func subscribe() -> AsyncStream<LightLink> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: LightLink.self)
        continuation.onTermination = { [weak self] _ in self?.unsubscribe(id) }
        state.withLock { state in
            state.subscribers[id] = continuation
            continuation.yield(state.link)
        }
        return stream
    }

    private func unsubscribe(_ id: UUID) {
        // The continuation is let go after the lock is.
        _ = state.withLock { $0.subscribers.removeValue(forKey: id) }
    }
}
