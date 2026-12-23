import Foundation
import NaturalLanguage

/// Picks up to three short phrases out of an answer, word for word, on this Mac.
///
/// It never adds a word. What it can't place it leaves out: a missing pin costs nothing, and a pin
/// that says the wrong thing does. A limit is pinned only with the word that forbids it, since
/// "share my location" on its own would say the opposite of what the person meant.
public enum PhraseFinder {
    /// The phrases in `text`. Those in `keeping` hold their places while their words are still there,
    /// so a pin doesn't jump about while someone is speaking.
    public static func find(in text: String, role: Role?, keeping: [Phrase] = []) -> [Phrase] {
        let words = Words(text)
        let found: [Candidate] = switch role {
        case .idea, nil: things(in: words)
        case .success: outcomes(in: words)
        case .boundaries: limits(in: words)
        }
        // A phrase whose span no longer holds its words was found in some other text.
        let standing = keeping.filter { phrase in
            phrase.kind == .limit ? phrase.negation.flatMap(text.text(at:)).map { Words.negations.contains($0.lowercased()) } ?? false : text.text(at: phrase.span) == phrase.label
        }
        return settle(found, keeping: standing, in: text)
    }

    /// A phrase before it has a place. A higher score is worth pinning first.
    struct Candidate {
        var span: Span
        var kind: Phrase.Kind
        var score: Double
        var symbol: String
        var label: String?
        var negation: Span?
        var action: Span?
    }

    /// Gives kept phrases their old places, then fills the free ones in reading order.
    private static func settle(_ candidates: [Candidate], keeping: [Phrase], in text: String) -> [Phrase] {
        var best: [Candidate] = []
        for candidate in candidates.sorted(by: { $0.score > $1.score }) where best.count < 3 {
            // Limits in one clause share its evidence, so only what they forbid has to differ.
            let core = candidate.action ?? candidate.span
            if !best.contains(where: { ($0.action ?? $0.span).overlaps(core) }) { best.append(candidate) }
        }
        best.sort { ($0.action ?? $0.span).start < ($1.action ?? $1.span).start }

        var placed: [Phrase] = []
        for old in keeping {
            let core = old.action ?? old.span
            if let index = best.firstIndex(where: { ($0.action ?? $0.span).overlaps(core) }) {
                placed.append(phrase(best.remove(at: index), slot: old.slot, in: text))
            } else if old.kind != .limit, placed.count + best.count < 3 {
                placed.append(old)
            }
        }
        var free = [0, 1, 2].filter { slot in !placed.contains { $0.slot == slot } }
        for candidate in best where !free.isEmpty {
            placed.append(phrase(candidate, slot: free.removeFirst(), in: text))
        }
        return placed.sorted { $0.slot < $1.slot }
    }

    private static func phrase(_ candidate: Candidate, slot: Int, in text: String) -> Phrase {
        Phrase(
            slot: slot, span: candidate.span, label: candidate.label ?? text.text(at: candidate.span) ?? "",
            kind: candidate.kind, symbol: candidate.symbol, negation: candidate.negation, action: candidate.action
        )
    }

    // MARK: Things and people

    /// Runs of adjectives and nouns, longest first, with whoever it's for ahead of the rest.
    private static func things(in words: Words) -> [Candidate] {
        var found: [Candidate] = []
        for run in words.runs(where: { $0.isNoun || $0.isDescriber }) {
            var run = run
            while let last = run.last, !last.isNoun { run.removeLast() }
            while let first = run.first, Words.vague.contains(first.lower) { run.removeFirst() }
            // "Without ads" names ads, and pinning them would say they're wanted.
            guard let first = run.first, let last = run.last, !last.isDenied, !run.allSatisfy({ Words.vague.contains($0.lower) || Words.units.contains($0.lemma) }) else { continue }
            let span = Span(first.span.start, last.span.end - first.span.start)
            guard span.length >= 3, span.length <= 30 else { continue }
            // "For solo hikers" says who it's for. "For beach cleanups" doesn't.
            let isTheirs = words.before(first, skipping: \.isDeterminer)?.lower == "for", isPerson = Vocabulary.isPerson(last) && (isTheirs || last.lower != last.lemma)
            let weight = min(Double(run.count), 2) + (isPerson && isTheirs ? 1 : 0) + (found.isEmpty ? 0.5 : 0) - Double(found.count) * 0.05
            let kind: Phrase.Kind = isPerson ? .person : found.isEmpty ? .subject : .detail
            found.append(Candidate(span: span, kind: kind, score: weight, symbol: Vocabulary.symbol(for: run, kind: kind)))
        }
        return found
    }

    // MARK: Success and time

    private static func outcomes(in words: Words) -> [Candidate] {
        var found: [Candidate] = []
        guard !words.tokens.isEmpty else { return found }
        if let time = budget(in: words.text) ?? deadline(in: words.text) {
            found.append(Candidate(span: time, kind: .time, score: 5, symbol: "calendar"))
        }
        if let outcome = outcome(in: words), !(found.first.map { $0.span.overlaps(outcome) } ?? false) {
            found.append(Candidate(span: outcome, kind: .outcome, score: 4, symbol: "flag.fill"))
        }
        for thing in things(in: words) where !found.contains(where: { $0.span.overlaps(thing.span) }) {
            found.append(Candidate(span: thing.span, kind: .detail, score: thing.score / 2, symbol: thing.symbol))
        }
        return found
    }

    /// How long they'd give it. "Find a note in two seconds" is an outcome, so an hour or more wins over
    /// anything shorter, and the last one said wins over the first.
    private static func budget(in text: String) -> Span? {
        let pattern = /\b(?:an?|one|two|three|four|five|six|seven|eight|nine|ten|twelve|a few|a couple of|several|half an?|\d+)(?:\s+(?:or|to)\s+(?:two|three|four|five|six|\d+))?(?:\s+(?:solid|full|whole|long|good))?\s+(seconds?|minutes?|hours?|days?|evenings?|nights?|mornings?|afternoons?|weekends?|weeks?|months?|sprints?|years?|mondays?|tuesdays?|wednesdays?|thursdays?|fridays?|saturdays?|sundays?)(?:\s+of\s+(?:mornings|afternoons|evenings|nights|weekends|saturdays|sundays|work)|\s+or\s+(?:two|so))?\b/.ignoresCase()
        let all = text.matches(of: pattern)
        let long = all.filter { !$0.output.1.lowercased().hasPrefix("second") && !$0.output.1.lowercased().hasPrefix("minute") }
        return (long.last ?? all.last).map { text.span($0.range) }
    }

    /// When it has to be done by, for someone who names a day rather than how long they'd give it.
    private static func deadline(in text: String) -> Span? {
        let pattern = /\b(?:by|before|until)\s+(?:the\s+)?(?:end\s+of\s+)?(?:the\s+|this\s+|next\s+)?(?:(?:mon|tues|wednes|thurs|fri|satur|sun)day|january|february|march|april|may|june|july|august|september|october|november|december|spring|summer|autumn|fall|winter|christmas|easter|new\s+year|tomorrow|tonight|weekend|week|month|year)\b/.ignoresCase()
        return text.firstMatch(of: pattern).map { text.span($0.range) }
    }

    /// What would be seen to happen: the action after "can", or the first verb with what it acts on.
    private static func outcome(in words: Words) -> Span? {
        let all = words.tokens
        let after = all.firstIndex { ["can", "could", "able"].contains($0.lower) }.map { $0 + 1 } ?? 0
        guard let verb = all.indices.dropFirst(after).first(where: { all[$0].isVerb && !Words.plainVerbs.contains(all[$0].lemma) }) else { return nil }
        // "Nobody sits next to their ex" says the opposite without its "nobody".
        let clause = (all[..<verb].lastIndex(where: \.isBreak) ?? -1) + 1
        let start = all[clause..<verb].firstIndex { Words.negations.contains($0.lower) || Words.nobodies.contains($0.lower) } ?? verb
        let isDenied = start < verb, longest = isDenied ? 44 : 34
        func length(to end: Int) -> Int { all[end].span.end - all[start].span.start }

        var end = verb, isWhole = false, link: Int?
        for index in all.indices.dropFirst(verb + 1).prefix(7) {
            if Words.links.contains(all[index].lower) {
                // "Takes them" says little. "Takes them on time" says what would be seen.
                if all[verb...end].contains(where: \.isNoun) { isWhole = true }
                link = link ?? index
            }
            if isWhole || all[index].isBreak { isWhole = true; break }
            // It looked this far only to see whether the thought was over.
            if index > verb + 6 { break }
            end = index
        }
        if !isWhole, end + 1 == all.count { isWhole = true }
        // "Plays back twice without touching the" stops in the middle of what's extra, so none of that is kept.
        if let link, !isWhole || length(to: end) > longest {
            end = link - 1
        } else if !isWhole {
            // Nor can it stop at the "who" of "a story about a knight who", or partway through a run of nouns.
            while end > verb, !all[end].canEnd { end -= 1 }
            if all[end + 1].isNoun { return nil }
        }
        // "Nobody opens a box" isn't what "until I say so" was said about.
        if isDenied, all[(end + 1)...].prefix(while: { !$0.isBreak }).contains(where: { Words.exceptions.contains($0.lower) }) {
            end = all[(end + 1)...].firstIndex(where: \.isBreak).map { $0 - 1 } ?? all.count - 1
        }
        guard end > start, length(to: end) <= longest else { return nil }
        return Span(all[start].span.start, length(to: end))
    }

    // MARK: Limits

    /// Each forbidden action in a negative clause. All of them carry the word that forbids.
    private static func limits(in words: Words) -> [Candidate] {
        let all = words.tokens
        var found: [Candidate] = [], index = 0
        while index < all.count {
            let clause = all[(index + 1)...].prefix { !$0.endsClause }
            guard Words.negations.contains(all[index].lower), let first = clause.first, !Words.unforbidding.contains(first.lower), !Words.unforbidding.contains(first.lemma) else { index += 1; continue }
            let pieces = forbidden(in: clause), opening = opening(before: index, in: all)
            for (place, piece) in pieces.enumerated() {
                found.append(contentsOf: limit(piece, place: place, negation: all[index].span, from: opening, in: words))
            }
            index = max(index + 1, pieces.last?.endIndex ?? 0)
        }
        return found
    }

    /// What a negative clause forbids. "Never share my location or interrupt a hike" is two limits. "Never share it with
    /// friends or family" is one, and stays whole, since "never family" is nothing anyone said.
    private static func forbidden(in clause: ArraySlice<Words.Token>) -> [ArraySlice<Words.Token>] {
        var pieces: [ArraySlice<Words.Token>] = [], start = clause.startIndex, end = clause.endIndex
        for index in clause.indices {
            let word = clause[index].lower, rest = clause[(index + 1)...]
            // "So nobody has to" gives a reason. "Until I say so" is still the limit.
            let isReason = ["but", "because"].contains(word) || word == "so" && !rest.isEmpty
            // "Never share it without asking" is one limit. The exception belongs to what it's an exception to.
            if isReason || Words.negations.contains(word) && !Words.exceptions.contains(word) { end = index; break }
            guard Words.joins.contains(word), let next = rest.first, !Words.joins.contains(next.lower), !Words.exceptions.contains(next.lower) else { continue }
            let piece = clause[start..<index], isAction = next.isVerb && hasObject(piece)
            if ["or", "nor"].contains(word) || word == "," && endsInAlternative(rest) {
                // "Never ask me to pay or share it" forbids asking for both, so what's asked for can't stand alone.
                guard isAction, piece.count(where: \.isVerb) < 2 else { continue }
                pieces.append(piece)
                start = index + 1
            } else if isAction || opensClause(rest) {
                // "Don't show ads and keep it simple" forbids only the ads.
                end = index
                break
            }
        }
        if end > start { pieces.append(clause[start..<end]) }
        return pieces.map { piece in piece[..<((piece.lastIndex { !Words.joins.contains($0.lower) } ?? piece.startIndex - 1) + 1)] }.filter { !$0.isEmpty }
    }

    /// Whether it names what's acted on, rather than leaving that to an action still to come, as "delete" does in "delete or overwrite a file".
    private static func hasObject(_ piece: ArraySlice<Words.Token>) -> Bool {
        piece.indices.dropFirst().contains { (piece[$0].isNoun || piece[$0].tag == .pronoun) && !Words.joins.contains(piece[$0 - 1].lower) }
    }

    /// Whether a list of actions goes on to an "or", which makes every one of them forbidden.
    private static func endsInAlternative(_ rest: ArraySlice<Words.Token>) -> Bool {
        guard let last = rest.firstIndex(where: { ["or", "nor", "and"].contains($0.lower) }), rest[last].lower != "and", last + 1 < rest.endIndex else { return false }
        return rest[last + 1].isVerb
    }

    /// Whether what follows has a subject of its own, so it isn't one more thing in the list.
    private static func opensClause(_ rest: ArraySlice<Words.Token>) -> Bool {
        if let first = rest.first, Words.subjects.contains(first.lower) { return true }
        let after = rest.drop { $0.isDeterminer || $0.isDescriber || $0.isNoun }
        return after.count < rest.count && (after.first.map { $0.lower == "must" || Words.plainVerbs.contains($0.lemma) } ?? false)
    }

    /// Where a limit starts. "Volunteers under 18 can't sign up" is only about them, so it starts with them, while "it
    /// must never" starts at the "never".
    private static func opening(before negation: Int, in all: [Words.Token]) -> Int {
        var start = (all[..<negation].lastIndex { $0.endsClause || [",", "but", "so", "because"].contains($0.lower) } ?? -1) + 1
        // "I love it and my photos never leave" has a whole clause before the one that matters.
        if let join = all[start..<negation].lastIndex(where: { $0.lower == "and" }), join == negation - 1 || all[start..<join].contains(where: \.isVerb) { start = join + 1 }
        let subject = all[start..<negation]
        if let first = subject.first, !Words.subjects.contains(first.lower), subject.contains(where: { $0.isNoun && !Words.vague.contains($0.lower) }) { return all[start].span.start }
        // "Must not" isn't said without its "must".
        return all[all[negation].lower == "not" && subject.last?.isVerb == true ? negation - 1 : negation].span.start
    }

    /// One limit. Its pin says the whole clause, and a clause too long for a pin doesn't get one: part
    /// of a limit is a different limit.
    private static func limit(_ piece: ArraySlice<Words.Token>, place: Int, negation: Span, from opening: Int, in words: Words) -> [Candidate] {
        guard let first = piece.first, let last = piece.last, let no = words.text.text(at: Span(opening, negation.end - opening)) else { return [] }
        let clause = Span(first.span.start, last.span.end - first.span.start)
        guard let said = words.text.text(at: clause) else { return [] }
        // The ellipsis stands for the limits in between, which have pins of their own.
        let label = no.capitalizedFirst + (place == 0 ? " " : " … ") + said
        guard label.count <= 56 else { return [] }
        // What's coloured is the action, with its exception when it has one and without the rest.
        let extra = piece.indices.dropFirst(2).first { Words.links.contains(piece[$0].lower) }
        let isExcepted = piece.contains { Words.exceptions.contains($0.lower) }
        let end = isExcepted ? last : extra.map { piece[$0 - 1] } ?? last
        return [Candidate(
            span: Span(opening, last.span.end - opening), kind: .limit, score: 3 - Double(place) * 0.1,
            symbol: Vocabulary.barrier(for: Array(piece)).symbol, label: label, negation: negation, action: Span(first.span.start, end.span.end - first.span.start)
        )]
    }
}

/// A text as tagged words, tagged once for every question the finder asks of it.
struct Words {
    struct Token {
        let text: String
        let span: Span
        var tag: NLTag?
        let lemma: String
        /// Whether it's part of a saying, such as "of course", and means something else in it.
        var isSaying = false
        /// Whether it's said to be missing, as the ads are in "without any ads".
        var isDenied = false
        /// Whether it names something with a picture to be found. "Hiking" does in "an app for hiking", though the tagger calls it a verb.
        var isNamed = false
        let lower: String

        init(_ text: String, _ span: Span, _ tag: NLTag?, lemma: String?) {
            (self.text, self.span, self.tag) = (text, span, tag)
            self.lemma = (lemma.flatMap { $0.isEmpty ? nil : $0 } ?? text).lowercased()
            lower = text.lowercased().replacingOccurrences(of: "’", with: "'")
        }

        var isNoun: Bool { tag == .noun || tag == .personalName || tag == .placeName || tag == .organizationName }
        var isDescriber: Bool { tag == .adjective }
        var isVerb: Bool { tag == .verb }
        var isDeterminer: Bool { tag == .determiner || tag == .number }
        var endsClause: Bool { [".", ";", "!", "?", ":", "\n"].contains(text) || tag == .sentenceTerminator }
        var isBreak: Bool { endsClause || text == "," || tag == .conjunction || tag == .dash }
        /// Whether a thought can end with it.
        var canEnd: Bool { isNoun || isDescriber || tag == .adverb || tag == .number || Words.objects.contains(lower) }
    }

    let text: String
    let tokens: [Token]

    init(_ whole: String) {
        // A long answer's first few paragraphs are plenty to find three phrases in.
        let text = whole.count > 4000 ? String(whole.prefix(4000)) : whole
        self.text = text
        guard !text.isEmpty, !Self.isForeign(text) else {
            tokens = []
            return
        }
        let tagger = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        tagger.string = text
        tagger.setLanguage(.english, range: text.startIndex..<text.endIndex)
        var tokens: [Token] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass, options: [.omitWhitespace, .joinContractions]) { tag, range in
            let word = String(text[range])
            let lemma = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0?.rawValue
            // Before a number it takes a sentence's stop for part of its last word.
            if word.count > 4, word.hasSuffix("."), !word.dropLast().contains(".") {
                let stop = text.index(before: range.upperBound)
                tokens.append(Token(String(word.dropLast()), text.span(range.lowerBound..<stop), tag, lemma: nil))
                tokens.append(Token(".", text.span(stop..<range.upperBound), .sentenceTerminator, lemma: nil))
            } else {
                tokens.append(Token(word, text.span(range), tag, lemma: lemma))
            }
            return true
        }
        tokens = Self.joiningHyphens(tokens, in: text)
        // The tagger takes "leave voice notes along the way" for noting something. After a noun, a word
        // for a thing that acts on nothing is that thing.
        for index in tokens.indices.dropFirst() where tokens[index].isVerb && tokens[index - 1].isNoun && Vocabulary.isThing(tokens[index].lemma) {
            let next = index + 1 < tokens.count ? tokens[index + 1] : nil
            if let next, next.isNoun || next.isDescriber || next.isDeterminer || next.tag == .pronoun { continue }
            tokens[index].tag = .noun
        }
        // Nor does it see that volunteers do the signing in "let volunteers sign up", or the guide the whispering in "a guide that whispers".
        for index in tokens.indices.dropFirst() where tokens[index].isNoun {
            let next = index + 1 < tokens.count ? tokens[index + 1] : nil, previous = tokens[index - 1]
            let isDoing = previous.isNoun && previous.lower != previous.lemma && tokens[index].lower == tokens[index].lemma && ["up", "in", "out", "off", "back"].contains(next?.lower), isTelling = index > 1 && ["that", "which", "who"].contains(previous.lower) && previous.tag != .determiner && tokens[index - 2].isNoun && next?.isVerb != true
            if isDoing || isTelling { tokens[index].tag = .verb }
        }
        for index in tokens.indices {
            let previous = index > 0 ? tokens[index - 1] : nil, next = index + 1 < tokens.count ? tokens[index + 1] : nil, token = tokens[index]
            tokens[index].isSaying = Vocabulary.isSaying(token, after: previous, before: next)
            let isNaming = token.lower.hasSuffix("ing") && (token.isDescriber || token.isVerb && (previous.map { $0.isNoun || ["for", "about", "of"].contains($0.lower) } ?? false))
            // Back through "any" and "more" in "no more ads", as far as whatever says there are none.
            let denier = tokens[..<index].last { Words.deniers.contains($0.lower) || !($0.isDeterminer || $0.isDescriber || $0.isNoun || $0.lower == "more") }
            tokens[index].isDenied = token.isNoun && denier.map { Words.deniers.contains($0.lower) } ?? false
            tokens[index].isNamed = !tokens[index].isSaying && !tokens[index].isDenied && (token.isNoun || isNaming)
        }
        self.tokens = tokens
    }

    /// "Sign-in", "two-person" and "mid-form" are each one word, which nothing should cut in half.
    private static func joiningHyphens(_ tokens: [Token], in text: String) -> [Token] {
        tokens.reduce(into: []) { joined, token in
            guard joined.count > 1, let hyphen = joined.last, ["-", "‐", "‑"].contains(hyphen.text), case let first = joined[joined.count - 2], first.span.end == hyphen.span.start, hyphen.span.end == token.span.start,
                case let span = Span(first.span.start, token.span.end - first.span.start), let whole = text.text(at: span) else { return joined.append(token) }
            // What it ends in says what it is, except for a "sign-in" or a "call-back", which name something.
            joined.replaceSubrange((joined.count - 2)..., with: [Token(whole, span, token.isNoun || token.isDescriber || token.isVerb ? token.tag : .noun, lemma: nil)])
        }
    }

    /// Whether it's plainly in some other language. This only reads English, and would find things in the rest that nobody said.
    private static func isForeign(_ text: String) -> Bool {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first else { return false }
        return best.key != .english && best.value > 0.9
    }

    /// Whether the first word has its capital only for coming first, rather than for being a name, a day or "I".
    static func opensOnlyWithCapital(_ text: String) -> Bool {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        guard let first = Words(text).tokens.first, first.text != "I", !first.lower.hasPrefix("i'"), !calendar.contains(first.lower) else { return false }
        let name = tagger.tag(at: text.startIndex, unit: .word, scheme: .nameType).0
        return ![.personalName, .placeName, .organizationName].contains(name) && first.text.dropFirst().allSatisfy { !$0.isUppercase }
    }

    private static let calendar: Set<String> = [
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "mondays", "tuesdays", "wednesdays", "thursdays", "fridays", "saturdays", "sundays",
        "january", "february", "march", "april", "june", "july", "august", "september", "october", "november", "december", "christmas", "easter",
    ]

    /// Whether all it says is that there's nothing to say.
    var isNothing: Bool {
        let said = tokens.map(\.lower).filter { $0.contains(where: \.isLetter) }
        return said.contains { ["nothing", "none", "no", "nope"].contains($0) } && said.allSatisfy(Self.shrugs.contains)
    }
    private static let shrugs: Set<String> = [
        "nothing", "none", "no", "nope", "not", "really", "special", "else", "much", "yet", "comes", "to", "mind", "that", "i", "can", "think", "of", "limits", "limit", "idea", "right", "now",
    ]

    func runs(where fits: (Token) -> Bool) -> [[Token]] {
        tokens.reduce(into: [[Token]()]) { runs, token in
            if fits(token) { runs[runs.count - 1].append(token) } else if !runs[runs.count - 1].isEmpty { runs.append([]) }
        }.filter { !$0.isEmpty }
    }

    func before(_ token: Token, skipping: (Token) -> Bool) -> Token? {
        tokens.last { $0.span.end <= token.span.start && !skipping($0) }
    }

    /// Words too general to pin on their own.
    static let vague: Set<String> = [
        "thing", "things", "stuff", "way", "ways", "lot", "lots", "kind", "sort", "idea", "bit", "same", "time", "times", "something", "someone",
        "anyone", "everyone", "nobody", "somebody", "anybody", "everybody", "nothing", "anything", "everything", "none", "people", "person", "one", "ones", "app", "tool", "project", "success", "example", "other", "own", "new", "good",
        "great", "nice", "little", "small", "big", "simple", "more", "most", "much", "many", "few", "spot", "moment", "point", "part", "case",
    ]
    /// How long something takes is a budget or it's nothing to pin.
    static let units: Set<String> = ["second", "minute", "hour", "day", "week", "month", "year"]
    static let plainVerbs: Set<String> = [
        "be", "have", "do", "can", "will", "would", "could", "should", "work", "think", "want", "need", "give", "make", "let", "get", "know",
        "say", "look", "seem", "feel", "mean", "guess", "it's", "i'd", "i'm", "count",
    ]
    /// Words that begin what's extra to an action.
    static let links: Set<String> = [
        "to", "with", "without", "in", "on", "at", "by", "from", "for", "while", "during", "when", "if", "until", "before", "after", "because", "so", "than", "that", "which", "as",
    ]
    /// Words that begin an exception to a limit. Without it the limit would say something else.
    static let exceptions: Set<String> = ["without", "unless", "except", "until", "before", "if", "when", "while"]
    static let joins: Set<String> = [",", "or", "nor", "and"]
    static let subjects: Set<String> = ["i", "i'd", "i'm", "i'll", "i've", "it", "it's", "it'll", "we", "we'd", "we're", "we'll", "they", "they're", "you", "you're", "he", "she", "there", "there's", "that's", "everything", "everyone"]
    /// After a "not", these say something other than what's forbidden, as in "not only" or "I don't mind".
    static let unforbidding: Set<String> = ["only", "just", "sure", "yet", "certain", "necessarily", "really", "mind", "care", "know", "think", "worry", "idea", "problem", "preference"]
    /// Who or what doesn't do something, which a "not" never says.
    static let nobodies: Set<String> = ["nobody", "none", "nothing", "neither", "hardly", "barely", "rarely", "seldom"]
    static let deniers: Set<String> = ["without", "no", "not", "never"]
    /// Words for whoever or whatever something is done to.
    static let objects: Set<String> = ["it", "them", "me", "us", "him", "her", "you", "this", "these", "those", "mine", "myself", "themselves", "itself"]
    static let negations: Set<String> = [
        "never", "not", "no", "don't", "doesn't", "mustn't", "can't", "cannot", "won't", "shouldn't", "without", "isn't", "aren't",
    ]
}
