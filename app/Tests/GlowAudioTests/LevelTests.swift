// SPDX-License-Identifier: GPL-2.0-only
import AVFoundation
import CoreAudio
import Testing
@testable import GlowAudio

struct LevelScaleTests {
    @Test(arguments: [(0, 1), (-60, 0), (-30, 0.5), (-12, 0.8), (6, 1), (-90, 0), (-Double.infinity, 0)] as [(Double, Double)])
    func mapsDecibelsEvenly(decibels: Double, level: Double) {
        #expect(abs(LevelScale.level(decibels: decibels) - level) < 1e-12)
    }

    @Test func brokenNumbersAreSilence() { #expect(LevelScale.level(decibels: .nan) == 0) }

    @Test func fullScaleIsZeroDecibels() {
        #expect(LevelScale.decibels(amplitude: 1) == 0)
        #expect(abs(LevelScale.decibels(amplitude: 0.5) + 6.02) < 0.01)
        #expect(LevelScale.decibels(amplitude: 0) == -.infinity)
    }

    @Test func risesFastAndFallsSlowly() {
        let buffer = 512.0 / 48000
        let up = LevelBallistics.next(from: 0, toward: 1, elapsed: buffer)
        let down = LevelBallistics.next(from: 1, toward: 0, elapsed: buffer)
        #expect(up > 0.6)
        #expect(down > 0.9)
        #expect(LevelBallistics.next(from: 0.4, toward: 0.4, elapsed: buffer) == 0.4)
    }

    @Test func speedDoesNotDependOnTheBufferSize() {
        var small = 1.0
        for _ in 0..<8 { small = LevelBallistics.next(from: small, toward: 0, elapsed: 0.01) }
        #expect(abs(small - LevelBallistics.next(from: 1, toward: 0, elapsed: 0.08)) < 1e-9)
    }
}

struct TapStateTests {
    /// Feeds interleaved samples the way CoreAudio does.
    private func feed(_ samples: [Float], channels: UInt32 = 2, to state: inout TapState) {
        var samples = samples
        samples.withUnsafeMutableBytes { bytes in
            var list = AudioBufferList(
                mNumberBuffers: 1,
                mBuffers: AudioBuffer(mNumberChannels: channels, mDataByteSize: UInt32(bytes.count), mData: bytes.baseAddress))
            state.consume(&list)
        }
    }

    @Test func publishesTheLoudestSampleOfAnyChannel() {
        let handoff = Handoff()
        var state = TapState(sampleRate: 100, keepSeconds: 0, writer: handoff.writer)
        defer { state.destroy() }
        for _ in 0..<50 { feed([0, 0, 0.01, -0.1], to: &state) }
        let reading = handoff.read()
        #expect(abs(reading.level - (1 - 20.0 / 60)) < 0.001)
        #expect(reading.buffers == 50)
        #expect(reading.recorded == 0)
        #expect(!reading.isFull, "there is nothing to fill")
        #expect(state.recording().samples.isEmpty)
    }

    @Test func keepsAMonoMixUntilItIsFull() {
        let handoff = Handoff()
        var state = TapState(sampleRate: 4, keepSeconds: 1, writer: handoff.writer)
        defer { state.destroy() }
        feed([1, 0, 0.5, 0.5, -1, 0], to: &state)
        #expect(handoff.read().recorded == 0.75)
        #expect(!handoff.read().isFull)
        feed([0.25, 0.25, 9, 9, 9, 9], to: &state)
        #expect(handoff.read().recorded == 1)
        #expect(handoff.read().isFull)
        #expect(state.recording() == Recording(samples: [0.5, 0.5, -0.5, 0.25], sampleRate: 4))
    }

    @Test func survivesEmptyBuffersAndBrokenSamples() {
        let handoff = Handoff()
        var state = TapState(sampleRate: 100, keepSeconds: 0, writer: handoff.writer)
        defer { state.destroy() }
        feed([], to: &state)
        var nothing = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: 64, mData: nil))
        state.consume(&nothing)
        #expect(handoff.read() == TapReading())
        feed([.nan, .nan], to: &state)
        #expect(handoff.read().level == 0)
        #expect(handoff.read().buffers == 1)
    }

    /// Two threads for real: a reading must never be half old, half new.
    @Test func handoffIsNeverTorn() async {
        let handoff = Handoff()
        let writing = Task.detached {
            let writer = handoff.writer
            var accepted = 0
            for step in 1...200_000 where writer.offer(TapReading(level: Double(step), recorded: Double(step), buffers: step)) {
                accepted += 1
            }
            return accepted
        }
        var last = 0
        for _ in 0..<200_000 {
            let reading = handoff.read()
            #expect(reading.level == Double(reading.buffers) && reading.recorded == reading.level)
            #expect(reading.buffers >= last)
            last = reading.buffers
        }
        #expect(await writing.value > 0)
        handoff.reset()
        #expect(handoff.read() == TapReading())
    }
}

/// The real tap, but on a device that does not exist: nothing is recorded.
struct InputTapTests {
    @Test func aMissingDeviceIsQuietAndHarmless() async {
        let tap = InputTap()
        tap.start(device: AudioObjectID(kAudioObjectUnknown), keepSeconds: 5)
        tap.start(device: AudioObjectID(kAudioObjectUnknown), keepSeconds: 0)
        tap.stop()
        let recording = await withCheckedContinuation { answer in tap.finish { answer.resume(returning: $0) } }
        #expect(recording == Recording())
        #expect(tap.read() == TapReading())
    }
}

struct RecordingTests {
    /// Opens the file bytes with the real player, without playing them.
    @Test func makesAFileThePlayerUnderstands() throws {
        let recording = Recording(samples: (0..<24000).map { sin(Float($0) / 20) * 0.5 }, sampleRate: 48000)
        let player = try AVAudioPlayer(data: recording.wav())
        #expect(abs(player.duration - 0.5) < 0.001)
        #expect(player.numberOfChannels == 1)
        #expect(player.format.sampleRate == 48000)
        #expect(abs(recording.peak - 0.5) < 0.001)
    }
}
