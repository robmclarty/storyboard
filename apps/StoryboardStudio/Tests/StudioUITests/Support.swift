import Foundation
import StudioCore
import StudioVoice
import Testing
@testable import StudioUI

/// A listener the test speaks through, so words arrive exactly when it says.
final class Mouth: Listener, @unchecked Sendable {
    let meter = Meter()
    private let lock = NSLock()
    private var events: AsyncStream<VoiceEvent>.Continuation?
    private var stops = 0
    /// Whether it may be used straight away. Otherwise the test lets it with `open()`.
    private let isAllowed: Bool
    /// What happens when the microphone is told to stop. By default the last words are confirmed.
    private let onFinish: @Sendable (Mouth) -> Void

    init(isAllowed: Bool = true, onFinish: @escaping @Sendable (Mouth) -> Void = { $0.end(.finished) }) {
        self.isAllowed = isAllowed
        self.onFinish = onFinish
    }

    var stopCount: Int { lock.withLock { stops } }

    func listen() -> AsyncStream<VoiceEvent> {
        AsyncStream { continuation in
            lock.withLock { events = continuation }
            if isAllowed { continuation.yield(.listening) }
        }
    }

    func open() { _ = lock.withLock { events }?.yield(.listening) }

    func finish() {
        lock.withLock { stops += 1 }
        onFinish(self)
    }

    func say(_ words: Recognized) { _ = lock.withLock { events }?.yield(.heard(words)) }

    func end(_ ending: Ending) {
        let events = lock.withLock { self.events }
        events?.yield(.ended(ending))
        events?.finish()
    }
}

/// Lets the demo say a word only when the test allows it, so a busy Mac can't hurry it past a pause or slow it past a limit.
final class Prompter: @unchecked Sendable {
    private let lock = NSLock()
    private var allowed = 0
    private var isFlowing = false

    /// Lets this many more words through.
    func allow(_ words: Int) { lock.withLock { allowed += words } }
    /// Lets every word through from now on, with no wait between them.
    func flow() { lock.withLock { isFlowing = true } }

    /// What the demo waits on before each word.
    func cue() async {
        while !Task.isCancelled {
            let may = lock.withLock {
                if isFlowing { return true }
                guard allowed > 0 else { return false }
                allowed -= 1
                return true
            }
            if may { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
    }
}

struct TookTooLong: Error {}

/// Waits for something to come true, and fails the test if it doesn't.
@MainActor func until(_ what: Comment, within limit: Duration = .seconds(10), sourceLocation: SourceLocation = #_sourceLocation, _ isTrue: () -> Bool) async throws {
    let clock = ContinuousClock(), end = clock.now + limit
    while !isTrue() {
        if clock.now > end {
            Issue.record("Waited too long for \(what)", sourceLocation: sourceLocation)
            throw TookTooLong()
        }
        try await Task.sleep(for: .milliseconds(4))
    }
}

/// An interview with three written answers and their pins, and nobody to send them to yet.
@MainActor func answered(
    _ answers: [String] = ["A practice tool for guitarists.", "A marked phrase plays back twice. I’d give it two weekends.", "Never post a recording without asking."], microphone: @escaping @MainActor () -> any Listener = { Mouth() }
) async -> Idea {
    let idea = Idea(microphone: microphone)
    for (index, answer) in answers.enumerated() {
        idea.type(index)
        idea.typed(answer)
        idea.endTyping()
    }
    await idea.pinsSettled()
    return idea
}
