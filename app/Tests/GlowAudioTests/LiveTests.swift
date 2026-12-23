// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import Foundation
import GlowCore
import Testing
@testable import GlowAudio

/// Looks at the real mic: QUADCAST_LIVE=1 swift test --filter LiveTests
/// Only reads. It never changes a setting and never listens to the mic, so it is safe on a Mac in use.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["QUADCAST_LIVE"] != nil), .serialized)
struct LiveTests {
    @Test func readsTheConnectedMic() async throws {
        let service = CoreAudioMicService()
        let clock = ContinuousClock()
        let startup = clock.measure { service.start() }
        defer { service.stop() }
        try await Task.sleep(for: .seconds(1.5))
        print("start took \(startup)")
        print(service.state)
        #expect(service.state.isPresent)
        #expect(service.state.gain != nil)
        #expect(service.state.isMuted != nil)
        #expect(service.level() == 0)
    }

    /// Connecting to CoreAudio from another process is the one harmless event a test can cause.
    @Test func hearsAboutNewProcesses() async throws {
        let hal = SystemAudioHAL()
        var calls = 0
        let listener = hal.listen(to: .processes, of: .system) { calls += 1 }
        let other = Process()
        other.executableURL = URL(filePath: "/usr/sbin/system_profiler")
        other.arguments = ["SPAudioDataType"]
        other.standardOutput = FileHandle.nullDevice
        try other.run()
        for _ in 0..<50 where calls == 0 { try await Task.sleep(for: .milliseconds(100)) }
        #expect(calls > 0)
        listener.cancel()
    }

    @Test func namesEveryProcess() {
        let hal = SystemAudioHAL()
        let directory = SystemAppDirectory()
        for id in hal.ids(.processes, of: .system) {
            guard let pid = hal.number(.processPID, of: id).map(pid_t.init(bitPattern:)) else { continue }
            let app = directory.app(pid: pid, bundleID: hal.text(.processBundleID, of: id))
            print(pid, app.name, app.bundleID ?? "-")
            #expect(!app.name.isEmpty)
        }
    }
}
