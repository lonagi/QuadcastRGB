// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
import os
import Testing
@testable import GlowUSB

/// The driver with its real queue and real timer, but no USB.
@Suite(.timeLimit(.minutes(1)))
struct USBLightDriverTests {
    private static let model = MicModel(name: "HyperX QuadCast S", vendorID: 0x03F0, productID: 0x048C)

    /// One mic that is always there. Shared between the driver's queue and the test.
    private final class SharedBus: LightBus, Sendable {
        struct State: Sendable {
            var opens = 0
            var openPorts = 0
            var frames: [RGB] = []
            var hangs = false
        }
        let state = OSAllocatedUnfairLock(initialState: State())
        /// Keeps a hanging transfer from returning.
        let gate = DispatchSemaphore(value: 0)
        let isHanging = DispatchSemaphore(value: 0)

        func start(_ onEvent: @escaping (LightBusEvent) -> Void) { onEvent(.attached(LightDevice(id: 1, model: model))) }
        func stop() {}
        func open(_ device: LightDevice) throws(LightError) -> any LightPort {
            state.withLock {
                $0.opens += 1
                $0.openPorts += 1
            }
            return Port(bus: self)
        }

        final class Port: LightPort {
            let bus: SharedBus
            init(bus: SharedBus) { self.bus = bus }

            func send(_ packet: [UInt8]) throws(LightError) {
                if bus.state.withLock({ $0.hangs }) {
                    bus.isHanging.signal()
                    bus.gate.wait()
                }
                if packet[0] == 0x81 { bus.state.withLock { $0.frames.append(RGB(packet[1], packet[2], packet[3])) } }
            }

            func close() { bus.state.withLock { $0.openPorts -= 1 } }
        }
    }

    private let bus = SharedBus()
    private func makeDriver() -> USBLightDriver { USBLightDriver(timing: LightEngine.Timing()) { [bus] _ in bus } }
    private func solid(_ color: RGB) -> LightScene { LightScene(name: "", top: ZoneStyle(effect: .solid, colors: [color])) }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() {
            try #require(ContinuousClock.now < deadline, "took too long")
            try await Task.sleep(for: .milliseconds(2))
        }
    }

    private func waitForLive(_ driver: USBLightDriver) async {
        for await link in driver.links where link == .live(Self.model) { return }
    }

    @Test func everySubscriberGetsTheCurrentStateFirst() async {
        let driver = makeDriver()
        var early = driver.links.makeAsyncIterator()
        #expect(await early.next() == .connecting)
        driver.start()
        #expect(await early.next() == .live(Self.model))

        var late = driver.links.makeAsyncIterator()
        #expect(await late.next() == .live(Self.model))
        driver.stop()
        #expect(await early.next() == .connecting)
        #expect(await late.next() == .connecting)
    }

    @Test func linksEndWithTheDriver() async {
        var driver: USBLightDriver? = makeDriver()
        let links = driver!.links
        driver!.start()
        await waitForLive(driver!)
        driver = nil
        var last: LightLink?
        for await link in links { last = link }
        #expect(last == .connecting)
        #expect(bus.state.withLock { $0.openPorts } == 0, "a forgotten driver lets go of the mic")
    }

    @Test func framesKeepComing() async throws {
        let driver = makeDriver()
        driver.show(solid(RGB(1, 2, 3)))
        // Measured, not assumed: a busy machine wakes the test late, and the frames go on meanwhile.
        let before = ContinuousClock.now
        driver.start()
        await waitForLive(driver)
        try await Task.sleep(for: .milliseconds(600))
        driver.stop()
        let seconds = (ContinuousClock.now - before) / .seconds(1)
        let frames = bus.state.withLock { $0.frames }
        #expect(frames.count >= 6 && Double(frames.count) <= seconds / 0.055 + 3, "\(seconds) s at 55 ms each, got \(frames.count)")
        #expect(frames.allSatisfy { $0 == RGB(1, 2, 3) })

        try await Task.sleep(for: .milliseconds(120))
        #expect(bus.state.withLock { $0.frames.count } == frames.count, "nothing after stop")
        #expect(bus.state.withLock { $0.openPorts } == 0)
    }

    @Test func stopReturnsFastWhileATransferHangs() async throws {
        let driver = makeDriver()
        driver.start()
        await waitForLive(driver)
        bus.state.withLock { $0.hangs = true }
        try await waitUntil { bus.isHanging.wait(timeout: .now()) == .success }

        let before = ContinuousClock.now
        driver.stop()
        #expect(ContinuousClock.now - before < .milliseconds(700))

        // As soon as the transfer returns, the light is let go.
        bus.state.withLock { $0.hangs = false }
        bus.gate.signal()
        try await waitUntil { bus.state.withLock { $0.openPorts } == 0 }
    }

    @Test func stopIsInstantOtherwise() async {
        let driver = makeDriver()
        driver.start()
        await waitForLive(driver)
        let before = ContinuousClock.now
        driver.stop()
        driver.stop()
        #expect(ContinuousClock.now - before < .milliseconds(200))
        #expect(bus.state.withLock { $0.openPorts } == 0)
    }

    @Test func startsAgainAfterStop() async {
        let driver = makeDriver()
        driver.start()
        await waitForLive(driver)
        driver.stop()
        driver.start()
        await waitForLive(driver)
        #expect(bus.state.withLock { $0.opens } == 2)
        driver.stop()
    }

    @Test func rapidShowCallsFromManyThreads() async throws {
        let driver = makeDriver()
        driver.start()
        await waitForLive(driver)
        let before = ContinuousClock.now
        let framesBefore = bus.state.withLock { $0.frames.count }
        await withTaskGroup(of: Void.self) { group in
            for thread in 0..<8 {
                group.addTask {
                    for step in 0..<2000 { driver.show(solid(RGB(UInt8(thread), UInt8(step % 256), 0))) }
                }
            }
        }
        driver.show(solid(RGB(9, 9, 9)))
        try await waitUntil { bus.state.withLock { $0.frames.last } == RGB(9, 9, 9) }
        let seconds = (ContinuousClock.now - before) / .seconds(1)
        let frames = bus.state.withLock { $0.frames.count } - framesBefore
        #expect(Double(frames) <= seconds * 60 + 2)
        driver.stop()
    }

    @Test func voiceLevelComesFromTheGivenSource() async throws {
        let driver = makeDriver()
        driver.setVoiceLevelSource { 1 }
        driver.show(LightScene(name: "", top: ZoneStyle(effect: .voice, colors: [.black, RGB(7, 8, 9)])))
        driver.start()
        try await waitUntil { bus.state.withLock { $0.frames.last } == RGB(7, 8, 9) }
        driver.stop()
    }
}

/// The real clock and the read-only half of the real bus.
struct SystemTests {
    @Test func clockUsesTheTimeOfThePreview() async {
        let queue = DispatchQueue(label: "test.clock")
        let late: TimeInterval = await withCheckedContinuation { done in
            queue.async {
                let clock = DispatchClock(queue: queue)
                let goal = LightClock.now + 0.03
                clock.setAlarm(at: goal - 0.02, isFrame: false) { Issue.record("replaced alarms must not fire") }
                clock.setAlarm(at: goal, isFrame: true) {
                    done.resume(returning: clock.now - goal)
                    clock.cancelAlarm()
                }
            }
        }
        #expect(late >= -0.001 && late < 0.2)
    }

    /// Looks at the lights that are plugged in, if any. Does not open them.
    @Test func busReportsOnlySupportedLights() {
        let queue = DispatchQueue(label: "test.bus")
        queue.sync {
            let bus = IOKitLightBus(queue: queue)
            var devices: [LightDevice] = []
            bus.start { if case .attached(let device) = $0 { devices.append(device) } }
            bus.stop()
            #expect(Set(devices.map(\.id)).count == devices.count)
            #expect(devices.allSatisfy { device in SupportedLight.all.contains { $0.model == device.model } })
            #expect(throws: LightError.gone) { _ = try bus.open(LightDevice(id: 0, model: SupportedLight.all[0].model)) }
        }
    }

    @Test func supportedLights() {
        let ids = SupportedLight.all.map { "\(String($0.model.vendorID, radix: 16)):\(String($0.model.productID, radix: 16))" }
        #expect(ids == ["3f0:48c", "951:171f", "3f0:f8b", "3f0:28c", "3f0:68c", "3f0:98c"])
        #expect(SupportedLight.all.filter(\.isTested).map(\.model.productID) == [0x048C])
    }

    @Test func matchesOnlyTheLightInterface() {
        let matching = IOKitLightBus.matching(SupportedLight.all[0]) as NSDictionary
        #expect(matching["IOProviderClass"] as? String == "IOUSBHostInterface")
        #expect(matching["idVendor"] as? Int == 0x03F0)
        #expect(matching["idProduct"] as? Int == 0x048C)
        #expect(matching["bInterfaceNumber"] as? Int == 0)
        #expect(matching["bConfigurationValue"] as? Int == 1)
    }

    @Test(arguments: [
        (kIOReturnExclusiveAccess, LightError.busy), (kIOReturnNoDevice, .gone), (kIOReturnNotAttached, .gone),
        (kIOReturnNotOpen, .gone), (kIOReturnOffline, .gone), (kIOReturnTimeout, .transfer(kIOReturnTimeout)),
    ])
    func errorCodes(code: IOReturn, expected: LightError) {
        #expect(LightError(NSError(domain: "IOUSBHostErrorDomain", code: Int(code))) == expected)
        #expect(LightError(NSError(domain: "IOUSBHostErrorDomain", code: Int(UInt32(bitPattern: code)))) == expected)
    }
}
