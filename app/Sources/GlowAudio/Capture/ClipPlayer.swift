// SPDX-License-Identifier: GPL-2.0-only
import AVFoundation

/// Plays a recording through the Mac's default output.
@MainActor
protocol ClipPlayer: AnyObject {
    /// false if it can not be played.
    func play(_ recording: Recording) -> Bool
    /// 0...1, nil when nothing is playing (any more).
    var progress: Double? { get }
    func stop()
}

/// `AVAudioPlayer` follows the default output by itself, also when headphones come and go while it plays.
@MainActor
final class MemoryClipPlayer: ClipPlayer {
    private var player: AVAudioPlayer?

    func play(_ recording: Recording) -> Bool {
        stop()
        guard let player = try? AVAudioPlayer(data: recording.wav()), player.duration > 0, player.play() else { return false }
        self.player = player
        return true
    }

    var progress: Double? {
        guard let player, player.isPlaying else { return nil }
        return min(1, player.currentTime / player.duration)
    }

    func stop() {
        player?.stop()
        player = nil
    }
}
