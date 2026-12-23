// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
import IOKit
import IOKit.pwr_mgt
import IOKit.usb

/// Hears from the system when a light is plugged in or pulled out and when the Mac sleeps. No polling.
final class IOKitLightBus: LightBus {
    private let queue: DispatchQueue
    private var onEvent: ((LightBusEvent) -> Void)?

    private var plugPort: IONotificationPortRef?
    private var watches: [Watch] = []
    private var services: [UInt64: io_service_t] = [:]

    private var powerPort: IONotificationPortRef?
    private var powerNotifier: io_object_t = 0
    private var powerRoot: io_connect_t = 0

    /// Events arrive on `queue`, and all calls have to come from there too.
    init(queue: DispatchQueue) { self.queue = queue }

    // The system holds unretained pointers to this object and its watches until `stop`.
    deinit { stop() }

    func start(_ onEvent: @escaping (LightBusEvent) -> Void) {
        stop()
        self.onEvent = onEvent
        watchPower()
        watchPlugs()
    }

    func stop() {
        onEvent = nil
        if let plugPort { IONotificationPortDestroy(plugPort) }
        plugPort = nil
        for watch in watches where watch.iterator != 0 { IOObjectRelease(watch.iterator) }
        watches = []
        for service in services.values { IOObjectRelease(service) }
        services = [:]

        if powerNotifier != 0 { IODeregisterForSystemPower(&powerNotifier) }
        powerNotifier = 0
        if powerRoot != 0 { IOServiceClose(powerRoot) }
        powerRoot = 0
        if let powerPort { IONotificationPortDestroy(powerPort) }
        powerPort = nil
    }

    func open(_ device: LightDevice) throws(LightError) -> any LightPort {
        guard let service = services[device.id] else { throw .gone }
        return try USBLightPort(service: service)
    }

    // MARK: - Plugging in and out

    /// One kind of light and one kind of news about it.
    private final class Watch {
        unowned let bus: IOKitLightBus
        let light: SupportedLight
        let isArrival: Bool
        var iterator: io_iterator_t = 0

        init(bus: IOKitLightBus, light: SupportedLight, isArrival: Bool) {
            self.bus = bus
            self.light = light
            self.isArrival = isArrival
        }

        /// Going through all entries is also what arms the notification again.
        func drain() {
            while case let service = IOIteratorNext(iterator), service != 0 {
                var id: UInt64 = 0
                if IORegistryEntryGetRegistryEntryID(service, &id) != KERN_SUCCESS {
                    IOObjectRelease(service)
                } else if isArrival {
                    bus.arrived(service, id: id, model: light.model)
                } else {
                    IOObjectRelease(service)
                    bus.left(id: id)
                }
            }
        }
    }

    private func watchPlugs() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        IONotificationPortSetDispatchQueue(port, queue)
        plugPort = port
        for light in SupportedLight.all {
            for isArrival in [true, false] {
                let watch = Watch(bus: self, light: light, isArrival: isArrival)
                let result = IOServiceAddMatchingNotification(
                    port, isArrival ? kIOFirstMatchNotification : kIOTerminatedNotification, Self.matching(light),
                    { context, _ in
                        guard let context else { return }
                        Unmanaged<Watch>.fromOpaque(context).takeUnretainedValue().drain()
                    },
                    Unmanaged.passUnretained(watch).toOpaque(), &watch.iterator
                )
                guard result == KERN_SUCCESS else { continue }
                watches.append(watch)
                watch.drain()
            }
        }
    }

    static func matching(_ light: SupportedLight) -> CFDictionary {
        let matching = IOServiceMatching("IOUSBHostInterface") as NSMutableDictionary
        matching[kUSBHostMatchingPropertyVendorID] = light.model.vendorID
        matching[kUSBHostMatchingPropertyProductID] = light.model.productID
        matching[kUSBHostMatchingPropertyInterfaceNumber] = SupportedLight.interfaceNumber
        matching[kUSBHostMatchingPropertyConfigurationValue] = SupportedLight.configurationValue
        return matching
    }

    /// Takes over the reference to `service`.
    private func arrived(_ service: io_service_t, id: UInt64, model: MicModel) {
        if let known = services.updateValue(service, forKey: id) { IOObjectRelease(known) }
        onEvent?(.attached(LightDevice(id: id, model: model)))
    }

    private func left(id: UInt64) {
        guard let service = services.removeValue(forKey: id) else { return }
        IOObjectRelease(service)
        onEvent?(.detached(id: id))
    }

    // MARK: - Sleep and wake

    /// From IOMessage.h. Swift does not import these macros.
    private enum PowerMessage {
        static let canSleep: UInt32 = 0xE000_0270
        static let willSleep: UInt32 = 0xE000_0280
        static let willNotSleep: UInt32 = 0xE000_0290
        static let hasPoweredOn: UInt32 = 0xE000_0300
    }

    private func watchPower() {
        powerRoot = IORegisterForSystemPower(
            Unmanaged.passUnretained(self).toOpaque(), &powerPort,
            { context, _, message, argument in
                guard let context else { return }
                Unmanaged<IOKitLightBus>.fromOpaque(context).takeUnretainedValue().powerChanged(message, argument)
            },
            &powerNotifier
        )
        if let powerPort { IONotificationPortSetDispatchQueue(powerPort, queue) }
    }

    private func powerChanged(_ message: UInt32, _ argument: UnsafeMutableRawPointer?) {
        switch message {
        case PowerMessage.canSleep, PowerMessage.willSleep:
            if message == PowerMessage.willSleep { onEvent?(.willSleep) }
            // Without this answer the Mac waits 30 seconds before it sleeps.
            IOAllowPowerChange(powerRoot, Int(bitPattern: argument))
        case PowerMessage.hasPoweredOn, PowerMessage.willNotSleep:
            onEvent?(.didWake)
        default:
            break
        }
    }
}
