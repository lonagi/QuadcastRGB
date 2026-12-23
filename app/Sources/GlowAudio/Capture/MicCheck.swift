// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio
import Foundation
import GlowCore

/// Reasons a mic check can fail, in the words the user reads. The UI uses them as keys for translation.
enum MicCheckFailure: String, CaseIterable {
    case notAllowed = "Allow access to the microphone first."
    case noMic = "The microphone is not connected."
    case unplugged = "The microphone was unplugged."
    case changed = "The microphone settings changed. Please try again."
    case noSound = "No sound comes from the microphone."
    case silence = "The recording is silent. The microphone may be muted."
    case playback = "The recording could not be played."
}

/// Records a few seconds in memory and plays them back. There is one, so two checks can never overlap.
@MainActor
final class MicCheck {
    static let seconds = 5.0
    private static let reportInterval: TimeInterval = 0.1
    /// Headphones may take a moment to switch to the mic, a working mic never takes that long.
    private static let patience: TimeInterval = 2
    /// Muted mics send exact zeros or next to nothing. About -90 dBFS.
    private static let silencePeak: Float = 0.00003

    private let capture: any MicCapture
    private let player: any ClipPlayer
    private let scheduler: any Scheduler
    private let onChange: @MainActor () -> Void

    private var tick: ScheduledWork?
    private var lastBuffer = 0
    private var lastSound: TimeInterval = 0
    /// Tells a late answer from a check that was cancelled in the meantime.
    private var attempt = 0

    private(set) var phase = MicCheckPhase.idle { didSet { if phase != oldValue { onChange() } } }

    init(
        capture: any MicCapture, player: any ClipPlayer, scheduler: any Scheduler, onChange: @escaping @MainActor () -> Void
    ) {
        self.capture = capture
        self.player = player
        self.scheduler = scheduler
        self.onChange = onChange
    }

    var isRunning: Bool { isRecording || isPlaying }

    private var isRecording: Bool { if case .recording = phase { true } else { false } }
    private var isPlaying: Bool { if case .playing = phase { true } else { false } }

    func start(device: AudioObjectID) {
        guard !isRunning else { return }
        attempt += 1
        lastBuffer = 0
        lastSound = scheduler.now
        capture.start(device: device, keepSeconds: Self.seconds)
        phase = .recording(secondsLeft: Self.seconds)
        scheduleTick()
    }

    func cancel() {
        end(with: .idle)
    }

    func fail(_ reason: MicCheckFailure) {
        end(with: .failed(reason.rawValue))
    }

    /// The mic went away or changed. Playback does not need it any more.
    func interruptRecording(_ reason: MicCheckFailure) {
        if isRecording { fail(reason) }
    }

    private func end(with phase: MicCheckPhase) {
        attempt += 1
        tick?.cancel()
        tick = nil
        capture.stop()
        player.stop()
        self.phase = phase
    }

    private func scheduleTick() {
        tick = scheduler.after(Self.reportInterval) { [weak self] in self?.report() }
    }

    private func report() {
        tick = nil
        switch phase {
        case .recording: reportRecording()
        case .playing: reportPlaying()
        case .idle, .failed: break
        }
    }

    private func reportRecording() {
        let reading = capture.read()
        if reading.buffers != lastBuffer {
            lastSound = scheduler.now
        } else if scheduler.now - lastSound >= Self.patience {
            return fail(.noSound)
        }
        lastBuffer = reading.buffers
        if reading.isFull { return playBack() }
        phase = .recording(secondsLeft: max(0, Self.seconds - reading.recorded))
        scheduleTick()
    }

    private func playBack() {
        let current = attempt
        capture.finish { [weak self] recording in
            guard let self, attempt == current else { return }
            guard recording.peak > Self.silencePeak else { return fail(.silence) }
            guard player.play(recording) else { return fail(.playback) }
            phase = .playing(progress: 0)
            scheduleTick()
        }
    }

    private func reportPlaying() {
        guard let progress = player.progress else { return end(with: .idle) }
        phase = .playing(progress: progress)
        scheduleTick()
    }
}
