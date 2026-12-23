// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
@testable import GlowUSB

/// Time that moves only when the test says so.
final class ManualClock: EngineClock {
    private(set) var now: TimeInterval = 1000
    private(set) var alarm: (time: TimeInterval, isFrame: Bool, action: () -> Void)?

    func setAlarm(at time: TimeInterval, isFrame: Bool, _ action: @escaping () -> Void) { alarm = (time, isFrame, action) }
    func cancelAlarm() { alarm = nil }

    /// Goes through every alarm on the way.
    func advance(by seconds: TimeInterval) {
        let end = now + seconds
        while let next = alarm, next.time <= end {
            alarm = nil
            now = max(now, next.time)
            next.action()
        }
        now = max(now, end)
    }

    /// Time that passes while the engine is busy with something.
    func spend(_ seconds: TimeInterval) { now += seconds }
}

/// USB without USB.
final class FakeBus: LightBus {
    struct Packet {
        var time: TimeInterval
        var bytes: [UInt8]
    }

    let clock: ManualClock
    var pluggedInAtStart: [LightDevice] = []
    /// What `open` answers; nil opens the light.
    var openError: [UInt64: LightError] = [:]
    /// Answers for the next transfers, first one first. nil and an empty list mean success.
    var transferErrors: [LightError?] = []
    var transferTime: TimeInterval = 0.001
    var onTransfer: (() -> Void)?

    private(set) var isRunning = false
    private(set) var opens: [(id: UInt64, time: TimeInterval)] = []
    private(set) var openPorts: [FakePort] = []
    private(set) var packets: [Packet] = []
    private var onEvent: ((LightBusEvent) -> Void)?

    init(clock: ManualClock) { self.clock = clock }

    func start(_ onEvent: @escaping (LightBusEvent) -> Void) {
        isRunning = true
        self.onEvent = onEvent
        for device in pluggedInAtStart { onEvent(.attached(device)) }
    }

    func stop() {
        isRunning = false
        onEvent = nil
    }

    func open(_ device: LightDevice) throws(LightError) -> any LightPort {
        opens.append((device.id, clock.now))
        if let error = openError[device.id] { throw error }
        let port = FakePort(bus: self, id: device.id)
        openPorts.append(port)
        return port
    }

    func post(_ event: LightBusEvent) { onEvent?(event) }

    /// The colours that reached the mic, with the time of each frame.
    var frames: [(time: TimeInterval, frame: LightFrame)] {
        packets.filter { $0.bytes[0] == 0x81 }.map { packet in
            let bytes = packet.bytes
            return (packet.time, LightFrame(top: RGB(bytes[1], bytes[2], bytes[3]), bottom: RGB(bytes[5], bytes[6], bytes[7])))
        }
    }

    func forgetPackets() { packets = [] }

    final class FakePort: LightPort {
        private unowned let bus: FakeBus
        let id: UInt64

        init(bus: FakeBus, id: UInt64) {
            self.bus = bus
            self.id = id
        }

        func send(_ packet: [UInt8]) throws(LightError) {
            precondition(bus.openPorts.contains { $0 === self }, "sent to a closed light")
            bus.clock.spend(bus.transferTime)
            bus.onTransfer?()
            if !bus.transferErrors.isEmpty, let error = bus.transferErrors.removeFirst() { throw error }
            bus.packets.append(Packet(time: bus.clock.now, bytes: packet))
        }

        func close() { bus.openPorts.removeAll { $0 === self } }
    }
}
