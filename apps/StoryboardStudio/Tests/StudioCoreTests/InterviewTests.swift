import Foundation
import Testing
@testable import StudioCore

/// The Trail Journal as three written answers with their pins, as the app would hold them.
func trailJournal() -> Interview {
    var interview = Interview()
    for role in Role.allCases {
        let text = Demo.answers[role.rawValue]
        interview.write(text, to: role.rawValue)
        interview.pin(Demo.phrases(in: text, role: role, keeping: []), to: role.rawValue, revision: interview.answers[role.rawValue].revision)
    }
    return interview
}

func span(_ words: String, in text: String) throws -> Span {
    text.span(try #require(text.range(of: words)))
}

@Suite("Correcting an answer")
struct Correcting {
    @Test("changes only the selected words, and every other character of all three answers stays")
    func exactSpan() throws {
        var interview = trailJournal()
        let before = interview
        var correction = try #require(interview.correction(of: 1, at: try span("two weekends", in: Demo.answers[1])))
        correction.proposed = "two Saturdays"
        #expect(interview.sentence(with: correction) == "I’d give it two Saturdays.")
        try interview.apply(correction)
        #expect(interview.answers[1].text == "It works if I can find my way back to a note with my phone in my pocket. I’d give it two Saturdays.")
        #expect(interview.answers[0] == before.answers[0])
        #expect(interview.answers[2] == before.answers[2])
        #expect(interview.outgoing == .ready(["intake-1": Demo.answers[0], "intake-2": interview.answers[1].text, "intake-3": Demo.answers[2]]))
    }

    @Test("carries the pin's place to the new words, and leaves the others where they were")
    func pinsFollow() throws {
        var interview = trailJournal()
        let before = interview.answers[1].phrases
        var correction = try #require(interview.correction(of: 1, at: try span("two weekends", in: Demo.answers[1])))
        correction.proposed = "two Saturdays"
        try interview.apply(correction)
        let after = interview.answers[1]
        #expect(after.phrases.map(\.label) == ["find my way back", "two Saturdays", "phone in my pocket"])
        #expect(after.phrases.map(\.slot) == before.map(\.slot))
        for phrase in after.phrases { #expect(after.text.text(at: phrase.span) == phrase.label) }
    }

    @Test("never replaces the same words somewhere else")
    func noGlobalReplacement() throws {
        var interview = Interview()
        interview.write("Two weekends to build it, then two weekends to test it.", to: 1)
        let text = interview.answers[1].text
        let second = text.span(try #require(text.range(of: "two weekends")))
        var correction = try #require(interview.correction(of: 1, at: second))
        correction.proposed = "a day"
        try interview.apply(correction)
        #expect(interview.answers[1].text == "Two weekends to build it, then a day to test it.")
    }

    @Test("is refused once the answer changed after the passage was selected")
    func stale() throws {
        var interview = trailJournal()
        var correction = try #require(interview.correction(of: 1, at: try span("two weekends", in: Demo.answers[1])))
        correction.proposed = "two Saturdays"
        interview.write(Demo.answers[1] + " Maybe.", to: 1)
        #expect(!interview.stands(correction))
        #expect(throws: CorrectionProblem.stale) { try interview.apply(correction) }
        #expect(interview.answers[1].text == Demo.answers[1] + " Maybe.")
    }

    @Test("can't empty an answer")
    func empty() throws {
        var interview = trailJournal()
        var correction = try #require(interview.correction(of: 2, at: nil))
        #expect(correction.isWhole)
        correction.proposed = " … "
        #expect(throws: CorrectionProblem.empty) { try interview.apply(correction) }
        #expect(interview.answers[2].text == Demo.answers[2])
    }

    @Test("won't cut an emoji or an accent in half")
    func characters() {
        var interview = Interview()
        interview.write("A map 🗺️ for cafés.", to: 0)
        #expect(interview.correction(of: 0, at: Span(7, 1)) == nil)
        #expect("cafe\u{301}s".text(at: Span(3, 1)) == nil)
        #expect("cafe\u{301}s".text(at: Span(3, 2)) == "e\u{301}")
    }
}

@Suite("Undoing")
struct Undoing {
    @Test("puts a correction back word for word, with its pins")
    func correction() throws {
        var interview = trailJournal()
        let before = interview.answers[1]
        var correction = try #require(interview.correction(of: 1, at: try span("two weekends", in: Demo.answers[1])))
        correction.proposed = "two Saturdays"
        try interview.apply(correction)
        #expect(interview.undoName == "Correction")
        let undone = interview.undo()
        #expect(undone == 1)
        #expect(interview.answers[1].text == before.text)
        #expect(interview.answers[1].phrases == before.phrases)
        #expect(interview.undoName == nil)
    }

    @Test("goes back through several changes to the same answer")
    func several() throws {
        var interview = trailJournal()
        for (old, new) in [("two weekends", "two Saturdays"), ("two Saturdays", "one day")] {
            var correction = try #require(interview.correction(of: 1, at: try span(old, in: interview.answers[1].text)))
            correction.proposed = new
            try interview.apply(correction)
        }
        interview.undo()
        #expect(interview.answers[1].text.hasSuffix("two Saturdays."))
        interview.undo()
        #expect(interview.answers[1].text == Demo.answers[1])
    }

    @Test("isn't offered when the answer has moved on since")
    func newerWords() throws {
        var interview = trailJournal()
        var correction = try #require(interview.correction(of: 1, at: try span("two weekends", in: Demo.answers[1])))
        correction.proposed = "two Saturdays"
        try interview.apply(correction)
        interview.write(interview.answers[1].text + " Then stop.", to: 1)
        #expect(interview.undoName == nil)
        let undone = interview.undo()
        #expect(undone == nil)
        #expect(interview.answers[1].text.hasSuffix("Then stop."))
    }

    @Test("a late result for the undone text finds a newer revision")
    func revisionMovesOn() throws {
        var interview = trailJournal()
        interview.skip(0)
        let skipped = interview.answers[0].revision
        interview.undo()
        #expect(interview.answers[0].text == Demo.answers[0])
        #expect(interview.answers[0].revision > skipped)
        let landed = interview.pin([], to: 0, revision: skipped)
        #expect(!landed)
        #expect(interview.answers[0].phrases.count == 3)
    }
}

@Suite("What goes to the planner")
struct Sending {
    @Test("a question is left out only when it was skipped")
    func skipping() {
        var interview = Interview()
        interview.write("Notes for one writer.", to: 0)
        interview.write("A day.", to: 1)
        #expect(interview.outgoing == .waiting([2]))
        interview.skip(2)
        #expect(interview.outgoing == .ready(["intake-1": "Notes for one writer.", "intake-2": "A day."]))
        interview.write("No ads.", to: 2)
        #expect(!interview.answers[2].skipped)
    }

    @Test("an answer with no letter or digit isn't one")
    func wordless() {
        var interview = Interview()
        interview.write("…", to: 0)
        interview.skip(1)
        interview.skip(2)
        #expect(interview.outgoing == .waiting([0]))
        interview.skip(0)
        #expect(interview.outgoing == .nothingSaid)
    }

    @Test("the planner's questions keep the answers under the same ids, and drop none onto another")
    func adopting() {
        var interview = Interview()
        interview.write("Notes.", to: 0)
        interview.write("Never.", to: 2)
        interview.adopt([Question(id: "intake-3", text: "What must it never do?"), Question(id: "done-4", text: "What's the first sign?")])
        #expect(interview.answers.map(\.text) == ["Never.", ""])
    }
}

@Suite("Pins while the words change")
struct Pinning {
    @Test("keep their words when text is added or removed before them")
    func shifting() {
        var interview = trailJournal()
        interview.write("Well. " + Demo.answers[0], to: 0)
        let answer = interview.answers[0]
        #expect(answer.phrases.map(\.label) == ["trail journal", "solo hikers", "voice notes"])
        for phrase in answer.phrases { #expect(answer.text.text(at: phrase.span) == phrase.label) }
    }

    @Test("go when their own words are edited")
    func dropped() {
        var interview = trailJournal()
        interview.write(Demo.answers[0].replacingOccurrences(of: "solo hikers", with: "solo runners"), to: 0)
        #expect(interview.answers[0].phrases.map(\.label) == ["trail journal", "voice notes"])
    }

    @Test("found for an older version of the text are ignored")
    func late() {
        var interview = trailJournal()
        let old = interview.answers[0]
        interview.write("Something else entirely.", to: 0)
        let landed = interview.pin(old.phrases, to: 0, revision: old.revision)
        #expect(!landed)
        #expect(interview.answers[0].phrases.isEmpty)
    }
}

@Suite("A take")
struct Taking {
    @Test("replaces its interim words until they're final, and adds to what was typed")
    func hearing() {
        var take = Take(id: 1, question: 0, into: "A journal.")
        take.hear(.interim("you leaf"))
        #expect(take.text == "A journal. you leaf")
        #expect(take.text.text(at: take.interimSpan!) == "you leaf")
        take.hear(.interim("You leave voice"))
        take.hear(.final("You leave voice notes."))
        #expect(take.text == "A journal. You leave voice notes.")
        #expect(take.interimSpan == nil)
        take.hear(.interim("Then"))
        #expect(take.spoken == "You leave voice notes. Then")
    }

    @Test("joins without doubling spaces or parting punctuation")
    func joining() {
        var take = Take(id: 1, question: 0, into: "One ")
        take.hear(.final(" two"))
        take.hear(.final(", three"))
        take.hear(.final("."))
        #expect(take.text == "One two, three.")
    }
}

@Suite("Words for a passage")
struct WordsForAPassage {
    private func correction(of text: String, _ words: String, to proposed: String = "") -> Correction {
        var interview = Interview()
        interview.write(text, to: 0)
        var correction = interview.correction(of: 0, at: text.range(of: words).map(text.span))!
        correction.proposed = proposed
        return correction
    }

    @Test("spoken words lose the sentence a recognizer makes of them")
    func fitting() {
        let time = correction(of: "I’d give it two weekends.", "two weekends")
        #expect(time.fitting("Two Saturdays.") == "two Saturdays")
        #expect(time.fitting("Tuesday evenings.") == "Tuesday evenings")
        #expect(time.fitting("  ") == "two weekends")
        #expect(correction(of: "Priya reads it first.", "Priya").fitting("Omar.") == "Omar")
        #expect(correction(of: "It ends here.", "ends here.").fitting("Stops now.") == "stops now.")
    }

    @Test("a whole answer shows only what changes, in whole words")
    func change() {
        let text = "I’d give it two weekends, no more."
        let some = correction(of: text, text, to: "I’d give it two weeks, no more.").change
        #expect(some == .init(before: "I’d give it two ", removed: "weekends,", added: "weeks,", after: " no more."))
        let more = correction(of: "One line.", "One line.", to: "One line. And another.").change
        #expect(more.before + more.added + more.after == "One line. And another.")
        let none = correction(of: "Same.", "Same.", to: "Same.").change
        #expect(none.before + none.added + none.after == "Same.")
    }
}
