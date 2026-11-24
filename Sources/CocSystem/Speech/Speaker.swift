import Foundation
import AVFoundation
import CocCore

@MainActor
public final class Speaker: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    public static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()
    @Published public private(set) var speakingID: String?

    private override init() {
        super.init()
        synth.delegate = self
    }

    public func toggle(_ text: String, language: Language, id: String) {
        if synth.isSpeaking {
            let same = speakingID == id
            synth.stopSpeaking(at: .immediate)
            speakingID = nil
            if same { return }
        }
        let utt = AVSpeechUtterance(string: text)
        utt.voice = AVSpeechSynthesisVoice(language: language.speechCode)
        utt.rate = AVSpeechUtteranceDefaultSpeechRate
        speakingID = id
        synth.speak(utt)
    }

    public func stop() {
        synth.stopSpeaking(at: .immediate)
        speakingID = nil
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speakingID = nil }
    }
}
