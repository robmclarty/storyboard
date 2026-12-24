import Foundation
import StudioCore
import StudioEngine
import StudioVoice
import Testing
@testable import StudioUI

@MainActor @Suite("Answering by voice and by hand")
struct Answering {
    @Test("a new idea is empty: no words, no pins, no project, and the microphone off")
    func empty() {
        let idea = Idea(microphone: { Issue.record("the microphone was opened"); return Mouth() })
        #expect(idea.asked.answers.allSatisfy { $0.text.isEmpty && $0.phrases.isEmpty && !$0.skipped })
        #expect(idea.asked.questions == Role.intakeQuestions)
        #expect(!idea.isListening && idea.project == nil && !idea.hasUnsent && idea.selection == nil)
        #expect(idea.outgoing == .waiting([0, 1, 2]))
    }

    @Test("words show as they're heard, and typing carries on in the same answer")
    func mixed() async throws {
        let mouth = Mouth()
        let idea = Idea(microphone: { mouth })
        idea.toggleDictation()
        try await until("the microphone") { idea.listening?.phase == .hearing }
        mouth.say(.interim("a map of"))
        try await until("the interim words") { idea.brief.answers[0].text == "a map of" }
        #expect(idea.listening?.take.interimSpan == Span(0, 8))
        mouth.say(.final("A map of tide pools"))
        try await until("the confirmed words") { idea.brief.answers[0].text == "A map of tide pools" }
        #expect(idea.listening?.take.hasInterim == false)

        idea.type()
        try await until("the editor") { idea.typing != nil }
        #expect(idea.listening == nil && mouth.stopCount == 1)
        idea.typed("A map of tide pools for my kids.")
        idea.endTyping()
        #expect(idea.brief.answers[0].text == "A map of tide pools for my kids.")
        #expect(idea.place == .capture(0))
        idea.undo()
        #expect(idea.brief.answers[0].text == "A map of tide pools")
    }

    @Test("silence never moves on, and words said just before Next stay with their own question")
    func silence() async throws {
        let mouth = Mouth(onFinish: { mouth in
            // The last words are confirmed a moment after the microphone stops.
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.05) {
                mouth.say(.final("for one writer"))
                mouth.end(.finished)
            }
        })
        let idea = Idea(microphone: { mouth })
        idea.dictate(into: 0)
        mouth.say(.interim("for one"))
        try await until("the words") { idea.brief.answers[0].text == "for one" }
        try await Task.sleep(for: .milliseconds(300))
        #expect(idea.place == .capture(0) && idea.isListening)
        idea.next()
        #expect(idea.place == .capture(1) && !idea.isListening)
        try await until("the last words") { idea.listening == nil }
        #expect(idea.brief.answers.map(\.text) == ["for one writer", "", ""])
    }

    @Test("when the last words never come, the visible ones stay, the ending is flagged and late ones are dropped")
    func lateWords() async throws {
        let mouth = Mouth(onFinish: { _ in })
        let idea = Idea(microphone: { mouth })
        idea.dictate(into: 0)
        mouth.say(.interim("notes for writers who"))
        try await until("the words") { !idea.brief.answers[0].text.isEmpty }
        idea.type()
        try await until("the editor") { idea.typing != nil }
        #expect(idea.brief.answers[0].endingUnsure)
        #expect(idea.brief.answers[0].text == "notes for writers who")
        mouth.say(.final("something else entirely"))
        mouth.end(.finished)
        try await Task.sleep(for: .milliseconds(100))
        #expect(idea.brief.answers[0].text == "notes for writers who")
        idea.typed("Notes for writers.")
        #expect(!idea.brief.answers[0].endingUnsure)
    }

    @Test("a refused microphone opens the editor with every word still there, and says what to do")
    func denied() async throws {
        let mouth = Mouth()
        let idea = await answered(["Notes for writers.", "", ""], microphone: { mouth })
        idea.go(to: .capture(0))
        idea.dictate(into: 0)
        mouth.end(.failed(.microphoneDenied))
        try await until("the editor") { idea.typing?.question == 0 }
        #expect(idea.problem?.remedy == .microphone)
        #expect(idea.problem?.text.contains("type instead") == true)
        #expect(idea.brief.answers[0].text == "Notes for writers.")
    }

    @Test("a microphone that's unplugged stops the take and keeps the words, without opening the editor")
    func unplugged() async throws {
        let mouth = Mouth()
        let idea = Idea(microphone: { mouth })
        idea.dictate(into: 0)
        mouth.say(.final("Notes for writers"))
        mouth.end(.failed(.inputChanged))
        try await until("the take to end") { idea.listening == nil }
        #expect(idea.brief.answers[0].text == "Notes for writers")
        #expect(idea.typing == nil && idea.problem != nil)
    }

    @Test("leaving the app stops the microphone, and a permission question doesn't count as leaving")
    func leaving() async throws {
        let mouth = Mouth(isAllowed: false)
        let idea = Idea(microphone: { mouth })
        idea.toggleDictation()
        #expect(idea.listening?.phase == .starting)
        // The question takes the front, and answering it gives it back.
        idea.leaveFront()
        #expect(mouth.stopCount == 0 && idea.isListening)
        idea.returnToFront()
        mouth.open()
        try await until("the microphone") { idea.listening?.phase == .hearing }
        idea.leaveFront()
        #expect(mouth.stopCount == 1 && !idea.isListening)
    }

    @Test("a microphone that was still starting when they left goes off as it comes on")
    func leftWhileStarting() async throws {
        let mouth = Mouth(isAllowed: false), idea = Idea(microphone: { mouth })
        idea.toggleDictation()
        idea.leaveFront()
        mouth.open()
        try await until("the take to end") { idea.listening == nil }
        #expect(mouth.stopCount == 1 && idea.brief.answers[0].text.isEmpty)
    }

    /// A take whose last words come when the test says.
    private func finishing(_ mouths: Mouth...) async throws -> (idea: Idea, opened: () -> Int) {
        var left = mouths
        let idea = Idea(microphone: { left.removeFirst() })
        idea.toggleDictation()
        mouths[0].say(.interim("notes for"))
        try await until("the words") { idea.brief.answers[0].text == "notes for" }
        idea.toggleDictation()
        #expect(idea.listening?.phase == .finishing)
        return (idea, { mouths.count - left.count })
    }

    @Test("what's asked for while the last words are coming waits for them, and going somewhere else calls it off")
    func waiting() async throws {
        let first = Mouth(onFinish: { _ in }), second = Mouth()
        let (idea, opened) = try await finishing(first, second)
        idea.toggleDictation()
        #expect(opened() == 1, "the second take has to wait")
        idea.next()
        first.say(.final("Notes for writers."))
        first.end(.finished)
        try await until("the last words") { idea.listening == nil }
        try await Task.sleep(for: .milliseconds(60))
        #expect(opened() == 1 && idea.listening == nil && idea.place == .capture(1))
        #expect(idea.brief.answers.map(\.text) == ["Notes for writers.", "", ""])
    }

    @Test("pressing again while it waits calls it off, and so does closing the window")
    func calledOff() async throws {
        for leave in [{ $0.toggleDictation() }, { $0.suspend() }, { $0.close() }] as [@MainActor (Idea) -> Void] {
            let first = Mouth(onFinish: { _ in }), second = Mouth()
            let (idea, opened) = try await finishing(first, second)
            idea.type()
            leave(idea)
            first.end(.finished)
            try await until("the take to end") { idea.listening == nil }
            try await Task.sleep(for: .milliseconds(60))
            #expect(opened() == 1 && idea.typing == nil && idea.brief.answers[0].text == "notes for")
        }
    }

    @Test("a second take goes on after the first one's last words")
    func again() async throws {
        let first = Mouth(onFinish: { _ in }), second = Mouth()
        let (idea, _) = try await finishing(first, second)
        idea.toggleDictation()
        first.say(.final("Notes for writers."))
        first.end(.finished)
        try await until("the second take") { idea.listening?.phase == .hearing }
        second.say(.final("And for poets."))
        try await until("its words") { idea.brief.answers[0].text == "Notes for writers. And for poets." }
    }

    @Test("skipping a question leaves the last one's words to land")
    func skipWhileFinishing() async throws {
        let first = Mouth(onFinish: { _ in })
        let (idea, _) = try await finishing(first)
        idea.next()
        idea.skip()
        #expect(idea.place == .capture(2) && idea.brief.answers[1].skipped)
        first.say(.final("Notes for writers."))
        first.end(.finished)
        try await until("the last words") { idea.brief.answers[0].text == "Notes for writers." }
    }

    @Test("choosing a suggested answer turns the microphone off, and nothing said before it can change it")
    func choosing() async throws {
        let mouth = Mouth(onFinish: { _ in }), idea = await answered(microphone: { mouth })
        idea.isSent = true
        idea.round = Interview(questions: [Question(id: "scope-9", text: "How big is it?", options: ["Small", "Large"])])
        idea.go(to: .handoff)
        idea.go(to: .capture(0))
        idea.toggleDictation()
        mouth.say(.interim("something in betw"))
        try await until("the words") { idea.asked.answers[0].text == "something in betw" }
        idea.choose("Large", for: 0)
        #expect(idea.listening == nil && mouth.stopCount == 1)
        mouth.say(.final("something in between"))
        try await Task.sleep(for: .milliseconds(60))
        #expect(idea.asked.answers[0].text == "Large")
        idea.undo()
        #expect(idea.asked.answers[0].text == "something in betw")
    }

    @Test("words said after an undo go after what it left")
    func undoWhileListening() async throws {
        let mouth = Mouth(), idea = Idea(microphone: { mouth })
        for text in ["A map.", "A map of tide pools."] {
            idea.type(0)
            idea.typed(text)
            idea.endTyping()
        }
        idea.toggleDictation()
        try await until("the microphone") { idea.listening?.phase == .hearing }
        idea.undo()
        #expect(idea.brief.answers[0].text == "A map." && idea.isListening)
        mouth.say(.final("Of the harbour."))
        try await until("the words") { idea.brief.answers[0].text == "A map. Of the harbour." }
    }

    @Test("the keyboard shows where each pinned phrase was said, on the question it belongs to")
    func phrasesWhileCapturing() async throws {
        let idea = await answered()
        idea.go(to: .capture(1))
        let phrases = idea.brief.answers[1].phrases.sorted { $0.span.start < $1.span.start }
        for phrase in phrases + [phrases[0]] {
            let looks = idea.typing?.looks
            idea.selectNextPhrase()
            #expect(idea.typing?.question == 1 && idea.typing?.selecting == phrase.span)
            // The editor that's open goes to it, rather than a new one opening.
            if let looks { #expect(idea.typing?.looks == looks + 1) }
        }
    }

    @Test("each place is said aloud on arriving, and an ending that needs a look is too")
    func said() async throws {
        let mouth = Mouth(onFinish: { _ in }), idea = await answered(microphone: { mouth })
        var said: [String] = []
        idea.voiceOver = { text, _ in said.append(text) }
        idea.go(to: .capture(0))
        #expect(said.last == "Question 1 of 3. \(Role.idea.intake.text)")
        idea.go(to: .scene(.success))
        #expect(said.last?.hasPrefix("Scene 2 of 3, \(Role.success.title). ") == true)
        idea.go(to: .handoff)
        #expect(said.last == "Handoff. Send these answers?")
        idea.go(to: .capture(2))
        idea.toggleDictation()
        mouth.say(.interim("and never a"))
        try await until("the words") { idea.brief.answers[2].text.hasSuffix("never a") }
        idea.stopListening()
        mouth.end(.cutShort)
        try await until("the take to end") { idea.listening == nil }
        #expect(said.suffix(2).first == "Microphone off" && said.last?.contains("Check the ending") == true)
    }

    @Test("only words that may still change are shown as unsure: all of a person's, and the demo's latest two")
    func unsettled() async throws {
        let mouth = Mouth(), idea = Idea(microphone: { mouth })
        idea.type()
        idea.typed("A map.")
        idea.endTyping()
        idea.dictate(into: 0)
        mouth.say(.interim("of tide pools"))
        try await until("the words") { idea.brief.answers[0].text.hasSuffix("tide pools") }
        #expect(idea.unsettled.flatMap { idea.brief.answers[0].text.text(at: $0) }?.trimmed.lowercased() == "of tide pools")
        mouth.say(.final("of tide pools"))
        try await until("the confirmed words") { idea.unsettled == nil }

        let demo = Idea(isDemo: true, demoPace: .milliseconds(4))
        demo.playDemo()
        try await until("a few words") { demo.brief.answers[0].text.split(separator: " ").count > 3 }
        let words = demo.brief.answers[0].text.split(separator: " ")
        #expect(demo.unsettled.flatMap { demo.brief.answers[0].text.text(at: $0) } == words.suffix(2).joined(separator: " "))
        demo.suspend()
    }

    @Test("every pin points at its own words after an edit earlier in the answer")
    func pins() async throws {
        let idea = await answered()
        #expect(idea.brief.answers[1].phrases.contains { $0.label == "two weekends" })
        idea.type(1)
        idea.typed("Honestly? A marked phrase plays back twice. I’d give it two weekends.")
        idea.endTyping()
        await idea.pinsSettled()
        let answer = idea.brief.answers[1]
        #expect(!answer.phrases.isEmpty)
        for phrase in answer.phrases { #expect(answer.text.text(at: phrase.span) == phrase.label) }
    }

    @Test("half a word is never pinned while it's being said")
    func halfWords() async throws {
        let mouth = Mouth()
        let idea = Idea(microphone: { mouth })
        idea.dictate(into: 0)
        mouth.say(.interim("a trail jour"))
        try await until("the words") { !idea.brief.answers[0].text.isEmpty }
        await idea.pinsSettled()
        #expect(!idea.brief.answers[0].phrases.contains { $0.label.contains("jour") })
        mouth.say(.final("A trail journal for solo hikers."))
        try await until("the pins") { idea.brief.answers[0].phrases.contains { $0.label == "trail journal" } }
    }

    @Test("half a word is never pinned while it's being typed, until they stop for a moment or finish")
    func halfTyped() async throws {
        func pins(_ idea: Idea) async -> [String] {
            await idea.pinsSettled()
            return idea.brief.answers[0].phrases.map(\.label)
        }
        let idea = Idea(typingPause: .seconds(60), microphone: { Mouth() })
        idea.type(0)
        idea.typed("A trail jour")
        #expect(await pins(idea) == ["trail"])
        idea.typed("A trail journal for solo hik")
        #expect(await pins(idea) == ["trail journal", "solo"])
        idea.typed("A trail journal for solo hikers")
        #expect(await pins(idea) == ["trail journal", "solo"])
        idea.endTyping()
        #expect(await pins(idea) == ["trail journal", "solo hikers"])

        let slow = Idea(typingPause: .milliseconds(1), microphone: { Mouth() })
        slow.type(0)
        slow.typed("Pizza")
        try await until("the pin") { slow.brief.answers[0].phrases.map(\.label) == ["Pizza"] }
        #expect(slow.typing != nil)
    }

    @Test("a pin goes once the words around it take it back, and an undo brings it with them")
    func takenBack() async {
        let idea = await answered(["A notes app with ads.", "It works.", "No accounts."])
        #expect(idea.brief.answers[0].phrases.map(\.label) == ["notes app", "ads"])
        idea.type(0)
        idea.typed("A notes app without ads.")
        await idea.pinsSettled()
        #expect(idea.brief.answers[0].phrases.map(\.label) == ["notes app"])
        idea.endTyping()
        idea.undo()
        await idea.pinsSettled()
        #expect(idea.brief.answers[0].phrases.map(\.label) == ["notes app", "ads"])
    }

    @Test("a skipped question is left out only once it's skipped, and undoing the skip brings its words back")
    func skipping() async throws {
        let idea = await answered(["Notes for writers.", "Half a thought", ""])
        #expect(idea.outgoing == .waiting([2]))
        idea.go(to: .capture(2))
        idea.skip()
        #expect(idea.place == .scene(.idea))
        #expect(idea.outgoing == .ready(["intake-1": "Notes for writers.", "intake-2": "Half a thought"]))
        idea.go(to: .capture(1))
        idea.skip()
        #expect(idea.outgoing == .ready(["intake-1": "Notes for writers."]))
        await idea.pinsSettled()
        #expect(idea.stories[1].heading == .question(Role.success.intake.text))
        idea.undo()
        #expect(idea.brief.answers[1].text == "Half a thought")
    }

    @Test("the demo speaks its three answers, pauses partway and carries on, and never opens a microphone")
    func demo() async throws {
        let prompter = Prompter()
        let idea = Idea(isDemo: true, demoCue: { await prompter.cue() }, microphone: { Issue.record("the demo opened a microphone"); return Mouth() })
        let sixWords = Demo.answers[0].split(separator: " ").prefix(6).joined(separator: " ")
        idea.playDemo()
        prompter.allow(6)
        try await until("six words") { idea.brief.answers[0].text == sixWords }
        // The seventh word waits for the test, so the pause always lands partway.
        idea.toggleDictation()
        prompter.flow()
        try await until("the pause") { idea.listening == nil }
        let partway = idea.brief.answers[0].text
        #expect(partway == sixWords && Demo.answers[0].hasPrefix(partway) && partway != Demo.answers[0])
        for index in 0..<3 {
            if index == 0 { idea.playDemo() } else { idea.next() }
            try await until("answer \(index + 1)") { idea.isDemoLineDone }
        }
        await idea.pinsSettled()
        #expect(idea.brief.answers.map(\.text) == Demo.answers)
        #expect(idea.brief.answers[0].phrases.map(\.label) == ["trail journal", "solo hikers", "voice notes"])
    }
}

@MainActor @Suite("Correcting in a scene")
struct CorrectingInAScene {
    private func select(_ words: String, of idea: Idea, in index: Int = 1) throws {
        let text = idea.brief.answers[index].text
        idea.select(text.span(try #require(text.range(of: words))), in: index)
    }

    @Test("speaking a replacement changes those words, and not a character of anything else")
    func spoken() async throws {
        let mouth = Mouth()
        let idea = await answered(microphone: { mouth })
        let before = idea.brief.answers.map(\.text)
        idea.go(to: .scene(.success))
        try select("two weekends", of: idea)
        idea.correct()
        try await until("the microphone") { idea.listening?.phase == .hearing }
        #expect(idea.correcting?.phase == .listening && idea.correcting?.canBeUsed == false)
        // A recognizer hears a sentence of its own. The passage isn't one.
        mouth.say(.final("Two Saturdays."))
        try await until("the words") { idea.correcting?.correction.proposed == "two Saturdays" }
        idea.stopListening()
        try await until("the review") { idea.correcting?.phase == .reviewing }
        #expect(idea.brief.answers.map(\.text) == before)
        #expect(idea.brief.sentence(with: try #require(idea.correcting?.correction)) == "I’d give it two Saturdays.")
        idea.useCorrection()
        await idea.pinsSettled()

        #expect(idea.brief.answers[1].text == before[1].replacingOccurrences(of: "two weekends", with: "two Saturdays"))
        #expect([idea.brief.answers[0].text, idea.brief.answers[2].text] == [before[0], before[2]])
        #expect(idea.outgoing == .ready(["intake-1": before[0], "intake-2": "A marked phrase plays back twice. I’d give it two Saturdays.", "intake-3": before[2]]))
        #expect(idea.brief.answers[1].phrases.contains { $0.label == "two Saturdays" })
        #expect(idea.notice?.canUndo == true)
        idea.undo()
        #expect(idea.brief.answers.map(\.text) == before)
    }

    @Test("Cancel leaves everything as it was, and words that arrive after it change nothing")
    func canceled() async throws {
        let mouth = Mouth(onFinish: { _ in })
        let idea = await answered(microphone: { mouth })
        let before = idea.brief
        idea.go(to: .scene(.success))
        try select("two weekends", of: idea)
        idea.correct()
        try await until("the microphone") { idea.listening?.phase == .hearing }
        mouth.say(.interim("two Satur"))
        try await until("the words") { idea.correcting?.correction.proposed == "two Satur" }
        idea.cancelCorrection()
        mouth.say(.final("two Saturdays"))
        mouth.end(.finished)
        try await Task.sleep(for: .milliseconds(60))
        #expect(idea.brief == before)
        #expect(idea.correcting == nil && idea.listening == nil && idea.undoName == before.undoName)
    }

    @Test("a passage that changed underneath has to be selected again")
    func stale() async throws {
        let mouth = Mouth()
        let idea = await answered(microphone: { mouth })
        idea.go(to: .scene(.success))
        try select("two weekends", of: idea)
        idea.correct()
        try await until("the microphone") { idea.listening?.phase == .hearing }
        idea.brief.write("Something else now.", to: 1)
        mouth.say(.final("two Saturdays"))
        try await until("the refusal") { idea.correcting?.isStale == true }
        #expect(idea.correcting?.canBeUsed == false && idea.correcting?.problem?.contains("Select it again") == true)
        idea.useCorrection()
        #expect(idea.brief.answers[1].text == "Something else now.")
        #expect(idea.selection == nil)
    }

    @Test("a correction left half made waits in its scene, unless nothing was changed or its passage has gone")
    func left() async throws {
        let idea = await answered(microphone: { Issue.record("the microphone was opened"); return Mouth() }), before = idea.brief
        idea.go(to: .scene(.boundaries))
        idea.correct()
        idea.typedCorrection("Never post a recording. Never share a practice log.")
        idea.openMap()
        #expect(idea.correcting == nil && idea.brief == before)
        idea.go(to: .scene(.idea))
        #expect(idea.correcting == nil)
        idea.correct()
        idea.go(to: .scene(.boundaries))
        #expect(idea.correcting?.correction.proposed == "Never post a recording. Never share a practice log.")
        idea.go(to: .scene(.idea))
        #expect(idea.correcting == nil, "nothing was changed in this one")

        idea.type(2)
        idea.typed("Never post anything.")
        idea.endTyping()
        idea.go(to: .scene(.boundaries))
        #expect(idea.correcting == nil)
    }

    @Test("the last words said for an answer land before a passage of it is corrected")
    func correctWhileFinishing() async throws {
        let mouth = Mouth(onFinish: { _ in }), idea = await answered(microphone: { mouth })
        idea.go(to: .capture(2))
        idea.toggleDictation()
        mouth.say(.interim("or shar"))
        try await until("the words") { idea.brief.answers[2].text.hasSuffix("or shar") }
        idea.go(to: .scene(.boundaries))
        idea.correct()
        #expect(idea.correcting == nil)
        mouth.say(.final("or share a log."))
        mouth.end(.finished)
        try await until("the correction") { idea.correcting != nil }
        #expect(idea.correcting?.correction.original == "Never post a recording without asking. or share a log.")
    }

    @Test("a spoken correction is read back once it's ready to look over")
    func readBack() async throws {
        let mouth = Mouth(), idea = await answered(microphone: { mouth })
        var said: [String] = []
        idea.voiceOver = { text, _ in said.append(text) }
        idea.go(to: .scene(.success))
        try select("two weekends", of: idea)
        idea.correct()
        mouth.say(.final("Two Saturdays."))
        try await until("the words") { idea.correcting?.correction.proposed == "two Saturdays" }
        idea.stopListening()
        try await until("the review") { idea.correcting?.phase == .reviewing }
        #expect(said.last == "“two weekends” becomes “two Saturdays”")
    }

    @Test("with nothing selected the whole answer opens for typing, with a preview before it's used")
    func whole() async throws {
        let idea = await answered(microphone: { Issue.record("the microphone was opened"); return Mouth() })
        idea.go(to: .scene(.boundaries))
        idea.correct()
        #expect(idea.correcting?.phase == .typing && idea.correcting?.correction.isWhole == true)
        idea.typedCorrection("")
        #expect(idea.correcting?.canBeUsed == false)
        idea.typedCorrection("Never post a recording. Never share a practice log.")
        idea.reviewCorrection()
        #expect(idea.brief.answers[2].text == "Never post a recording without asking.")
        idea.useCorrection()
        #expect(idea.brief.answers[2].text == "Never post a recording. Never share a practice log.")
    }

    @Test("what the map opens on stays there, and what someone chose on it goes with them")
    func suggested() async throws {
        let idea = await answered()
        func chosen() -> String? { idea.selection.flatMap { idea.brief.answers[$0.question].text.text(at: $0.span) } }
        idea.openMap()
        #expect(chosen() == "two weekends")
        idea.go(to: .scene(.success))
        #expect(chosen() == nil)
        idea.openMap()
        try select("two weekends", of: idea)
        idea.go(to: .scene(.success))
        #expect(chosen() == "two weekends")
    }

    @Test("the keyboard reaches every pinned phrase in reading order, and wraps around")
    func phrases() async throws {
        let idea = await answered()
        idea.go(to: .scene(.success))
        let phrases = idea.brief.answers[1].phrases.sorted { $0.span.start < $1.span.start }
        #expect(phrases.count >= 2)
        for phrase in phrases + [phrases[0]] {
            idea.selectNextPhrase()
            #expect(idea.selection?.span == phrase.span)
        }
        idea.selectNextPhrase(-1)
        #expect(idea.selection?.span == phrases.last?.span)
    }
}
