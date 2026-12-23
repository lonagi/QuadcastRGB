// SPDX-License-Identifier: GPL-2.0-only
import Foundation

/// How loudness becomes a position on the meter. Pure maths, also used on the audio thread.
enum LevelScale {
    /// Quieter than this is silence. A quiet room at full gain sits around -55 dBFS.
    static let floorDecibels = -60.0

    /// -infinity for silence, 0 for the loudest sample the mic can send.
    static func decibels(amplitude: Double) -> Double {
        amplitude > 0 ? 20 * log10(amplitude) : -.infinity
    }

    /// -60...0 dBFS to 0...1, evenly in decibels, the way loudness is heard.
    static func level(decibels: Double) -> Double {
        guard decibels > floorDecibels else { return 0 }
        return min(1, 1 - decibels / floorDecibels)
    }
}

/// Fast up, slow down: a syllable shows at once, and the meter does not flicker between words.
enum LevelBallistics {
    static let rise: TimeInterval = 0.01
    static let fall: TimeInterval = 0.25

    static func next(from level: Double, toward target: Double, elapsed: TimeInterval) -> Double {
        let time = target > level ? rise : fall
        return target + (level - target) * exp(-elapsed / time)
    }
}
