// SPDX-License-Identifier: GPL-2.0-only
import os

/// Numbers the audio thread passes to the rest of the app.
struct TapReading: Sendable, Equatable {
    /// Smoothed level, 0...1.
    var level = 0.0
    /// Seconds of sound kept so far, when the tap records.
    var recorded = 0.0
    /// The recording has reached its full length.
    var isFull = false
    /// Moves on with every buffer, so a stalled device can be told from silence.
    var buffers = 0
}

/// Carries `TapReading` out of the audio thread.
///
/// Swift's own atomics need macOS 15 and this app runs on 14.2. So the numbers sit behind an unfair lock which the
/// audio thread only ever *tries*: one compare-and-swap that never waits. If a reader is copying these few numbers
/// at that very moment, the audio thread skips this update and the next buffer, some 10 ms later, brings a newer one.
/// Nothing gets lost, because each reading is complete by itself.
///
/// @unchecked Sendable: both pointers never change, and `value` is touched only while `lock` is held.
final class Handoff: @unchecked Sendable {
    private let lock: UnsafeMutablePointer<os_unfair_lock_s>
    private let value: UnsafeMutablePointer<TapReading>

    init() {
        lock = .allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock_s())
        value = .allocate(capacity: 1)
        value.initialize(to: TapReading())
    }

    deinit {
        lock.deallocate()
        value.deallocate()
    }

    func read() -> TapReading {
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        return value.pointee
    }

    /// Not for the audio thread: waits for the lock.
    func reset() {
        os_unfair_lock_lock(lock)
        defer { os_unfair_lock_unlock(lock) }
        value.pointee = TapReading()
    }

    /// The audio thread's end: two plain pointers, so using it does not even touch a reference count.
    /// Valid only while the `Handoff` is alive.
    var writer: Writer { Writer(lock: lock, value: value) }

    struct Writer {
        fileprivate let lock: UnsafeMutablePointer<os_unfair_lock_s>
        fileprivate let value: UnsafeMutablePointer<TapReading>

        @discardableResult
        func offer(_ reading: TapReading) -> Bool {
            guard os_unfair_lock_trylock(lock) else { return false }
            value.pointee = reading
            os_unfair_lock_unlock(lock)
            return true
        }
    }
}
