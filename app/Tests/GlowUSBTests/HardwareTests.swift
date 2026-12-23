// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
import Testing
@testable import GlowUSB

/// Runs on a real mic, only when asked: QUADCAST_HARDWARE=1 swift test --filter HardwareTests
/// Quit QuadCast Light and quadcastrgb first. The mic shows a few colours for some seconds.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["QUADCAST_HARDWARE"] == "1"))
struct HardwareTests {
    @Test(.timeLimit(.minutes(1))) func theLightGoesLiveAndStaysLive() async throws {
        let driver = USBLightDriver()
        driver.show(LightScene.builtIn[0])
        let started = ContinuousClock.now
        driver.start()
        for await link in driver.links {
            print("link:", link, "after", ContinuousClock.now - started)
            if case .live = link { break }
        }
        let trouble = Task {
            for await link in driver.links {
                if case .live = link { continue }
                return link as LightLink?
            }
            return nil
        }
        for scene in LightScene.builtIn {
            print("scene:", scene.name)
            driver.show(scene)
            try await Task.sleep(for: .seconds(2))
        }
        trouble.cancel()
        #expect(await trouble.value == nil, "The light dropped out")

        let stopping = ContinuousClock.now
        driver.stop()
        let pause = ContinuousClock.now - stopping
        print("stopped in", pause)
        #expect(pause < .milliseconds(400))
    }

    /// Start another program that holds the light, then this test, then quit that program within 40 seconds.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["QUADCAST_BUSY"] == "1"), .timeLimit(.minutes(1)))
    func aBusyLightIsReportedAndTakenOverOnceFree() async {
        let driver = USBLightDriver()
        driver.show(LightScene.builtIn[1])
        driver.start()
        var wasBusy = false
        for await link in driver.links {
            print("link:", link, Date.now.formatted(date: .omitted, time: .standard))
            if case .busy = link { wasBusy = true }
            if case .live = link { break }
        }
        #expect(wasBusy)
        driver.stop()
    }
}
