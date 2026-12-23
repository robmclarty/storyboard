import Foundation
import StudioCore

/// Why dictation can't go on. The words so far always stay, and typing always works.
public enum VoiceProblem: Error, Equatable, Sendable {
    case microphoneDenied
    case noMicrophone
    /// This Mac has no on-device recognition for the language.
    case noSpeech(String)
    /// The language's model isn't here and couldn't be fetched.
    case noModel(String)
    case inputChanged
    case couldNotStart(String)

    public var message: String {
        switch self {
        case .microphoneDenied: "Storyboard Studio can’t use the microphone. Allow it in System Settings, or type instead."
        case .noMicrophone: "No microphone is connected. You can type instead."
        case .noSpeech(let language): "This Mac can’t recognize \(language) on its own, and your voice is never sent anywhere else. You can type instead."
        case .noModel(let language): "The on-device speech model for \(language) isn’t installed and couldn’t be fetched. You can type instead."
        case .inputChanged: "The microphone changed, so listening stopped. Your words are still here."
        case .couldNotStart(let why): "Listening couldn’t start. \(why) You can type instead."
        }
    }
}

/// How a take ended.
public enum Ending: Equatable, Sendable {
    /// Every word was confirmed.
    case finished
    /// It stopped before the last words were confirmed, so they need a look.
    case cutShort
    case failed(VoiceProblem)
}

public enum VoiceEvent: Equatable, Sendable {
    /// The language's speech model is on its way, with how much is here when that's known.
    case preparing(Double?)
    case listening
    case heard(Recognized)
    case ended(Ending)
}

/// Something that listens to one take at a time and gives what it hears.
public protocol Listener: Sendable {
    var meter: Meter { get }
    /// Starts a take. The stream ends after `ended`, and dropping it stops the microphone at once.
    func listen() -> AsyncStream<VoiceEvent>
    /// Stops the microphone, then lets the last words be confirmed.
    func finish()
}
