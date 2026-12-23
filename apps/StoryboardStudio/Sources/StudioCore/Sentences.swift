import Foundation
import NaturalLanguage

/// Finds the sentence a phrase was said in.
public enum Sentences {
    /// The sentences that `span` touches, trimmed, or the whole text when it falls outside them.
    public static func around(_ span: Span, in text: String) -> String {
        guard let range = text.range(at: span) else { return text.trimmed }
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        let last = range.isEmpty ? range.lowerBound : text.index(before: range.upperBound)
        let first = tokenizer.tokenRange(at: min(range.lowerBound, text.index(text.endIndex, offsetBy: -1, limitedBy: text.startIndex) ?? text.startIndex))
        let end = last < text.endIndex ? tokenizer.tokenRange(at: last) : first
        guard !first.isEmpty else { return text.trimmed }
        return String(text[first.lowerBound..<max(first.upperBound, end.upperBound)]).trimmed
    }
}
