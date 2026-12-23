// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// A short piece of sound in memory, one channel.
struct Recording: Sendable, Equatable {
    var samples: [Float] = []
    var sampleRate: Double = 0

    var peak: Float { samples.reduce(0) { max($0, abs($1)) } }

    /// The bytes of a .wav file with 32-bit float samples, for players that want a file.
    func wav() -> Data {
        let bytesPerSample = MemoryLayout<Float>.size
        let soundSize = UInt32(samples.count * bytesPerSample)
        let rate = UInt32(sampleRate)

        var data = Data(capacity: 44 + Int(soundSize))
        func append(_ text: String) { data.append(contentsOf: text.utf8) }
        func append(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func append(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }

        append("RIFF")
        append(36 + soundSize)
        append("WAVE")
        append("fmt ")
        append(UInt32(16))
        append(UInt16(3)) // float samples
        append(UInt16(1)) // channels
        append(rate)
        append(rate * UInt32(bytesPerSample))
        append(UInt16(bytesPerSample))
        append(UInt16(8 * bytesPerSample))
        append("data")
        append(soundSize)
        // Every Mac is little-endian, the byte order WAV wants.
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }
}
