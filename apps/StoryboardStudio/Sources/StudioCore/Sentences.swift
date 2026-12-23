import Foundation
import NaturalLanguage

/// Finds the sentence a phrase was said in.
public enum Sentences {
    /// Short forms before a name, whose stop doesn't end the sentence they're in, as in "St. Luke's".
    static let titles: Set<String> = ["St", "Dr", "Mr", "Mrs", "Ms", "Prof", "Mt", "Rev"]
    private static let abbreviations: Set<String> = [
        "vs", "etc", "approx", "no", "ch", "vol", "fig", "pg", "ext", "oz", "lb", "lbs", "hr", "hrs", "min", "mins", "sec", "secs", "wk", "wks", "yr", "yrs", "dept", "est", "inc", "ltd", "co", "jr", "sr", "ave", "rd",
        "mon", "tue", "tues", "wed", "thu", "thur", "thurs", "fri", "sat", "sun", "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
    ]

    /// Whether a stop after `word` belongs to it, rather than to the sentence.
    static func isShortForm(_ word: Substring) -> Bool { titles.contains(String(word)) || abbreviations.contains(word.lowercased()) }

    /// The sentences that `span` touches, trimmed, or the whole text when it falls outside them.
    public static func around(_ span: Span, in text: String) -> String {
        guard !text.isEmpty, let range = text.range(at: span) else { return text.trimmed }
        let first = min(range.lowerBound, text.index(before: text.endIndex)), last = range.isEmpty ? first : text.index(before: range.upperBound)
        let touched = all(in: text).filter { $0.lowerBound <= last && first < $0.upperBound }
        guard let start = touched.first?.lowerBound, let end = touched.last?.upperBound else { return text.trimmed }
        return String(text[start..<end]).trimmed
    }

    private static func all(in text: String) -> [Range<String.Index>] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).reduce(into: []) { sentences, found in
            var next = found
            // It cuts "St. Luke's" in two.
            if let last = sentences.last, let word = text[last].split(whereSeparator: \.isWhitespace).last, word.last == ".", titles.contains(String(word.dropLast())) {
                next = last.lowerBound..<next.upperBound
                sentences.removeLast()
            }
            // And it takes "It works offline. 6 weeks" for one.
            for stop in text[next].matches(of: /(\w+)\.\s+(?=\d)/) where !isShortForm(stop.output.1) && !stop.output.1.allSatisfy(\.isNumber) {
                sentences.append(next.lowerBound..<stop.range.upperBound)
                next = stop.range.upperBound..<next.upperBound
            }
            sentences.append(next)
        }
    }
}
