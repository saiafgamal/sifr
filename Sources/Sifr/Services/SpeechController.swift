import AVFoundation
import Observation

/// Reading an article aloud: `idle` or `speaking`. Speech ends on its own when
/// the text runs out, so the controller watches the synthesizer while speaking.
@MainActor
@Observable
final class SpeechController {
    enum State: Equatable, Sendable { case idle, speaking }

    private let synthesizer = AVSpeechSynthesizer()
    private(set) var state: State = .idle
    /// Identifies the current utterance, so a watcher for an earlier one
    /// cannot end a later one.
    private var session = 0

    var isSpeaking: Bool { state == .speaking }

    func toggle(text: String, language: String, rate: Float) {
        switch state {
        case .speaking: stop()
        case .idle: speak(text, language: language, rate: rate)
        }
    }

    func stop() {
        session += 1
        synthesizer.stopSpeaking(at: .immediate)
        state = .idle
    }

    private func speak(_ text: String, language: String, rate: Float) {
        guard !text.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: language)
        utterance.rate = min(max(rate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        synthesizer.speak(utterance)
        session += 1
        state = .speaking
        let started = session
        Task { @MainActor [weak self] in
            while let self, self.session == started, self.synthesizer.isSpeaking {
                try? await Task.sleep(for: .milliseconds(300))
            }
            if let self, self.session == started { self.state = .idle }
        }
    }
}
