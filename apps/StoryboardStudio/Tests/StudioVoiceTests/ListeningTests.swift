import AVFoundation
import Foundation
import StudioCore
import Synchronization
import Testing
@testable import StudioVoice

/// A sentence spoken into a file by this Mac's own voice. Nothing is played aloud.
func recording(of words: String) throws -> URL {
    let file = FileManager.default.temporaryDirectory.appending(path: "studio-voice-\(UUID().uuidString).aiff")
    let say = Process()
    say.executableURL = URL(filePath: "/usr/bin/say")
    say.arguments = ["-o", file.path, words]
    try say.run()
    say.waitUntilExit()
    return file
}

@Suite("Listening on this Mac", .serialized)
struct ListeningOnThisMac {
    @Test("hears a recording as interim words, then confirms them after it's stopped", .timeLimit(.minutes(1)))
    func file() async throws {
        let audio = try recording(of: "I'm imagining a trail journal for solo hikers.")
        defer { try? FileManager.default.removeItem(at: audio) }
        let listener = LocalListener(file: audio)
        var take = Take(id: 1, question: 0, into: "")
        var interims = 0, loudest = 0.0, ending: Ending?
        for await event in listener.listen() {
            loudest = max(loudest, listener.meter.latest.level)
            switch event {
            case .heard(let words):
                if case .interim = words { interims += 1 }
                take.hear(words)
                // The voice has a few seconds of audio. Stop as a person would, once the words are there.
                if take.text.lowercased().contains("hikers") { listener.finish() }
            case .ended(let how): ending = how
            case .listening, .preparing: break
            }
        }
        // A Mac that can't get the language's model says so, which is all there is to check on it.
        if case .failed(.noModel)? = ending { return }
        #expect(ending == .finished)
        #expect(take.text.lowercased().contains("trail journal"))
        #expect(take.interimSpan == nil)
        #expect(interims > 0)
        #expect(loudest > 0.3)
        #expect(listener.meter.latest.level == 0)
    }

    @Test("stopping before it has started still ends the take", .timeLimit(.minutes(1)))
    func early() async throws {
        let audio = try recording(of: "Hello.")
        defer { try? FileManager.default.removeItem(at: audio) }
        let listener = LocalListener(file: audio)
        let events = listener.listen()
        listener.finish()
        var last: VoiceEvent?
        for await event in events { last = event }
        if case .ended = last {} else { Issue.record("It never ended: \(String(describing: last))") }
    }

    /// Never hears anything, and takes its time the second time it's told to stop.
    private final class SlowToStop: AudioSource, @unchecked Sendable {
        private let stops = Mutex(0)
        func start(into meter: Meter, onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void, onChange: @escaping @Sendable () -> Void) throws {}
        func stop() {
            let count = stops.withLock { count in
                count += 1
                return count
            }
            if count == 2 { Thread.sleep(forTimeInterval: 0.4) }
        }
    }

    @Test("a take that's stopped while it gets ready says once that it ended", .timeLimit(.minutes(1)))
    func twoSides() async {
        // The person and the take itself both end it here, and the first is still busy when the second is done.
        let listener = LocalListener(source: SlowToStop(), locale: Locale(identifier: "en_US")), events = listener.listen()
        listener.finish()
        var heard: [VoiceEvent] = []
        for await event in events { heard.append(event) }
        #expect(heard.filter { if case .preparing = $0 { false } else { true } } == [.ended(.finished)])
    }

    @Test("a dropped take says nothing more")
    func dropped() async throws {
        let listener = ScriptedListener("one two three four five six", pace: .milliseconds(10))
        var heard = 0
        for await event in listener.listen() {
            if case .heard = event { heard += 1 }
            if heard == 2 { break }
        }
        try await Task.sleep(for: .milliseconds(100))
        #expect(heard == 2)
        #expect(listener.meter.latest.level == 0)
    }
}

@Suite("The scripted voice")
struct ScriptedVoice {
    @Test("says its line a word at a time and confirms it")
    func line() async {
        var take = Take(id: 1, question: 0, into: "")
        for await event in ScriptedListener("two Saturdays", pace: .zero).listen() {
            if case .heard(let words) = event { take.hear(words) }
        }
        #expect(take.text == "two Saturdays")
        #expect(!take.hasInterim)
    }

    @Test("stopped early, it keeps only what it had said")
    func early() async {
        let listener = ScriptedListener("one two three four five six seven eight", pace: .milliseconds(5))
        var take = Take(id: 1, question: 0, into: "")
        for await event in listener.listen() {
            if case .heard(let words) = event { take.hear(words) }
            if take.text.hasSuffix("three") { listener.finish() }
        }
        #expect(take.text.hasPrefix("one two three"))
        #expect(!take.text.hasSuffix("eight"))
    }
}
