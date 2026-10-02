import AVFoundation
import Observation

@MainActor
@Observable
final class SpeechController {
    private let synthesizer = AVSpeechSynthesizer()
    private(set) var isSpeaking = false

    func toggle(text: String, language: String, rate: Float) {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
            isSpeaking = false
            return
        }
        guard !text.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: language)
        utterance.rate = min(max(rate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        synthesizer.speak(utterance)
        isSpeaking = true
        Task { @MainActor [weak self] in
            while self?.synthesizer.isSpeaking == true {
                try? await Task.sleep(for: .milliseconds(300))
            }
            self?.isSpeaking = false
        }
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
    }
}
