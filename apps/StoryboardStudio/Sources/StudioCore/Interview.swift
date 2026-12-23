import Foundation

/// One question's answer, kept here until the person sends the round.
public struct Answer: Equatable, Sendable {
    public fileprivate(set) var text = ""
    /// Counts every change to the text, so whatever was worked out from an older version can be told apart.
    public fileprivate(set) var revision = 0
    public fileprivate(set) var phrases: [Phrase] = []
    public fileprivate(set) var skipped = false
    /// The last take ended before its final words were confirmed.
    public var endingUnsure = false

    public var isAnswered: Bool { text.saysSomething }
    public var isSettled: Bool { isAnswered || skipped }

    public func phrase(at slot: Int) -> Phrase? { phrases.first { $0.slot == slot } }
}

/// A proposed replacement for one exact passage, or for a whole answer.
public struct Correction: Equatable, Sendable {
    public let question: Int
    /// The answer's revision when the passage was selected. Applying to any other one is refused.
    public let revision: Int
    public let span: Span
    public let original: String
    public var proposed: String

    public var isWhole: Bool
    /// Whether applying it would change anything.
    public var changesSomething: Bool { proposed != original && !proposed.trimmed.isEmpty }
}

public enum CorrectionProblem: Error, Equatable {
    /// The passage isn't what it was when it was selected.
    case stale
    /// It would leave the answer with nothing in it.
    case empty
}

/// What the planner would be sent, or why nothing can be sent yet.
public enum Outgoing: Equatable, Sendable {
    case ready([String: String])
    /// Questions neither answered nor skipped.
    case waiting([Int])
    /// Everything was skipped, and the planner needs one real answer.
    case nothingSaid
}

/// The round being answered: its questions, what's been said, and what can be undone.
///
/// Every change to an answer goes through here, so a phrase never points at words that moved and a
/// correction can only touch the passage it was made for.
public struct Interview: Equatable, Sendable {
    public private(set) var questions: [Question]
    public private(set) var answers: [Answer]
    private var undos: [Undo] = []

    /// How an answer was before a change, and the revision the change left it at.
    private struct Undo: Equatable, Sendable {
        let question: Int
        let before: Answer
        let after: Int
        let name: String
    }

    public init(questions: [Question] = Role.intakeQuestions) {
        self.questions = questions
        answers = questions.map { _ in Answer() }
    }

    /// Whether anything was said or skipped that leaving would lose.
    public var hasContent: Bool { answers.contains { !$0.text.trimmed.isEmpty || $0.skipped } }

    /// Takes the planner's own questions. Answers follow their question's id, so none is attached to a different question.
    public mutating func adopt(_ asked: [Question]) {
        let kept = Dictionary(zip(questions.map(\.id), answers), uniquingKeysWith: { first, _ in first })
        questions = asked
        answers = asked.map { kept[$0.id] ?? Answer() }
        undos = []
    }

    // MARK: Writing

    /// Sets the whole text, as typing and dictation do. Phrases outside the change keep their words and place.
    public mutating func write(_ text: String, to question: Int) {
        guard answers.indices.contains(question), answers[question].text != text else { return }
        let edit = Edit.between(answers[question].text, text)
        answers[question].phrases = answers[question].phrases.compactMap { $0.carried(by: edit) }
        answers[question].text = text
        answers[question].revision += 1
        answers[question].skipped = false
        answers[question].endingUnsure = false
    }

    /// Takes phrases found off the main thread, unless the text has changed since they were looked for.
    @discardableResult
    public mutating func pin(_ phrases: [Phrase], to question: Int, revision: Int) -> Bool {
        guard answers.indices.contains(question), answers[question].revision == revision else { return false }
        answers[question].phrases = Array(phrases.prefix(3))
        return true
    }

    public mutating func flagEnding(of question: Int) {
        if answers.indices.contains(question) { answers[question].endingUnsure = true }
    }

    // MARK: Correcting

    /// Starts a correction of the passage at `span`, or of the whole answer when nothing is selected.
    public func correction(of question: Int, at span: Span?) -> Correction? {
        guard answers.indices.contains(question) else { return nil }
        let answer = answers[question]
        let whole = Span(0, answer.text.utf16.count)
        let passage = span.flatMap { $0.length > 0 ? $0 : nil } ?? whole
        guard let original = answer.text.text(at: passage), !original.isEmpty else { return nil }
        return Correction(question: question, revision: answer.revision, span: passage, original: original, proposed: original, isWhole: passage == whole)
    }

    /// Whether the passage a correction was made for is still there, word for word.
    public func stands(_ correction: Correction) -> Bool {
        guard answers.indices.contains(correction.question) else { return false }
        let answer = answers[correction.question]
        return answer.revision == correction.revision && answer.text.text(at: correction.span) == correction.original
    }

    /// Replaces that one passage and leaves every other character of every answer as it was.
    public mutating func apply(_ correction: Correction) throws(CorrectionProblem) {
        guard stands(correction),
              let text = answers[correction.question].text.replacing(correction.span, with: correction.proposed) else { throw .stale }
        guard text.saysSomething else { throw .empty }
        let before = answers[correction.question]
        let edit = Edit(old: correction.span, length: correction.proposed.utf16.count)
        var after = before
        after.text = text
        after.revision += 1
        after.endingUnsure = false
        after.phrases = before.phrases.compactMap { phrase in
            if let moved = phrase.carried(by: edit) { return moved }
            // A pin on exactly these words now says the new ones, in the same place.
            guard phrase.span == correction.span, phrase.kind != .limit else { return nil }
            var said = phrase
            said.span = Span(correction.span.start, edit.length)
            said.label = correction.proposed
            return said
        }
        answers[correction.question] = after
        undos.append(Undo(question: correction.question, before: before, after: after.revision, name: "Correction"))
    }

    /// The sentence the correction would leave, for the preview.
    public func sentence(with correction: Correction) -> String {
        guard stands(correction), let text = answers[correction.question].text.replacing(correction.span, with: correction.proposed) else { return "" }
        return Sentences.around(Span(correction.span.start, correction.proposed.utf16.count), in: text)
    }

    // MARK: Skipping and undoing

    /// Leaves the question out of what's sent. Only an explicit skip does.
    public mutating func skip(_ question: Int) {
        guard answers.indices.contains(question), !answers[question].skipped else { return }
        let before = answers[question]
        answers[question] = Answer()
        answers[question].revision = before.revision + 1
        answers[question].skipped = true
        undos.append(Undo(question: question, before: before, after: answers[question].revision, name: "Skip"))
    }

    /// Remembers how an answer was before an editing session, so the whole session undoes at once.
    public mutating func recordEdit(of question: Int, from before: Answer) {
        guard answers.indices.contains(question), answers[question].text != before.text || answers[question].skipped != before.skipped else { return }
        undos.append(Undo(question: question, before: before, after: answers[question].revision, name: "Edit"))
    }

    /// What Undo would take back, or nil when the answer has changed since, so undoing would lose something newer.
    public var undoName: String? {
        guard let last = undos.last, answers[last.question].revision == last.after else { return nil }
        return last.name
    }

    /// Puts the last change back exactly as it was, and gives the question it was in.
    @discardableResult
    public mutating func undo() -> Int? {
        guard undoName != nil, let last = undos.popLast() else { return nil }
        // The revision still moves forward, so a late result for the undone text can't land here.
        let revision = answers[last.question].revision + 1
        answers[last.question] = last.before
        answers[last.question].revision = revision
        if let deeper = undos.lastIndex(where: { $0.question == last.question }), undos[deeper].after == last.before.revision {
            let older = undos[deeper]
            undos[deeper] = Undo(question: older.question, before: older.before, after: revision, name: older.name)
        }
        return last.question
    }

    // MARK: Sending

    /// The answers keyed by their questions' ids, leaving out only what was explicitly skipped.
    public var outgoing: Outgoing {
        let waiting = answers.indices.filter { !answers[$0].isSettled }
        guard waiting.isEmpty else { return .waiting(waiting) }
        let said = zip(questions, answers).filter { $1.isAnswered }.map { ($0.id, $1.text.trimmed) }
        return said.isEmpty ? .nothingSaid : .ready(Dictionary(uniqueKeysWithValues: said))
    }
}

extension Correction {
    /// Spoken words as they'd sit in the sentence. A recognizer hears a passage as a sentence of its
    /// own, so it opens with a capital and closes with a full stop that the passage never had.
    public func fitting(_ spoken: String) -> String {
        var words = spoken.trimmed
        guard !words.isEmpty, !isWhole else { return words.isEmpty ? original : words }
        let closers: Set<Character> = [".", "!", "?", ",", ";", ":", "…"]
        if let last = original.last, !closers.contains(last) {
            while let end = words.last, closers.contains(end) { words.removeLast() }
        }
        if let opening = original.first, opening.isLowercase, let first = words.first, first.isUppercase, Words.opensOnlyWithCapital(words) {
            words = first.lowercased() + words.dropFirst()
        }
        return words.isEmpty ? original : words
    }
}

extension Correction {
    /// The one stretch that changes, in whole words, with what stays on either side of it.
    public struct Change: Equatable, Sendable {
        public let before: String, removed: String, added: String, after: String
    }

    public var change: Change {
        let edit = Edit.between(original, proposed), units = Array(original.utf16), new = Array(proposed.utf16)
        var start = edit.old.start, end = edit.old.end
        // Half a word struck through can't be read, so the change grows to the spaces around it.
        func isGap(_ unit: UInt16) -> Bool { unit == 32 || unit == 10 }
        while start > 0, !isGap(units[start - 1]) { start -= 1 }
        while end < units.count, !isGap(units[end]) { end += 1 }
        let tail = units.count - end
        func words(_ part: ArraySlice<UInt16>) -> String { String(decoding: part, as: UTF16.self) }
        return Change(before: words(units[..<start]), removed: words(units[start..<end]), added: words(new[start..<max(start, new.count - tail)]), after: words(units[end...]))
    }
}
