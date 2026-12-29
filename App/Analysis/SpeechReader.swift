import AVFoundation
import Observation

/// Reads an analysis aloud with the system voice, one piece after the other.
@MainActor @Observable
final class SpeechReader: NSObject, AVSpeechSynthesizerDelegate {
    /// Times the usual speed. The voice's own scale is steep, so 1.3 is already fast.
    static let speeds = [0.8, 1, 1.1, 1.2, 1.3]

    enum Playback { case idle, playing, paused }

    private(set) var playback: Playback = .idle
    /// The report line being read, to mark it on screen.
    private(set) var lineID: Int?
    /// How far the voice is in a long line, in tenths, so the screen can follow it; 0 for a line that fits on the screen.
    private(set) var tenthsRead = 0

    /// Characters of a line that may not fit on the screen as a whole.
    private static let longLine = 400

    private let synthesizer = AVSpeechSynthesizer()
    private var queued: [ObjectIdentifier: Int?] = [:]
    private var lastPiece: ObjectIdentifier?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func play(_ pieces: [(lineID: Int?, text: String)], speed: Double) {
        if playback == .paused {
            synthesizer.continueSpeaking()
        } else {
            // Heard also with the silent switch on, as other audio the user asks for.
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            for piece in pieces {
                let utterance = AVSpeechUtterance(string: piece.text)
                utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * Float(speed))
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
        tenthsRead = 0
        lastPiece = nil
        queued = [:]
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let piece = ObjectIdentifier(utterance)
        Task { @MainActor in if let found = queued[piece] { tenthsRead = 0; lineID = found } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange,
                                       utterance: AVSpeechUtterance) {
        let length = utterance.speechString.utf16.count
        let tenths = range.location * 10 / max(length, 1)
        Task { @MainActor in if playback != .idle, length > Self.longLine, tenths != tenthsRead { tenthsRead = tenths } }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let piece = ObjectIdentifier(utterance)
        Task { @MainActor in if piece == lastPiece { finish() } }
    }
}
