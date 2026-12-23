// SPDX-License-Identifier: GPL-2.0-only
import Foundation
import GlowCore

/// Behaves like a real mic with somebody talking into it, without touching any audio device.
@MainActor
final class DemoMicAudioService: MicAudioService {
    private(set) var state: MicAudioState { didSet { onChange?() } }
    private(set) var micCheck: MicCheckPhase = .idle { didSet { onChange?() } }
    var onChange: (() -> Void)?
    var lockedGain: Double?
    var keepsDefaultInput = false { didSet { if keepsDefaultInput { state.isDefaultInput = true } } }
    private(set) var permission: MicrophonePermission
    private var check: Task<Void, Never>?

    nonisolated let level: @Sendable () -> Double

    init(state: MicAudioState = .demo, permission: MicrophonePermission = .granted, level: @escaping @Sendable () -> Double = speech) {
        self.state = state
        self.permission = permission
        self.level = level
    }

    func start() {}
    func stop() { check?.cancel() }

    func setGain(_ value: Double) { state.gain = Self.gain(value) }
    func setMuted(_ muted: Bool) { state.isMuted = muted }
    func setMonitor(on: Bool) { state.monitorIsOn = on }
    func setMonitorLevel(_ value: Double) { state.monitorLevel = LevelControl(value: value) }
    func setHeadphones(_ value: Double) { state.headphones = LevelControl(value: value) }

    func requestPermission() async -> Bool {
        permission = .granted
        onChange?()
        return true
    }

    func setMetering(_ on: Bool) {}

    func startMicCheck() {
        check?.cancel()
        check = Task { [weak self] in
            let step = 0.1, length = 5.0
            for time in stride(from: 0, to: length, by: step) {
                self?.micCheck = .recording(secondsLeft: length - time)
                guard (try? await Task.sleep(for: .seconds(step))) != nil else { return }
            }
            for time in stride(from: 0, to: length, by: step) {
                self?.micCheck = .playing(progress: time / length)
                guard (try? await Task.sleep(for: .seconds(step))) != nil else { return }
            }
            self?.micCheck = .idle
        }
    }

    func cancelMicCheck() {
        check?.cancel()
        micCheck = .idle
    }

    /// The range of a QuadCast S: -12 to +7 dB.
    nonisolated static func gain(_ value: Double) -> LevelControl {
        LevelControl(value: value, decibels: -12 + 19 * value)
    }

    /// Words with short pauses between them.
    nonisolated static let speech: @Sendable () -> Double = {
        let time = LightClock.now
        let sentence = max(0, sin(time * 0.9) + 0.75) / 1.75
        let syllables = 0.62 + 0.24 * sin(time * 7.3) + 0.14 * sin(time * 12.7 + 1)
        return min(max(0.08 + 0.78 * sentence.squareRoot() * syllables, 0), 1)
    }
}

extension MicAudioState {
    static var demo: MicAudioState {
        var state = MicAudioState()
        state.isPresent = true
        state.name = "QuadCast S"
        state.gain = DemoMicAudioService.gain(0.72)
        state.isMuted = false
        state.monitorIsOn = false
        state.monitorLevel = LevelControl(value: 0.5)
        state.headphones = LevelControl(value: 0.64)
        state.isDefaultInput = true
        return state
    }

    func with(_ change: (inout MicAudioState) -> Void) -> MicAudioState {
        var copy = self
        change(&copy)
        return copy
    }
}
