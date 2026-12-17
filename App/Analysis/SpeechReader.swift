import AVFoundation
import Observation

/// Reads an analysis aloud with the system voice, one piece after the other.
@MainActor @Observable
final class SpeechReader: NSObject, AVSpeechSynthesizerDelegate {
    enum Playback { case idle, playing, paused }

    private(set) var playback: Playback = .idle
    /// The report line being read, to mark it on screen.
    private(set) var lineID: Int?

    private let synthesizer = AVSpeechSynthesizer()
    private var queued: [ObjectIdentifier: Int?] = [:]
    private var lastPiece: ObjectIdentifier?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func play(_ pieces: [(lineID: Int?, text: String)]) {
        if playback == .paused {
            synthesizer.continueSpeaking()
        } else {
            // Heard also with the silent switch on, as other audio the user asks for.
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            for piece in pieces {
                let utterance = AVSpeechUtterance(string: piece.text)
                queued[ObjectIdentifier(utterance)] = piece.lineID
                lastPiece = ObjectIdentifier(utterance)
                synthesizer.speak(utterance)
            }
        }
        playback = .playing
    }

    func pause() {
        synthesizer.pauseSpeaking(at: .word)
        playback = .paused
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        finish()
    }

    private func finish() {
        playback = .idle
        lineID = nil
        lastPiece = nil
        queued = [:]
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let piece = ObjectIdentifier(utterance)
        Task { @MainActor in if let found = queued[piece] { lineID = found } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let piece = ObjectIdentifier(utterance)
        Task { @MainActor in if piece == lastPiece { finish() } }
    }
}
