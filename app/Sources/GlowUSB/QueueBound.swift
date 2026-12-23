// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// An object that lives on one serial queue.
///
/// `@unchecked Sendable` is safe because the object cannot be reached from anywhere else: `make` is `@Sendable`,
/// so it builds the object from values that are safe to share; the object is private; and the only way to it
/// is a block that runs on the serial queue.
final class QueueBound<Object>: @unchecked Sendable {
    private let queue: DispatchQueue
    private let object: Object

    init(queue: DispatchQueue, make: @Sendable (DispatchQueue) -> Object) {
        self.queue = queue
        object = make(queue)
    }

    /// The block also keeps the object alive until it has run.
    func async(_ body: @escaping @Sendable (Object) -> Void) {
        queue.async { body(self.object) }
    }
}
