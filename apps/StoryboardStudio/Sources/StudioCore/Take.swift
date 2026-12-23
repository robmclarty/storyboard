import Foundation

/// What a recognizer heard: words that may still change, or words that won't.
public enum Recognized: Equatable, Sendable {
    case interim(String)
    case final(String)
}

/// One stretch of dictation into one answer. It adds to what was there and never rewrites it.
public struct Take: Equatable, Sendable {
    public let id: Int
    public let question: Int
    private let before: String
    private var confirmed = ""
    private var interim = ""

    public init(id: Int, question: Int, into text: String) {
        self.id = id
        self.question = question
        before = text
    }

    public mutating func hear(_ words: Recognized) {
        switch words {
        case .interim(let text): interim = text
        case .final(let text):
            confirmed = Take.join(confirmed, text)
            interim = ""
        }
    }

    /// Everything the answer holds with this take in it.
    public var text: String { Take.join(before, spoken) }

    /// Only what was said in this take, as a correction uses it.
    public var spoken: String { Take.join(confirmed, interim).trimmed }

    public var hasInterim: Bool { !interim.trimmed.isEmpty }

    /// The words that may still change, which show with less emphasis.
    public var interimSpan: Span? {
        guard hasInterim else { return nil }
        let length = interim.trimmed.utf16.count
        return Span(text.utf16.count - length, length)
    }

    private static func join(_ head: String, _ tail: String) -> String {
        let tail = tail.trimmed
        guard !tail.isEmpty else { return head }
        guard let last = head.last else { return tail }
        let closes = tail.first.map { ".,;:!?)".contains($0) } ?? false
        return head + (last.isWhitespace || closes ? "" : " ") + tail
    }
}
