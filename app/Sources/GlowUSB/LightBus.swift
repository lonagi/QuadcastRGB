// SPDX-License-Identifier: GPL-2.0-only
import GlowCore

/// One light that is plugged in right now. A replug or a USB reset makes a new one with a new id.
struct LightDevice: Hashable, Sendable {
    /// IORegistry entry id.
    var id: UInt64
    var model: MicModel
}

enum LightBusEvent: Sendable {
    case attached(LightDevice)
    case detached(id: UInt64)
    /// The Mac goes to sleep as soon as the handler returns.
    case willSleep
    case didWake
}

enum LightError: Error, Equatable {
    /// Another program holds the light.
    case busy
    /// The device behind this handle does not exist any more.
    case gone
    /// Anything else, with the IOReturn code. Can be a single lost transfer.
    case transfer(Int32)

    var reason: String {
        switch self {
        case .busy: "Another program is using the light"
        case .gone: "The light was disconnected"
        case .transfer(let code): "The light does not respond (USB error 0x\(String(UInt32(bitPattern: code), radix: 16, uppercase: true)))"
        }
    }
}

/// The small part of USB the engine needs, so that it can be tested without a mic.
/// Everything is called on the driver's queue, and events arrive on it.
protocol LightBus: AnyObject {
    /// Reports the lights that are already there before it returns, then every change.
    func start(_ onEvent: @escaping (LightBusEvent) -> Void)
    func stop()
    func open(_ device: LightDevice) throws(LightError) -> any LightPort
}

/// An open light.
protocol LightPort: AnyObject {
    /// Returns when the packet has arrived, or fails after `USBLightPort.timeout` at the latest.
    func send(_ packet: [UInt8]) throws(LightError)
    func close()
}
