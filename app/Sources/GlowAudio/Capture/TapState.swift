// SPDX-License-Identifier: GPL-2.0-only
import CoreAudio

/// Everything the audio thread works with. It has some 10 ms per buffer and must never wait, so this is plain memory
/// prepared in advance: no Swift objects, no allocation, no locks that wait, no Objective-C.
struct TapState {
    private let sampleRate: Double
    private let writer: Handoff.Writer
    /// Room for the recording, one channel. Empty when only the level is wanted.
    private let samples: UnsafeMutableBufferPointer<Float>
    private var keptFrames = 0
    private var reading = TapReading()

    init(sampleRate: Double, keepSeconds: Double, writer: Handoff.Writer) {
        self.sampleRate = sampleRate
        self.writer = writer
        samples = .allocate(capacity: Int((sampleRate * keepSeconds).rounded(.up)))
        samples.initialize(repeating: 0)
    }

    /// Audio thread only. Expects the 32-bit float samples CoreAudio gives by default.
    mutating func consume(_ input: UnsafePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard buffers.count > 0 else { return }
        var peak: Float = 0
        for index in 0..<buffers.count {
            let buffer = buffers[index]
            guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
            for sample in 0..<Int(buffer.mDataByteSize) / MemoryLayout<Float>.size { peak = max(peak, abs(data[sample])) }
        }
        let frames = keep(buffers[0])
        guard frames > 0 else { return }

        let target = LevelScale.level(decibels: LevelScale.decibels(amplitude: Double(peak)))
        reading.level = LevelBallistics.next(from: reading.level, toward: target, elapsed: Double(frames) / sampleRate)
        reading.recorded = Double(keptFrames) / sampleRate
        reading.isFull = !samples.isEmpty && keptFrames == samples.count
        reading.buffers += 1
        writer.offer(reading)
    }

    /// Mixes the channels into one, which is what the other side of a call hears. Returns the frames in the buffer.
    private mutating func keep(_ buffer: AudioBuffer) -> Int {
        let channels = Int(buffer.mNumberChannels)
        guard channels > 0, let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { return 0 }
        let frames = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.size * channels)
        let kept = min(frames, samples.count - keptFrames)
        for frame in 0..<kept {
            var sum: Float = 0
            for channel in 0..<channels { sum += data[frame * channels + channel] }
            samples[keptFrames + frame] = sum / Float(channels)
        }
        keptFrames += kept
        return frames
    }

    // The rest is for the thread that owns the tap, after the device has been stopped.

    func recording() -> Recording {
        Recording(samples: Array(samples.prefix(keptFrames)), sampleRate: sampleRate)
    }

    /// Wipes the sound and gives the memory back.
    func destroy() {
        samples.update(repeating: 0)
        samples.deallocate()
    }
}
