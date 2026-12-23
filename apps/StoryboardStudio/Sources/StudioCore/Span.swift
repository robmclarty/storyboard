import Foundation

/// A range of an answer's text, counted in UTF-16 units as AppKit's text system counts them.
public struct Span: Equatable, Hashable, Sendable {
    public var start: Int
    public var length: Int

    public init(_ start: Int, _ length: Int) {
        self.start = start
        self.length = length
    }

    public init(_ range: NSRange) {
        self.init(range.location, range.length)
    }

    public var end: Int { start + length }
    public var range: NSRange { NSRange(location: start, length: length) }

    public func overlaps(_ other: Span) -> Bool { start < other.end && other.start < end }
    public func contains(_ other: Span) -> Bool { start <= other.start && other.end <= end }
}

extension String {
    /// The words at `span`, or nil when it runs past the text or cuts a character in half.
    public func text(at span: Span) -> String? {
        range(at: span).map { String(self[$0]) }
    }

    /// This text with the words at `span`, and only those, replaced.
    public func replacing(_ span: Span, with words: String) -> String? {
        range(at: span).map { replacingCharacters(in: $0, with: words) }
    }

    public func span(_ range: Range<Index>) -> Span { Span(NSRange(range, in: self)) }

    func range(at span: Span) -> Range<Index>? {
        guard span.start >= 0, span.length >= 0, span.end <= utf16.count,
              let range = Range(span.range, in: self),
              // A range that starts or ends inside a composed character would tear it.
              range.lowerBound.samePosition(in: self) != nil, range.upperBound.samePosition(in: self) != nil
        else { return nil }
        return range
    }

    /// Whether it holds a letter or a digit. The planner refuses an answer that doesn't.
    public var saysSomething: Bool {
        unicodeScalars.contains { $0.properties.isAlphabetic || $0.properties.numericType != nil }
    }

    public var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The same words opening with a capital, for a label. The evidence keeps the original.
    public var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// The one stretch that differs between two versions of a text, so what sits outside it can keep its place.
struct Edit: Equatable {
    /// Where the change is in the old text.
    let old: Span
    /// How long the new words there are.
    let length: Int

    static func between(_ before: String, _ after: String) -> Edit {
        let a = Array(before.utf16), b = Array(after.utf16)
        let shared = min(a.count, b.count)
        var head = 0
        while head < shared, a[head] == b[head] { head += 1 }
        var tail = 0
        while tail < shared - head, a[a.count - 1 - tail] == b[b.count - 1 - tail] { tail += 1 }
        return Edit(old: Span(head, a.count - head - tail), length: b.count - head - tail)
    }

    /// Where `span` sits after the edit, or nil when the edit touched it.
    func carry(_ span: Span) -> Span? {
        if span.end <= old.start { return span }
        if span.start >= old.end { return Span(span.start + length - old.length, span.length) }
        return nil
    }
}
