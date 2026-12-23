import Foundation

/// A few of the person's own words, pinned over the hills and tied to where they were said.
public struct Phrase: Equatable, Sendable, Identifiable {
    public enum Kind: Sendable { case subject, person, detail, outcome, time, limit }

    /// Its place, 0 to 2, which it keeps while the words around it change.
    public var slot: Int
    /// The evidence: the words that selecting the pin brings into view.
    public var span: Span
    /// What the pin says. It's the words themselves, and for a limit the whole negative clause, with
    /// an ellipsis for the other limits it was said among.
    public var label: String
    public var kind: Kind
    /// An SF Symbol.
    public var symbol: String
    /// For a limit, the word that forbids and what it forbids. They're coloured apart, and never shown apart.
    public var negation: Span?
    public var action: Span?

    public init(slot: Int, span: Span, label: String, kind: Kind, symbol: String, negation: Span? = nil, action: Span? = nil) {
        self.slot = slot
        self.span = span
        self.label = label
        self.kind = kind
        self.symbol = symbol
        self.negation = negation
        self.action = action
    }

    public var id: Int { slot }

    /// Which accent it wears. A limit leaves the first to the word that forbids.
    public var tint: Int { kind == .limit ? (slot + 1) % 3 : slot }

    /// The same phrase moved or cut by an edit, or nil when the edit touched its words.
    func carried(by edit: Edit) -> Phrase? {
        guard let span = edit.carry(span) else { return nil }
        var moved = self
        moved.span = span
        moved.negation = negation.flatMap(edit.carry)
        moved.action = action.flatMap(edit.carry)
        return moved
    }
}

/// Words to colour in a quote, and which accent they wear.
public struct Highlight: Equatable, Sendable {
    public let span: Span
    public let tint: Int
}

extension Sequence where Element == Phrase {
    /// What to colour in the full answer. A limit's negation and its action each get an accent.
    public var highlights: [Highlight] {
        var found: [Highlight] = []
        for phrase in self {
            let pieces: [Highlight] = if let negation = phrase.negation, let action = phrase.action {
                [Highlight(span: negation, tint: 0), Highlight(span: action, tint: phrase.tint)]
            } else {
                [Highlight(span: phrase.span, tint: phrase.tint)]
            }
            for piece in pieces where !found.contains(where: { $0.span.overlaps(piece.span) }) {
                found.append(piece)
            }
        }
        return found.sorted { $0.span.start < $1.span.start }
    }
}
