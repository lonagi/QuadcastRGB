// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
import IOKit
import IOUSBHost

/// The light's USB interface, opened for this app alone.
final class USBLightPort: LightPort {
    /// A packet normally takes 1 ms and 5 ms at worst. Short enough for the app to quit at once even if the mic hangs.
    static let timeout: TimeInterval = 0.25

    private let interface: IOUSBHostInterface

    init(service: io_service_t) throws(LightError) {
        do {
            interface = try IOUSBHostInterface(__ioService: service, options: [], queue: nil, interestHandler: nil)
        } catch {
            let error = LightError(error)
            throw error != .gone && Self.isTaken(service) ? .busy : error
        }
    }

    deinit { close() }

    func send(_ packet: [UInt8]) throws(LightError) {
        let request = IOUSBDeviceRequest(
            bmRequestType: LightPackets.requestType, bRequest: LightPackets.request,
            wValue: LightPackets.value, wIndex: LightPackets.index, wLength: UInt16(packet.count)
        )
        var sent = 0
        do {
            try interface.__send(
                request, data: NSMutableData(bytes: packet, length: packet.count),
                bytesTransferred: &sent, completionTimeout: Self.timeout
            )
        } catch {
            throw LightError(error)
        }
        if sent != packet.count { throw .transfer(kIOReturnUnderrun) }
    }

    /// Calling it again does nothing.
    func close() { interface.destroy() }

    /// The system notes the owner of an open interface in the registry. That says more than the error code,
    /// which is not documented for this case.
    private static func isTaken(_ service: io_service_t) -> Bool {
        IORegistryEntryCreateCFProperty(service, kUSBHostPropertyExclusiveOwner as CFString, kCFAllocatorDefault, 0) != nil
    }
}

extension LightError {
    /// From an error of the IOUSBHost framework, whose codes are IOReturn values.
    init(_ error: any Error) {
        self.init(code: IOReturn(truncatingIfNeeded: (error as NSError).code))
    }

    init(code: IOReturn) {
        self = switch code {
        case kIOReturnExclusiveAccess: .busy
        case kIOReturnNoDevice, kIOReturnNotAttached, kIOReturnNotOpen, kIOReturnOffline: .gone
        default: .transfer(code)
        }
    }
}
