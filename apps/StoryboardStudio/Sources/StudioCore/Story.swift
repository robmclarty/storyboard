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
                    role: role, heading: Demo.isUnchanged(texts[role.rawValue].text, role) ? .authored(Demo.headings[role.rawValue]) : heading(texts[role.rawValue], role, question: role.intake.text),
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
                role: role, heading: heading(answer, role, question: question), isAnswered: answer.isAnswered, setting: setting, figure: figure, object: object,
                barriers: role == .boundaries ? barriers(answer, words[role.rawValue]) : []
            )
        }
    }

    /// A short sentence of theirs, or the phrase that says the most, or the question.
    private static func heading(_ answer: Answer, _ role: Role, question: String) -> Heading {
        guard answer.isAnswered else { return .question(question) }
        let first = Sentences.around(Span(0, min(1, answer.text.utf16.count)), in: answer.text)
        // No longer than the longest question, which is set as a title too.
        if first.count <= 64, first.count >= 4 { return .quote(first.capitalizedFirst) }
        let wanted: [Phrase.Kind] = switch role {
        case .idea: [.subject, .detail]
        case .success: [.outcome]
        case .boundaries: [.limit]
        }
        for kind in wanted {
            // A label with something left out would make a title that says something else.
            if let phrase = answer.phrases.first(where: { $0.kind == kind && $0.label.count <= 40 && $0.label.contains(" ") && !$0.label.contains("…") }) { return .quote(phrase.label.capitalizedFirst) }
        }
        return .question(question)
    }

    private static func barriers(_ answer: Answer, _ words: Words) -> [Vocabulary.Barrier] {
        // "Nothing comes to mind" forbids nothing, so nothing's struck out.
        guard answer.isAnswered, !words.isNothing else { return [] }
        let found = answer.phrases.filter { $0.kind == .limit }.map { phrase in
            let said = words.tokens.filter { token in (phrase.action ?? phrase.span).overlaps(token.span) }
            return Vocabulary.barrier(for: said)
        }
        guard !found.isEmpty else { return [Vocabulary.barrier(for: words.tokens)] }
        return found.reduce(into: []) { kept, barrier in if kept.count < 2, !kept.contains(barrier) { kept.append(barrier) } }
    }
}
