import Foundation
import NaturalLanguage

/// A text as tagged words, tagged once for every question the finder asks of it.
struct Words {
    struct Token {
        let text: String
        let span: Span
        var tag: NLTag?
        let lemma: String
        let lower: String
        /// Whether it's part of a saying, such as "of course", and means something else in it.
        var isSaying = false
        /// Whether a "no" or a "not" reaches it, as they reach the ads in "without any ads" and "it doesn't show ads".
        var isDenied = false
        /// Whether it's about how things are now or what failing would be, as in "right now people forget", and not what they want.
        var isUnwanted = false
        /// Whether it names something with a picture to be found. "Hiking" does in "an app for hiking", though the tagger calls it a verb.
        var isNamed = false

        init(_ text: String, _ span: Span, _ tag: NLTag?, lemma: String?) {
            (self.text, self.span, self.tag) = (text, span, tag)
            self.lemma = (lemma.flatMap { $0.isEmpty ? nil : $0 } ?? text).lowercased()
            let word = text.lowercased().replacingOccurrences(of: "’", with: "'")
            lower = Words.contractions[word] ?? word
        }

        var isNoun: Bool { tag == .noun || tag == .personalName || tag == .placeName || tag == .organizationName }
        var isDescriber: Bool { tag == .adjective }
        var isVerb: Bool { tag == .verb }
        var isDeterminer: Bool { tag == .determiner || tag == .number }
        var endsClause: Bool { [".", ";", "!", "?", ":", "\n"].contains(text) || tag == .sentenceTerminator }
        var isBreak: Bool { endsClause || text == "," || tag == .conjunction || tag == .dash }
        /// Whether a thought can end with it.
        var canEnd: Bool { isNoun || isDescriber || tag == .adverb || tag == .number || Words.objects.contains(lower) }
        /// Whether it says that something isn't so, or mustn't be.
        var isNegation: Bool { lower.hasSuffix("n't") || Words.negations.contains(lower) }
        /// Whether it says who doesn't, or how seldom, as in "nobody's left" and "fewer patients".
        var isNobody: Bool { Words.nobodies.contains(owner) }
        /// The word without the "'s" that makes it an owner or stands for "is".
        var owner: String { lower.hasSuffix("'s") ? String(lower.dropLast(2)) : lower }
    }

    let text: String
    private(set) var tokens: [Token]

    init(_ whole: String) {
        // A long answer's first few paragraphs are plenty to find three phrases in.
        text = whole.count > 4000 ? String(whole.prefix(4000)) : whole
        tokens = text.isEmpty || Self.isForeign(text) ? [] : Self.joined(Self.tagged(text), in: text)
        nameActs()
        for index in tokens.indices { tokens[index].isSaying = Vocabulary.isSaying(tokens[index], after: token(at: index - 1), before: token(at: index + 1)) }
        findWhatsDenied()
        findWhatsUnwanted()
        for index in tokens.indices {
            let token = tokens[index]
            let isNaming = token.lower.hasSuffix("ing") && (token.isDescriber || token.isVerb && (self.token(at: index - 1).map { $0.isNoun || ["for", "about", "of"].contains($0.lower) } ?? false))
            tokens[index].isNamed = !token.isSaying && !token.isDenied && (token.isNoun || isNaming)
        }
    }

    private func token(at index: Int) -> Token? { tokens.indices.contains(index) ? tokens[index] : nil }

    // MARK: Tagging

    private static func tagged(_ text: String) -> [Token] {
        let tagger = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        tagger.string = text
        tagger.setLanguage(.english, range: text.startIndex..<text.endIndex)
        var tokens: [Token] = [], end = text.startIndex
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass, options: [.omitWhitespace, .joinContractions]) { tag, range in
            // Whoever starts a new line is done with the last one, with or without a stop.
            if let line = text[end..<range.lowerBound].firstIndex(where: \.isNewline), !tokens.isEmpty {
                tokens.append(Token("\n", text.span(line..<text.index(after: line)), .sentenceTerminator, lemma: nil))
            }
            end = range.upperBound
            let word = String(text[range])
            // Before a number it takes a sentence's stop for part of its last word.
            if word.hasSuffix("."), case let whole = word.dropLast(), whole.count > 1, !whole.contains("."), !Sentences.isShortForm(whole) {
                let stop = text.index(before: range.upperBound)
                tokens.append(Token(String(word.dropLast()), text.span(range.lowerBound..<stop), tag, lemma: nil))
                tokens.append(Token(".", text.span(stop..<range.upperBound), .sentenceTerminator, lemma: nil))
            } else {
                tokens.append(Token(word, text.span(range), tag, lemma: tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0?.rawValue))
            }
            return true
        }
        return tokens
    }

    /// "Sign-in", "mid-form", "D&D" and "St." are each one word, which nothing should cut in half.
    private static func joined(_ tokens: [Token], in text: String) -> [Token] {
        tokens.reduce(into: []) { joined, token in
            func join(last count: Int, as tag: NLTag?) {
                let start = joined[joined.count - count].span.start, span = Span(start, token.span.end - start)
                joined.replaceSubrange((joined.count - count)..., with: [Token(text.text(at: span) ?? "", span, tag, lemma: nil)])
            }
            guard let last = joined.last, last.span.end == token.span.start else { return joined.append(token) }
            if token.text == ".", Sentences.titles.contains(last.text) { return join(last: 1, as: .noun) }
            guard joined.count > 1, case let first = joined[joined.count - 2], first.span.end == last.span.start, !first.endsClause, !token.endsClause else { return joined.append(token) }
            if ["-", "‐", "‑"].contains(last.text) {
                // What it ends in says what it is, except for a "sign-in" or a "call-back", which name something.
                join(last: 2, as: token.isNoun || token.isDescriber || token.isVerb ? token.tag : .noun)
            } else if last.text == "&" || last.text == "/" && token.isNoun {
                join(last: 2, as: .noun)
            } else {
                joined.append(token)
            }
        }
    }

    /// Puts right what the tagger often takes for something else.
    private mutating func nameActs() {
        // It takes "leave voice notes along the way" for noting something. After a noun, a word for a thing that acts on
        // nothing is that thing.
        for index in tokens.indices.dropFirst() where tokens[index].isVerb && tokens[index - 1].isNoun && Vocabulary.isThing(tokens[index].lemma) {
            if let next = token(at: index + 1), next.isNoun || next.isDescriber || next.isDeterminer || next.tag == .pronoun { continue }
            tokens[index].tag = .noun
        }
        // Nor does it see that volunteers do the signing in "let volunteers sign up", or the guide the whispering in "a guide
        // that whispers", or that "work out" at the start is something to do.
        for index in tokens.indices where tokens[index].isNoun {
            let next = token(at: index + 1), previous = token(at: index - 1), isPlain = tokens[index].lower == tokens[index].lemma
            let isDoing = previous.map { $0.isNoun && $0.lower != $0.lemma || $0.tag == .adjective && $0.lower.hasSuffix("s") || $0.endsClause } ?? true
            // "We double book the hall" and "we both write in it" need a verb too.
            let subject = tokens[..<index].last { !$0.isDescriber && $0.tag != .adverb && !["both", "all"].contains($0.lower) }
            let isTheirs = isPlain && ["i", "we", "they", "you"].contains(subject?.lower)
            let isTelling = index > 1 && ["that", "which", "who"].contains(previous?.lower) && previous?.tag != .determiner && tokens[index - 2].isNoun && next?.isVerb != true
            if isDoing && isPlain && isParticle(index + 1) || isTheirs || isTelling { tokens[index].tag = .verb }
        }
    }

    /// Whether it goes with the verb before it, as in "sign up" and "hand over at the end", and not with a thing after it, as in "a book on trains".
    private func isParticle(_ index: Int) -> Bool {
        guard let word = token(at: index)?.lower else { return false }
        if ["up", "out", "off", "back", "away", "down"].contains(word) { return true }
        return ["in", "on", "over", "round", "around"].contains(word) && !(token(at: index + 1).map { $0.isNoun || $0.isDescriber || $0.isDeterminer } ?? false)
    }

    // MARK: What's denied, and what's only so today

    /// How far a denial goes. "No" and "without" reach what they name, and "not" the rest of its clause.
    private enum Reach { case nothing, name, clause }

    private mutating func findWhatsDenied() {
        var reach = Reach.nothing
        for index in tokens.indices {
            let word = tokens[index]
            // "It's not a hunt it's a story" has another clause, though someone who's talking may leave out the comma.
            let isAnother = reach == .clause && (word.lower == "and" && token(at: index + 1)?.tag == .pronoun || Words.subjects.contains(word.lower) && token(at: index - 1).map { $0.isNoun || $0.tag == .pronoun } ?? false)
            if word.endsClause || Words.turns.contains(word.lower) || word.text == "," && !listGoesOn(after: index, reach) || isAnother {
                reach = .nothing
            } else if word.isNegation || Words.lacks.contains(word.lower) || Words.insteads.contains("\(token(at: index - 1)?.lower ?? "") \(word.lower)") {
                reach = self.reach(of: index)
                continue
            } else if reach == .name, !isNaming(index) {
                reach = .nothing
            }
            tokens[index].isDenied = reach != .nothing && word.isNoun
        }
    }

    private func reach(of index: Int) -> Reach {
        let word = tokens[index]
        // "Not only for me" and "not just for me" deny nothing, and "never miss a train" and "I don't want to miss one" are all about the train.
        let rest = tokens[(index + 1)...].drop { $0.tag == .adverb && !["only", "just"].contains($0.lower) || $0.lower == "to" || $0.lemma == "want" }
        guard let next = rest.first, !["only", "just"].contains(next.lower), !word.isNegation || !Words.troubles.contains(next.lemma) else { return .nothing }
        let isName = word.tag == .determiner || !word.isNegation || ["no", "without"].contains(word.lower)
        return isName && !next.isVerb && next.lemma != "need" ? .name : .clause
    }

    /// Whether it can be part of what a "no" names, as every word can in "no more ads, trackers or kinds of spam".
    private func isNaming(_ index: Int) -> Bool {
        let token = tokens[index]
        return token.isNoun || token.isDescriber || token.isDeterminer || ["more", "of", "like"].contains(token.lower) || Words.joins.contains(token.lower)
    }

    /// Whether a comma goes on with a list of what's denied, as in "without a till, a card reader or a signal".
    private func listGoesOn(after comma: Int, _ reach: Reach) -> Bool {
        guard reach != .nothing else { return false }
        let rest = tokens[(comma + 1)...].drop { $0.isNoun || $0.isDescriber || $0.isDeterminer }
        guard let stop = rest.first, rest.startIndex > comma + 1 else { return false }
        return ["or", "nor"].contains(stop.lower) || stop.lower == "and" && reach == .name || stop.text == "," && listGoesOn(after: rest.startIndex, reach)
    }

    /// Marks each part of a sentence that says how things are now or what failing would be, up to a "but", a "so" or a wish.
    private mutating func findWhatsUnwanted() {
        var start = 0
        for index in 0...tokens.count where index == tokens.count || tokens[index].endsClause || ["but", "so", "instead"].contains(tokens[index].lower) || isWish(at: index) {
            if (start..<index).contains(where: saysUnwanted) { for place in start..<index { tokens[place].isUnwanted = true } }
            start = index
        }
    }

    private func saysUnwanted(_ index: Int) -> Bool {
        let last = token(at: index - 1)?.lower ?? ""
        return switch tokens[index].lower {
        case "currently", "nowadays", "presently": true
        case "now": ["right", "until"].contains(last)
        case "days": last == "these"
        case "moment", "minute": last == "the" && token(at: index - 2)?.lower == "at"
        case let word where word.hasSuffix("ing"): ["keep", "keeps", "kept"].contains(last) && Words.troubles.contains(tokens[index].lemma)
        // Something that never fails is just what they want.
        case "failed", "fails", "failure", "disaster", "nightmare": !tokens[max(0, index - 2)..<index].contains(where: \.isNegation)
        default: false
        }
    }

    private func isWish(at index: Int) -> Bool {
        let word = tokens[index].lower
        return ["i'd", "we'd", "it'd", "they'd"].contains(word) || ["i", "we", "it", "they"].contains(word) && ["want", "would", "should", "hope", "wish"].contains(token(at: index + 1)?.lower ?? "")
    }

    // MARK: Reading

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

    /// Whether all it says is that there's nothing to say.
    var isNothing: Bool {
        let said = tokens.map(\.lower).filter { $0.contains(where: \.isLetter) }
        return said.contains { ["nothing", "nothing's", "none", "no", "nope", "not"].contains($0) } && said.allSatisfy(Self.shrugs.contains)
    }

    func runs(where fits: (Token) -> Bool) -> [[Token]] {
        tokens.reduce(into: [[Token]()]) { runs, token in
            if fits(token) { runs[runs.count - 1].append(token) } else if !runs[runs.count - 1].isEmpty { runs.append([]) }
        }.filter { !$0.isEmpty }
    }

    func before(_ token: Token, skipping: (Token) -> Bool) -> Token? {
        tokens.last { $0.span.end <= token.span.start && !skipping($0) }
    }

    /// Whether the word at `index` forbids what comes after it, rather than saying that something isn't so.
    func forbids(at index: Int) -> Bool {
        let word = tokens[index]
        guard let next = token(at: index + 1), !next.isBreak, !Words.unforbidding.contains(next.lower), !Words.unforbidding.contains(next.lemma) else { return false }
        if ["nobody", "no-one", "nothing"].contains(word.lower) { return next.lower != "to" && (next.isVerb || next.tag == .preposition || ["else", "but", "that"].contains(next.lower)) }
        // Something it "can't need" is a limit. Something it "doesn't need" isn't.
        if next.lemma == "need", ["no", "don't", "doesn't", "didn't"].contains(word.lower) { return false }
        if word.lower == "without", ["fail", "saying", "question"].contains(next.lower) { return false }
        // "It doesn't have to sync", "I can't wait to use it" and "not that I know of" forbid nothing.
        guard word.isNegation, !(["have", "wait"].contains(next.lemma) && token(at: index + 2)?.lower == "to"), !(word.lower == "not" && next.lower == "that") else { return false }
        // "It isn't a big deal" says what it's like. "It isn't allowed to" doesn't.
        let isBeing = ["isn't", "aren't", "wasn't", "weren't"].contains(word.lower) || word.lower == "not" && token(at: index - 1).map { $0.lemma == "be" || ["'s", "'re", "'m"].contains($0.lower.suffix(2)) || $0.lower.hasSuffix("'re") } ?? false
        return !isBeing || next.isVerb && !next.lower.hasSuffix("ing") || ["allowed", "permitted", "supposed", "meant", "to", "for", "ok", "okay"].contains(next.lower)
    }

    /// Whether they only say it as an answer to the question, as in "share my location", rather than say what it must or mustn't do.
    static func isBare(_ said: some Sequence<Token>) -> Bool {
        !said.contains { $0.isNegation || $0.isNobody || helpers.contains($0.lower) || ["only", "always", "avoid", "keep", "hate", "fine", "ok", "okay"].contains($0.lemma) }
    }

    /// Whether all it says is what something isn't, as "I'm not after a task list" and "I don't want another app" do. "I don't want
    /// to phone anyone" and "I can't keep up with the laundry" say what it's for.
    static func saysWhatItIsnt(_ said: ArraySlice<Token>) -> Bool {
        let isDenying = said.indices.contains { index in
            let next = said[(index + 1)...].prefix(2).map(\.lower)
            return ["not", "isn't"].contains(said[index].lower) && next.first != "want" || ["not", "don't"].contains(said[index].lower) && next.first == "want" && next.last != "to"
        }
        return isDenying && said.allSatisfy { !$0.isNoun || $0.isDenied }
    }

    /// Whether what's denied after a "so" is what comes of something, as in "so nobody has to pay".
    func isPurpose(at negation: Int) -> Bool {
        ["doesn't", "don't", "won't", "isn't", "aren't", "nobody", "nothing"].contains(tokens[negation].lower) || token(at: negation + 1)?.lower == "one"
    }

    /// Whether what's said next changes what was just said, as "except to friends" and "actually, emails are fine" do.
    func isTakenBack(at index: Int) -> Bool {
        let rest = tokens[index...].drop { $0.endsClause || $0.text == "," }
        guard let first = rest.first else { return false }
        let next = rest.dropFirst().first
        return switch first.lower {
        case "except", "unless", "until", "actually": true
        case "wait", "sorry": next.map { $0.isBreak || $0.lower == "no" } ?? true
        case "apart": next?.lower == "from"
        case "only": ["if", "when", "after", "once", "with", "for", "to", "my", "me", "people"].contains(next?.lower)
        case "but": rest.prefix { !$0.endsClause }.contains { ["can", "may", "could", "fine", "ok", "okay", "allowed"].contains($0.lower) }
        default: false
        }
    }
}

// MARK: Lists

extension Words {
    private static let calendar: Set<String> = [
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "mondays", "tuesdays", "wednesdays", "thursdays", "fridays", "saturdays", "sundays",
        "january", "february", "march", "april", "june", "july", "august", "september", "october", "november", "december", "christmas", "easter",
    ]
    private static let shrugs: Set<String> = [
        "nothing", "nothing's", "none", "no", "nope", "not", "really", "special", "specific", "particular", "major", "obvious", "else", "much", "yet", "comes", "springs", "to", "mind", "that", "i", "can", "think", "of", "is", "off",
        "limits", "limit", "idea", "right", "now", "at", "the", "moment", "for", "in", "all", "top", "my", "head", "so", "far", "honestly",
    ]

    /// Words too general to pin on their own.
    static let vague: Set<String> = [
        "thing", "things", "stuff", "way", "ways", "lot", "lots", "kind", "sort", "idea", "bit", "same", "time", "times", "something", "someone",
        "anyone", "everyone", "nobody", "somebody", "anybody", "everybody", "nothing", "anything", "everything", "none", "people", "person", "one", "ones", "app", "tool", "project", "success", "example", "other", "own", "new", "good",
        "great", "nice", "little", "small", "big", "simple", "more", "most", "much", "many", "few", "couple", "place", "places", "spot", "moment", "point", "part", "case", "hire", "sale",
    ]
    /// Words that say nothing alone. How long something takes is a budget or it's nothing to pin, and "the whole" is of something.
    static let partial: Set<String> = [
        "second", "minute", "hour", "morning", "afternoon", "evening", "day", "weekend", "week", "fortnight", "month", "sprint", "year", "sec", "secs", "min", "mins", "hr", "hrs", "wk", "wks", "yr", "yrs",
        "whole", "half", "rest", "end", "start",
    ]
    static let plainVerbs: Set<String> = [
        "be", "have", "do", "can", "will", "would", "could", "should", "work", "think", "want", "need", "give", "make", "let", "get", "know",
        "say", "look", "seem", "feel", "mean", "guess", "it's", "i'd", "i'm", "count", "like", "hope", "wish", "prefer",
    ]
    /// Verbs that go with an action and aren't one.
    static let helpers: Set<String> = ["must", "may", "might", "shall", "should", "can", "could", "will", "would"]
    /// Verbs for giving something time.
    static let givingVerbs: Set<String> = ["give", "spend", "put", "allow", "budget", "aim"]
    /// Verbs for the work itself, when they're about nothing else.
    static let workingVerbs: Set<String> = ["take", "finish", "build", "ship", "launch", "release", "deliver", "complete", "start", "begin"]
    /// Verbs that say what goes wrong with a thing. After a "not" it's still all about that thing.
    static let troubles: Set<String> = ["forget", "miss", "lose", "skip", "waste", "find", "remember", "decide"]
    /// Words that begin what's extra to an action.
    static let links: Set<String> = [
        "to", "with", "without", "in", "on", "at", "by", "from", "for", "while", "during", "when", "whenever", "where", "wherever", "if", "unless", "until", "before", "after", "because", "so", "than", "that", "which", "as",
    ]
    /// Words that begin when or why something happens, which is said beside what happens.
    static let asides: Set<String> = ["before", "until", "after", "while", "whenever", "because", "unless", "than"]
    /// Words that begin an exception to a limit, or when it holds. Without it the limit would say something else.
    static let exceptions: Set<String> = ["without", "unless", "except", "until", "before", "after", "if", "when", "whenever", "while", "during", "only"]
    /// Words that begin a clause within another one.
    static let clauseOpeners: Set<String> = ["if", "when", "whenever", "where", "wherever", "while", "since", "until", "unless", "once", "though", "although"]
    /// Words that begin when, where or for whom a limit holds, when that comes first.
    static let conditions: Set<String> = clauseOpeners.union(["after", "before", "during", "as", "at", "on", "in", "with", "without", "for", "under", "over", "between", "outside", "inside"])
    static let joins: Set<String> = [",", "or", "nor", "and"]
    static let subjects: Set<String> = ["i", "i'd", "i'm", "i'll", "i've", "it", "it's", "it'll", "we", "we'd", "we're", "we'll", "they", "they're", "you", "you're", "he", "she", "there", "there's", "that's", "everything", "everyone"]
    /// What a limit goes without saying it's about: the thing itself, and whoever's talking.
    static let itself: Set<String> = [
        "it", "it's", "it'd", "it'll", "this", "that", "that's", "which", "app", "tool", "thing", "site", "website", "program", "system", "software", "bot",
        "i", "i'd", "i'm", "i'll", "i've", "we", "we'd", "we're", "we'll", "we've", "you", "you'd", "you're", "you'll", "there's",
    ]
    /// Words for whoever or whatever something is done to.
    static let objects: Set<String> = ["it", "them", "me", "us", "him", "her", "you", "this", "these", "those", "mine", "myself", "themselves", "itself"]

    /// Typed in a hurry.
    static let contractions: [String: String] = Dictionary(uniqueKeysWithValues: [
        "don't", "doesn't", "didn't", "can't", "couldn't", "shouldn't", "wouldn't", "won't", "mustn't", "isn't", "aren't", "wasn't", "weren't", "haven't", "hasn't", "i'm", "i've",
    ].map { ($0.replacingOccurrences(of: "'", with: ""), $0) })

    /// These say that something isn't so, along with every word that ends in "n't".
    static let negations: Set<String> = ["never", "not", "no", "cannot", "without"]
    static let nobodies: Set<String> = ["nobody", "no-one", "none", "nothing", "neither", "hardly", "barely", "rarely", "seldom", "fewer", "less", "zero"]
    /// Words for having less of something, or none.
    static let lacks: Set<String> = ["fewer", "less", "zero", "nothing"]
    static let insteads: Set<String> = ["instead of", "rid of", "rather than", "better than"]
    /// Words that turn to something else, which a denial doesn't reach past.
    static let turns: Set<String> = ["but", "so", "because", "though", "although"]
    /// Words for anyone or anything at all. After one of these, "but" makes an exception.
    static let anyones: Set<String> = [
        "anyone", "anybody", "anything", "anywhere", "everyone", "everybody", "everything", "someone", "somebody", "something", "one", "ones", "nobody", "no-one", "nothing", "none", "nowhere", "all", "else",
    ]
    /// After a "not", these say something other than what's forbidden, as in "not only", "I don't mind" and "no matter what".
    static let unforbidding: Set<String> = [
        "only", "just", "sure", "yet", "certain", "necessarily", "really", "mind", "care", "know", "think", "imagine", "worry", "worried", "idea", "problem", "preference", "matter", "doubt", "rush", "hurry", "wonder",
        "come", "fussed", "fussy", "bothered", "picky", "against",
    ]
}
