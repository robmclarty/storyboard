import Foundation

/// What one frame of the brief shows, read from the answer and nothing else.
///
/// It's presentation only. Nothing here is sent to the planner or becomes a requirement.
public struct Story: Equatable, Sendable {
    public enum Heading: Equatable, Sendable {
        /// Written for the demo.
        case authored(String)
        /// The person's own words.
        case quote(String)
        /// The question itself, when the answer gives nothing short enough to quote.
        case question(String)

        public var text: String {
            switch self {
            case .authored(let text), .quote(let text), .question(let text): text
            }
        }
    }

    public enum Figure: Equatable, Sendable { case hiker, person, none }

    public let role: Role
    public let heading: Heading
    /// Whether its question has an answer. Without one there are no barriers, and an answer can also say there are none.
    public let isAnswered: Bool
    public let setting: Vocabulary.Setting
    public let figure: Figure
    /// The one object the three scenes share, or nil when the answers don't name one.
    public let object: Vocabulary.Motif?
    /// What the last scene strikes out, two at most.
    public let barriers: [Vocabulary.Barrier]

    /// Reads all three frames together, so the object stays the same from the first to the last.
    public static func read(_ interview: Interview, isDemo: Bool = false) -> [Story] {
        let texts = Role.allCases.map { role in interview.questions.firstIndex { $0.role == role }.map { interview.answers[$0] } ?? Answer() }
        if isDemo {
            return Role.allCases.map { role in
                Story(
                    role: role, heading: Demo.isUnchanged(texts[role.rawValue].text, role) ? .authored(Demo.headings[role.rawValue]) : heading(texts[role.rawValue], Words(texts[role.rawValue].text), role, question: role.intake.text),
                    isAnswered: texts[role.rawValue].isAnswered, setting: .trail, figure: .hiker, object: Vocabulary.Motif(word: "voice notes", symbol: "waveform"),
                    barriers: [Vocabulary.Barrier(symbol: "bell.slash.fill", needsStroke: false)]
                )
            }
        }
        let words = texts.map { Words($0.text) }
        let setting = Vocabulary.setting(in: words[0].tokens + words[1].tokens)
        // Only the idea names the object. A picture found in the limits would show what was forbidden.
        let object = Vocabulary.motif(in: words[0])
        let figure: Figure = if !texts[0].phrases.contains(where: { $0.kind == .person }) { .none } else if setting == .trail { .hiker } else { .person }
        return Role.allCases.map { role in
            let answer = texts[role.rawValue]
            let question = interview.questions.first { $0.role == role }?.text ?? role.intake.text
            return Story(
                role: role, heading: heading(answer, words[role.rawValue], role, question: question), isAnswered: answer.isAnswered, setting: setting, figure: figure, object: object,
                barriers: role == .boundaries && answer.isAnswered ? barriers(in: words[role.rawValue]) : []
            )
        }
    }

    /// A short sentence of theirs, or the phrase that says the most, or the question.
    private static func heading(_ answer: Answer, _ words: Words, _ role: Role, question: String) -> Heading {
        guard answer.isAnswered else { return .question(question) }
        let first = Sentences.around(Span(0, min(1, answer.text.utf16.count)), in: answer.text)
        // No longer than the longest question, which is set as a title too.
        if first.count <= 64, first.count >= 4, saysItself(first, words, role) { return .quote(first.capitalizedFirst) }
        let wanted: Phrase.Kind = switch role {
        case .idea: .subject
        case .success: .outcome
        case .boundaries: .limit
        }
        // A label with something left out would make a title that says something else.
        let phrase = answer.phrases.first { $0.kind == wanted && $0.label.count <= 40 && $0.label.contains(" ") && !$0.label.contains("…") }
        return phrase.map { .quote($0.label.capitalizedFirst) } ?? .question(question)
    }

    /// Whether an answer's first sentence means what it says without its question or what comes after it.
    private static func saysItself(_ first: String, _ words: Words, _ role: Role) -> Bool {
        let end = words.tokens.firstIndex { $0.span.end > first.utf16.count } ?? words.tokens.count, said = words.tokens[..<end]
        return switch role {
        case .idea: !Words.saysWhatItIsnt(said)
        // "Right now it takes all Sunday" isn't what success would look like.
        case .success: !said.contains(where: \.isUnwanted)
        // "Share my location", from someone asked what it must never do, reads as a wish. "Never share it. Except with my friends" is one limit.
        case .boundaries: words.isNothing || !Words.isBare(said) && !words.isTakenBack(at: end)
        }
    }

    private static func barriers(in words: Words) -> [Vocabulary.Barrier] {
        // "Nothing comes to mind" forbids nothing, so nothing's struck out.
        guard !words.isNothing else { return [] }
        let found = PhraseFinder.limits(in: words).map(\.barrier)
        if found.isEmpty {
            // "Share my location" answers the question straight. "I don't mind ads" and "it must always sync" don't.
            return [Words.isBare(words.tokens) ? Vocabulary.barrier(for: words.tokens) : Vocabulary.unknown]
        }
        return found.reduce(into: []) { kept, barrier in if kept.count < 2, !kept.contains(barrier) { kept.append(barrier) } }
    }
}
