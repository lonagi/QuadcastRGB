// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import Foundation

@MainActor
final class SystemAudioHAL: AudioHAL {
    func isSettable(_ property: AudioProperty, of object: AudioObjectID) -> Bool {
        var address = property.address
        var settable = DarwinBoolean(false)
        return AudioObjectHasProperty(object, &address)
            && AudioObjectIsPropertySettable(object, &address, &settable) == noErr
            && settable.boolValue
    }

    func float(_ property: AudioProperty, of object: AudioObjectID) -> Float32? {
        read(property, of: object, initial: Float32(0))
    }

    func double(_ property: AudioProperty, of object: AudioObjectID) -> Float64? {
        read(property, of: object, initial: Float64(0))
    }

    func number(_ property: AudioProperty, of object: AudioObjectID) -> UInt32? {
        read(property, of: object, initial: UInt32(0))
    }

    func text(_ property: AudioProperty, of object: AudioObjectID) -> String? {
        let value = read(property, of: object, initial: Unmanaged<CFString>?.none) ?? nil
        return value.map { $0.takeRetainedValue() as String }
    }

    func ids(_ property: AudioProperty, of object: AudioObjectID) -> [AudioObjectID] {
        var address = property.address
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        let stride = MemoryLayout<AudioObjectID>.stride
        var ids = [AudioObjectID](repeating: kAudioObjectUnknown, count: Int(size) / stride)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &ids) == noErr else { return [] }
        // The list may have become shorter between the two calls.
        return Array(ids.prefix(Int(size) / stride))
    }

    func set(_ property: AudioProperty, of object: AudioObjectID, to value: Float32) {
        write(property, of: object, value)
    }

    func set(_ property: AudioProperty, of object: AudioObjectID, to value: UInt32) {
        write(property, of: object, value)
    }

    func listen(
        to property: AudioProperty, of object: AudioObjectID, _ handler: @escaping @MainActor () -> Void
    ) -> HALListener {
        let ticket = ListenerTickets.issue(handler)
        let client = UnsafeMutableRawPointer(bitPattern: ticket)
        var address = property.address
        AudioObjectAddPropertyListener(object, &address, propertyDidChange, client)
        return HALListener {
            ListenerTickets.revoke(ticket)
            var address = property.address
            AudioObjectRemovePropertyListener(object, &address, propertyDidChange, client)
        }
    }

    private func read<Value>(_ property: AudioProperty, of object: AudioObjectID, initial: Value) -> Value? {
        var address = property.address
        var size = UInt32(MemoryLayout<Value>.size)
        var value = initial
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
        }
        return status == noErr ? value : nil
    }

    private func write<Value>(_ property: AudioProperty, of object: AudioObjectID, _ value: Value) {
        var address = property.address
        // A failed write needs no handling here: the control reads itself back a moment later and shows the truth.
        _ = withUnsafePointer(to: value) {
            AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<Value>.size), $0)
        }
    }
}

/// CoreAudio gets a number instead of a pointer to an object. A notification that was already on its way when
/// the listener was removed then finds nothing, instead of freed memory.
/// (The block based API is no option: Swift makes a new block on every call, so removing one silently fails.)
@MainActor
private enum ListenerTickets {
    private static var handlers: [UInt: @MainActor () -> Void] = [:]
    private static var last: UInt = 0

    static func issue(_ handler: @escaping @MainActor () -> Void) -> UInt {
        last += 1
        handlers[last] = handler
        return last
    }

    static func revoke(_ ticket: UInt) { handlers[ticket] = nil }
    static func call(_ ticket: UInt) { handlers[ticket]?() }
}

/// Runs on a CoreAudio thread.
private func propertyDidChange(
    _: AudioObjectID, _: UInt32, _: UnsafePointer<AudioObjectPropertyAddress>, client: UnsafeMutableRawPointer?
) -> OSStatus {
    let ticket = UInt(bitPattern: client)
    DispatchQueue.main.async { MainActor.assumeIsolated { ListenerTickets.call(ticket) } }
    return noErr
}
