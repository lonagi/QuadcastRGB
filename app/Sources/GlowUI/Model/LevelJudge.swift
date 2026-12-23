// SPDX-License-Identifier: GPL-2.0-only
import Foundation

enum LevelVerdict: Hashable { case silence, tooQuiet, good, tooLoud }

/// Judges speech by its loudest moments of the last seconds: pauses between words say nothing about the gain.
struct LevelJudge {
    private(set) var verdict: LevelVerdict = .silence
    private var peak = 0.0
    private var quietTime: TimeInterval = 0

    /// Below this it is the room, not a voice.
    private static let speech = 0.2
    /// A sentence may end; after this long nobody is talking.
    private static let patience: TimeInterval = 4

    mutating func hear(_ level: Double, for seconds: TimeInterval) {
        let level = level.isFinite ? min(max(level, 0), 1) : 0
        peak = max(level, peak - seconds * 0.12)
        quietTime = level < Self.speech ? quietTime + seconds : 0
        verdict = if quietTime >= Self.patience || peak < Self.speech {
            .silence
        } else if peak < LevelMeter.goodRange.lowerBound {
            .tooQuiet
        } else if peak > LevelMeter.goodRange.upperBound {
            .tooLoud
        } else {
            .good
        }
    }
}
