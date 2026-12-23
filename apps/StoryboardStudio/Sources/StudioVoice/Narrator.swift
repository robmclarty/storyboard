import AVFoundation
import StudioCore

/// Reads an answer aloud with a voice already on this Mac, and says which word it's on.
@MainActor
public final class Narrator: NSObject {
    /// The words being spoken, or nil once it stops.
    public var onWord: (Span?) -> Void = { _ in }
    public private(set) var isSpeaking = false

    private let synthesizer = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    public func speak(_ text: String) {
        stop()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.voice(for: .current)
        utterance.preUtteranceDelay = 0.1
        current = utterance
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    public func stop() {
        guard isSpeaking else { return }
        current = nil
        isSpeaking = false
        synthesizer.stopSpeaking(at: .immediate)
        onWord(nil)
    }

    /// The best voice installed for the person's language. The novelty voices are left out.
    static func voice(for locale: Locale) -> AVSpeechSynthesisVoice? {
        let language = locale.language.languageCode?.identifier ?? "en"
        let own = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(language) && !$0.voiceTraits.contains(.isNoveltyVoice) }
        let region = locale.identifier(.bcp47)
        return own.max { a, b in (a.quality.rawValue, a.language == region ? 1 : 0) < (b.quality.rawValue, b.language == region ? 1 : 0) }
            ?? AVSpeechSynthesisVoice(language: region)
    }

    private func ended(_ utterance: ObjectIdentifier) {
        // A stopped reading can report its end after the next one began.
        guard let current, ObjectIdentifier(current) == utterance else { return }
        self.current = nil
        isSpeaking = false
        onWord(nil)
    }
}

extension Narrator: AVSpeechSynthesizerDelegate {
    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange, utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            if let current = self.current, ObjectIdentifier(current) == id { self.onWord(Span(range)) }
        }
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.ended(id) }
    }

    public nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.ended(id) }
    }
}
