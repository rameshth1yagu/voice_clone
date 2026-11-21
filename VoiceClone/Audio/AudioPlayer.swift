import AVFoundation
import Observation

/// Plays one clip at a time and remembers which one is playing.
@MainActor
@Observable
final class AudioPlayer: NSObject, AVAudioPlayerDelegate {
    private(set) var playingID: String?
    @ObservationIgnored private var player: AVAudioPlayer?

    func play(_ data: Data, id: String) throws {
        stop()
        try AudioSession.activate()
        let player = try AVAudioPlayer(data: data)
        player.delegate = self
        player.play()
        self.player = player
        playingID = id
    }

    func stop() {
        player?.stop()
        player = nil
        playingID = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if self.player === player { self.stop() }
        }
    }
}
