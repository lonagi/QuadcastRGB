// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
import Testing
@testable import GlowUSB

/// The whole life of a light in made-up time: nothing here waits.
final class LightEngineTests {
    private let clock = ManualClock()
    private let bus: FakeBus
    private let engine: LightEngine
    private let log = Log()

    private final class Log {
        var links: [LightLink] = []
        var voiceLevel = 0.0
        var isStopping = false
    }

    private static let model = MicModel(name: "HyperX QuadCast S", vendorID: 0x03F0, productID: 0x048C)
    private static let duo = MicModel(name: "HyperX DuoCast", vendorID: 0x03F0, productID: 0x098C)
    private let mic = LightDevice(id: 1, model: model)
    private let red = LightScene(name: "", top: ZoneStyle(effect: .solid, colors: [RGB(255, 0, 0)]))
    private let blue = LightScene(name: "", top: ZoneStyle(effect: .solid, colors: [RGB(0, 0, 255)]))
    private let moving = LightScene(name: "", top: ZoneStyle(effect: .cycle, colors: [RGB(255, 0, 0), RGB(0, 0, 255)]))

    init() {
        bus = FakeBus(clock: clock)
        engine = LightEngine(
            bus: bus, clock: clock, timing: LightEngine.Timing(),
            hooks: LightEngine.Hooks(
                voiceLevel: { [log] in log.voiceLevel },
                isStopping: { [log] in log.isStopping },
                linkChanged: { [log] in log.links.append($0) }
            )
        )
    }

    private func startWithMic(showing scene: LightScene?) {
        bus.pluggedInAtStart = [mic]
        engine.show(scene)
        engine.start()
    }

    private var frameGaps: [TimeInterval] { zip(bus.frames.dropFirst(), bus.frames).map { $0.time - $1.time } }

    // MARK: Frames

    @Test func aStillSceneIsRepeatedEvery55Milliseconds() {
        startWithMic(showing: red)
        clock.advance(by: 5.5)
        #expect((99...102).contains(bus.frames.count))
        #expect(frameGaps.allSatisfy { abs($0 - 0.055) < 0.0001 })
        #expect(bus.frames.allSatisfy { $0.frame.top == RGB(255, 0, 0) })
        #expect(clock.alarm?.isFrame == true)
    }

    @Test func anAnimatedSceneRunsAt30FramesASecond() {
        startWithMic(showing: moving)
        clock.advance(by: 10)
        #expect((298...302).contains(bus.frames.count))
        #expect(Set(bus.frames.map(\.frame)).count > 100)
    }

    @Test func everyFrameIsAHeaderAndThenTheColors() {
        startWithMic(showing: red)
        clock.advance(by: 0.5)
        #expect(bus.packets.count.isMultiple(of: 2))
        for index in stride(from: 0, to: bus.packets.count, by: 2) {
            #expect(bus.packets[index].bytes == LightPackets.header)
            #expect(bus.packets[index + 1].bytes == LightPackets.data(for: LightFrame(top: RGB(255, 0, 0), bottom: RGB(255, 0, 0))))
        }
    }

    @Test func framesShowTheMomentTheyAreSent() {
        startWithMic(showing: moving)
        clock.advance(by: 2)
        for frame in bus.frames {
            // The frame is worked out just before its two transfers of 1 ms.
            #expect(frame.frame == EffectRenderer.frame(for: moving, at: frame.time - 0.002))
        }
    }

    @Test func lightOffMeansDarkFramesNotSilence() {
        startWithMic(showing: red)
        clock.advance(by: 0.2)
        engine.show(nil)
        bus.forgetPackets()
        clock.advance(by: 1)
        #expect(bus.frames.count >= 17)
        #expect(bus.frames.allSatisfy { $0.frame == .off })
        #expect(log.links.last == .live(Self.model))
    }

    @Test func aNewSceneAppearsAtOnce() {
        startWithMic(showing: red)
        clock.advance(by: 1.02)
        bus.forgetPackets()
        engine.show(blue)
        clock.advance(by: 0.018)
        #expect(bus.frames.first?.frame.top == RGB(0, 0, 255))
    }

    @Test func manySceneChangesDoNotMakeMoreThan60Frames() {
        bus.transferTime = 0
        startWithMic(showing: red)
        for step in 0..<2000 {
            engine.show(LightScene(name: "", top: ZoneStyle(effect: .solid, colors: [RGB(UInt8(step % 256), 0, 0)])))
            clock.advance(by: 0.0005)
        }
        #expect((50...62).contains(bus.frames.count))
        #expect(bus.frames.last!.frame.top.red > UInt8(1999 % 256) - 40, "keeps up with the newest scene")
    }

    @Test func slowTransfersDoNotPileUp() {
        startWithMic(showing: moving)
        bus.transferTime = 0.08
        clock.advance(by: 4)
        bus.forgetPackets()
        clock.advance(by: 4)
        #expect((20...26).contains(bus.frames.count), "one after the other, each with a short pause")
        #expect(frameGaps.allSatisfy { $0 >= 0.16 + 1.0 / 30 / 4 - 0.0001 })

        bus.transferTime = 0.001
        clock.advance(by: 0.3)
        bus.forgetPackets()
        clock.advance(by: 1)
        #expect((29...31).contains(bus.frames.count), "back to the normal rate, without catching up")
    }

    @Test func voiceLevelReachesTheLightOnlyWhenNeeded() {
        let voice = LightScene(name: "", top: ZoneStyle(effect: .voice, colors: [RGB(0, 0, 0), RGB(255, 255, 255)]))
        startWithMic(showing: voice)
        clock.advance(by: 0.1)
        #expect(bus.frames.last?.frame == .off)
        log.voiceLevel = 1
        clock.advance(by: 0.1)
        #expect(bus.frames.last?.frame.top == RGB(255, 255, 255))
    }

    // MARK: Plugging in and out

    @Test func waitsForAMicWithoutAnyTimer() {
        engine.show(red)
        engine.start()
        #expect(log.links == [.noMic])
        #expect(clock.alarm == nil)

        bus.post(.attached(mic))
        #expect(log.links == [.noMic, .connecting, .live(Self.model)])
        #expect(bus.frames.count == 1)
    }

    @Test func unplugAndReplug() {
        startWithMic(showing: red)
        clock.advance(by: 1)
        bus.transferErrors = [.gone]
        bus.openError[1] = .gone
        clock.advance(by: 0.06)
        #expect(bus.openPorts.isEmpty)
        bus.post(.detached(id: 1))
        #expect(log.links == [.live(Self.model), .connecting, .noMic])
        #expect(clock.alarm == nil)

        clock.advance(by: 60)
        bus.forgetPackets()
        bus.post(.attached(LightDevice(id: 2, model: Self.model)))
        #expect(log.links.last == .live(Self.model))
        clock.advance(by: 1)
        #expect(bus.frames.count > 15)
        #expect(bus.openPorts.map(\.id) == [2])
    }

    @Test func unplugIsNoticedFromTheNotificationAlone() {
        startWithMic(showing: red)
        bus.post(.detached(id: 1))
        #expect(bus.openPorts.isEmpty)
        #expect(log.links.last == .noMic)
    }

    /// The new device can be announced before the old one is taken back.
    @Test func usbResetWithTheNewDeviceFirst() {
        startWithMic(showing: red)
        clock.advance(by: 1)
        bus.openError[1] = .gone
        bus.transferErrors = [.gone]
        clock.advance(by: 0.06)
        let reset = clock.now
        bus.post(.attached(LightDevice(id: 2, model: Self.model)))
        bus.post(.detached(id: 1))
        #expect(log.links.last == .live(Self.model))
        #expect(bus.openPorts.map(\.id) == [2])
        #expect(clock.now - reset < 0.1)
    }

    @Test func twoLightsTheFirstOneIsDrivenAndTheSecondTakesOver() {
        bus.pluggedInAtStart = [mic, LightDevice(id: 2, model: Self.duo)]
        engine.show(red)
        engine.start()
        clock.advance(by: 1)
        #expect(bus.openPorts.map(\.id) == [1])
        #expect(log.links.last == .live(Self.model))
        bus.post(.detached(id: 1))
        #expect(bus.openPorts.map(\.id) == [2])
        #expect(log.links.last == .live(Self.duo))
        bus.post(.attached(LightDevice(id: 3, model: Self.model)))
        #expect(bus.openPorts.map(\.id) == [2], "stays with the one it has")
    }

    // MARK: Trouble

    @Test func oneLostTransferIsForgiven() {
        startWithMic(showing: red)
        bus.transferErrors = [.transfer(-1), nil, .transfer(-1)]
        clock.advance(by: 1)
        #expect(bus.opens.count == 1)
        #expect(log.links.last == .live(Self.model))
        #expect(bus.frames.count > 14)
    }

    @Test func severalLostFramesInARowReopenTheLight() {
        startWithMic(showing: red)
        bus.transferErrors = Array(repeating: .transfer(-1), count: 3)
        clock.advance(by: 0.6)
        #expect(bus.opens.count == 2)
        #expect(bus.openPorts.count == 1)
        #expect(log.links == [.live(Self.model), .connecting, .live(Self.model)])
    }

    @Test func aDeadHandleIsReplacedAtOnce() {
        startWithMic(showing: red)
        clock.advance(by: 1)
        bus.transferErrors = [.gone]
        clock.advance(by: 0.4)
        #expect(bus.opens.count == 2)
        #expect(log.links.last == .live(Self.model))
    }

    @Test func reopensMoreAndMoreRarelyAndThenSaysWhy() {
        bus.openError[1] = .transfer(kIOReturnTimeout)
        startWithMic(showing: red)
        clock.advance(by: 60)
        let gaps = zip(bus.opens.dropFirst(), bus.opens).map { $0.time - $1.time }
        #expect(gaps.prefix(5).elementsEqual([0.25, 0.5, 1, 2, 5]) { abs($0 - $1) < 0.001 })
        #expect(gaps.dropFirst(5).allSatisfy { abs($0 - 5) < 0.001 })
        #expect(log.links == [.failed(Self.model, reason: "The light does not respond (USB error 0xE00002D6)")], "one message, no flicker")

        bus.openError = [:]
        clock.advance(by: 5)
        #expect(log.links.last == .live(Self.model))
    }

    @Test func opensFineButNeverTakesAFrame() {
        startWithMic(showing: red)
        bus.transferErrors = Array(repeating: .transfer(-1), count: 1000)
        clock.advance(by: 10)
        guard case .failed(Self.model, _) = log.links.last else {
            Issue.record("expected a failure, got \(String(describing: log.links.last))")
            return
        }
        #expect(bus.opens.count < 10)
        #expect(bus.openPorts.count <= 1)
    }

    // MARK: Busy

    @Test func busyThenFree() {
        bus.openError[1] = .busy
        startWithMic(showing: red)
        clock.advance(by: 30)
        #expect(log.links == [.busy(Self.model)], "said once")
        #expect((10...20).contains(bus.opens.count), "asks again, but not often")
        #expect(clock.alarm?.isFrame == false)
        bus.openError = [:]
        clock.advance(by: 2)
        #expect(log.links == [.busy(Self.model), .live(Self.model)])
    }

    @Test func retryDoesNotWait() {
        bus.openError[1] = .busy
        startWithMic(showing: red)
        clock.advance(by: 0.1)
        engine.retry()
        #expect(log.links == [.busy(Self.model), .connecting, .busy(Self.model)], "an answer even if nothing changed")
        bus.openError = [:]
        engine.retry()
        #expect(log.links.last == .live(Self.model))
        #expect(bus.opens.count == 3)
        engine.retry()
        #expect(bus.opens.count == 3, "nothing to retry while it works")
    }

    // MARK: Sleep

    @Test func letsGoBeforeSleepAndComesBackAfterWake() {
        startWithMic(showing: red)
        clock.advance(by: 1)
        bus.post(.willSleep)
        #expect(bus.openPorts.isEmpty, "closed before the Mac is told that it may sleep")
        #expect(clock.alarm == nil)
        bus.forgetPackets()

        // The hub is reset on the way: the old device goes, a new one comes a moment after wake.
        clock.advance(by: 30)
        bus.post(.detached(id: 1))
        #expect(bus.packets.isEmpty)
        bus.post(.didWake)
        let wake = clock.now
        clock.advance(by: 0.8)
        #expect(log.links.last == .connecting, "not reported as unplugged")
        bus.post(.attached(LightDevice(id: 2, model: Self.model)))
        #expect(log.links.last == .live(Self.model))
        #expect(clock.now - wake < 2)
    }

    @Test func wakesWithTheSameDevice() {
        startWithMic(showing: red)
        bus.post(.willSleep)
        bus.post(.didWake)
        #expect(log.links.last == .live(Self.model))
        #expect(bus.opens.count == 2)
    }

    @Test func wakesWithADeviceThatNeedsAMoment() {
        startWithMic(showing: red)
        bus.post(.willSleep)
        bus.openError[1] = .transfer(-1)
        bus.post(.didWake)
        clock.advance(by: 0.7)
        bus.openError = [:]
        clock.advance(by: 1.1)
        #expect(log.links.last == .live(Self.model))
        #expect(!log.links.contains { if case .failed = $0 { true } else { false } })
    }

    @Test func aDeviceThatAppearsDuringSleepWaitsForWake() {
        startWithMic(showing: red)
        bus.post(.willSleep)
        bus.post(.detached(id: 1))
        bus.post(.attached(LightDevice(id: 2, model: Self.model)))
        clock.advance(by: 10)
        #expect(bus.opens.count == 1)
        bus.post(.didWake)
        #expect(bus.openPorts.map(\.id) == [2])
    }

    @Test func wakesWithoutAMic() {
        startWithMic(showing: red)
        bus.post(.willSleep)
        bus.post(.detached(id: 1))
        bus.post(.didWake)
        clock.advance(by: 4)
        #expect(log.links.last == .noMic)
        #expect(clock.alarm == nil)
    }

    // MARK: Stop

    @Test func stopLetsGoOfEverything() {
        startWithMic(showing: red)
        clock.advance(by: 1)
        engine.stop()
        #expect(bus.openPorts.isEmpty)
        #expect(!bus.isRunning)
        #expect(clock.alarm == nil)
        #expect(log.links.last == .connecting)

        engine.stop()
        engine.start()
        #expect(log.links.last == .live(Self.model))
        #expect(bus.frames.last?.frame.top == RGB(255, 0, 0), "still knows its scene")
    }

    @Test func aFrameIsCutShortWhenSomebodyWaitsForStop() {
        startWithMic(showing: red)
        bus.forgetPackets()
        bus.onTransfer = { [log] in log.isStopping = true }
        clock.advance(by: 1)
        #expect(bus.packets.map(\.bytes) == [LightPackets.header])
        #expect(clock.alarm == nil)
    }
}
