// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore
import Testing
@testable import GlowAudio

/// Runs on a real mic, only when asked: QUADCAST_HARDWARE=1 swift test --filter SoundHardwareTests
/// Every setting is put back. Nothing is recorded. Do not run it during a call: it mutes the mic for a moment.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["QUADCAST_HARDWARE"] == "1"))
struct SoundHardwareTests {
    @Test(.timeLimit(.minutes(1))) func settingsReachTheMicAndComeBack() async throws {
        let service = CoreAudioMicService()
        service.start()
        defer { service.stop() }
        let before = service.state
        print("state:", before)
        try #require(before.isPresent, "Plug in the mic")
        try #require(before.listeners.isEmpty, "Another app is recording: \(before.listeners.map(\.name))")

        if let muted = before.isMuted {
            service.setMuted(!muted)
            try await settle()
            #expect(actual().isMuted == !muted)
            service.setMuted(muted)
            try await settle()
            #expect(actual().isMuted == muted)
        }
        if let isOn = before.monitorIsOn {
            service.setMonitor(on: !isOn)
            try await settle()
            #expect(actual().monitorIsOn == !isOn)
            service.setMonitor(on: isOn)
            try await settle()
            #expect(actual().monitorIsOn == isOn)
        }
        try await check(before.gain, "gain", { service.setGain($0) }, { $0.gain })
        try await check(before.monitorLevel, "monitor", { service.setMonitorLevel($0) }, { $0.monitorLevel })
        try await check(before.headphones, "headphones", { service.setHeadphones($0) }, { $0.headphones })
        let after = actual()
        print("after:", after)
    }

    private func check(
        _ control: LevelControl?, _ name: String, _ set: (Double) -> Void, _ read: (MicAudioState) -> LevelControl?
    ) async throws {
        guard let control else { return print(name, "is not on this mic") }
        for target in [0.5, 0.72, 0.9] {
            set(target)
            try await Task.sleep(for: .milliseconds(60))
            print(name, "asked", target, "got", read(actual())?.value ?? -1)
        }
        set(control.value)
        try await settle()
        let restored = try #require(read(actual()))
        #expect(abs(restored.value - control.value) < 0.02, "\(name) was \(control.value), is \(restored.value)")
    }

    /// What a fresh look at the system says, independent of the service under test.
    private func actual() -> MicAudioState {
        let fresh = CoreAudioMicService()
        fresh.start()
        defer { fresh.stop() }
        return fresh.state
    }

    private func settle() async throws { try await Task.sleep(for: .milliseconds(400)) }
}
