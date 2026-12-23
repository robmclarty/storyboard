import Foundation

/// Picks up to three short phrases out of an answer, word for word, on this Mac.
///
/// It never adds a word. What it can't place it leaves out: a missing pin costs nothing, and a pin
/// that says the wrong thing does. A limit is pinned only with the word that forbids it, since
/// "share my location" on its own would say the opposite of what the person meant.
public enum PhraseFinder {
    /// The phrases in `text`. One that overlaps a phrase in `keeping` takes its place, so a pin doesn't jump about while someone is speaking.
    public static func find(in text: String, role: Role?, keeping: [Phrase] = []) -> [Phrase] {
        let words = Words(text)
        let found: [Candidate] = switch role {
        case .idea, nil: things(in: words)
        case .success: outcomes(in: words)
        case .boundaries: limits(in: words).compactMap { candidate(for: $0, in: words) }
        }
        return settle(found, keeping: keeping, in: text)
    }

    /// A phrase before it has a place. A higher score is worth pinning first.
    private struct Candidate {
        var span: Span
        var kind: Phrase.Kind
        var score: Double
        var symbol: String
        var label: String?
        var negation: Span?
        var action: Span?

        /// Limits in one clause share its evidence, so only what they forbid has to differ.
        var core: Span { action ?? span }
    }

    /// Gives what was there before its old place, then fills the free ones in reading order.
    private static func settle(_ candidates: [Candidate], keeping: [Phrase], in text: String) -> [Phrase] {
        var best: [Candidate] = []
        for candidate in candidates.sorted(by: { $0.score > $1.score }) where best.count < 3 {
            if !best.contains(where: { $0.core.overlaps(candidate.core) }) { best.append(candidate) }
        }
        best.sort { $0.core.start < $1.core.start }

        var placed: [Phrase] = []
        for old in keeping {
            if let index = best.firstIndex(where: { $0.core.overlaps(old.action ?? old.span) }) {
                placed.append(phrase(best.remove(at: index), slot: old.slot, in: text))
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
        let names = words.runs { ($0.isNoun || $0.isDescriber) && !Words.anyones.contains($0.owner) }.map(name)
        let denied = names.filter { $0.last?.isDenied == true }.map { $0.reversed().map(\.lemma) }
        // "Without ads" names ads, and pinning those or "banner ads" would say they're wanted. Of "a weather app, not a news app", one is.
        func isDenied(_ name: [Words.Token]) -> Bool {
            let lemmas = name.reversed().map(\.lemma)
            return denied.contains { $0.starts(with: lemmas) || lemmas.starts(with: $0) }
        }
        var found: [Candidate] = []
        for run in names where !run.isEmpty && !isDenied(run) {
            // There's no track in "keep track".
            guard let first = run.first, let last = run.last, run.count > 1 || !last.isSaying, !run.allSatisfy({ Words.vague.contains($0.lower) || Words.partial.contains($0.lemma) }) else { continue }
            // "Dinner's ready" is about dinner. "At St. Mary's" is about St. Mary's.
            let isShortened = last.owner != last.lower && (last.text.first?.isLowercase == true || words.before(last, skipping: { _ in false })?.endsClause ?? true)
            let span = Span(first.span.start, last.span.end - first.span.start - (isShortened ? 2 : 0))
            guard span.length >= 3, span.length <= 30 else { continue }
            // "For solo hikers" says who it's for. "For beach cleanups" doesn't.
            let isTheirs = words.before(first, skipping: \.isDeterminer)?.lower == "for", isPerson = Vocabulary.isPerson(last) && (isTheirs || last.lower != last.lemma)
            let weight = min(Double(run.count), 2) + (isPerson && isTheirs ? 1 : 0) + (found.isEmpty ? 0.5 : 0) - Double(found.count) * 0.05
            let kind: Phrase.Kind = isPerson ? .person : found.isEmpty ? .subject : .detail
            found.append(Candidate(span: span, kind: kind, score: weight, symbol: Vocabulary.symbol(for: run, kind: kind)))
        }
        return found
    }

    /// A run of words without the ones at its ends that name nothing.
    private static func name(of run: [Words.Token]) -> [Words.Token] {
        var run = run
        while let last = run.last, !last.isNoun { run.removeLast() }
        // "The 9th" and "her 70th" are when, and name nothing.
        if let last = run.last, last.text.first?.isNumber == true, run.count == 1 || run[run.count - 2].owner != run[run.count - 2].lower { run.removeLast() }
        while let first = run.first, Words.vague.contains(first.lower) { run.removeFirst() }
        return run
    }

    // MARK: Success and time

    private static func outcomes(in words: Words) -> [Candidate] {
        var found: [Candidate] = []
        let time = budget(in: words) ?? deadline(in: words)
        if let time { found.append(Candidate(span: time, kind: .time, score: 5, symbol: "calendar")) }
        if let outcome = outcome(in: words, besides: time) { found.append(Candidate(span: outcome, kind: .outcome, score: 4, symbol: "flag.fill")) }
        for thing in things(in: words) where !found.contains(where: { $0.span.overlaps(thing.span) }) {
            let clause = words.tokens.prefix { $0.span.start <= thing.span.start }.reversed().prefix { !$0.isBreak }
            // How things are today isn't what they'd see, and neither is the bus that "nobody misses".
            guard !clause.contains(where: { $0.isUnwanted || $0.isNegation || $0.isNobody }) else { continue }
            found.append(Candidate(span: thing.span, kind: .detail, score: thing.score / 2, symbol: thing.symbol))
        }
        return found
    }

    /// How long they'd give it. The last length of time wins, since a second thought comes later.
    private static func budget(in words: Words) -> Span? {
        let length = /\b(?:an?|one|two|three|four|five|six|seven|eight|nine|ten|twelve|fifteen|twenty|thirty|forty|forty-five|fifty|sixty|ninety|a few|a couple of|several|half an?|\d+)(?:\h+(?:or|to)\h+(?:two|three|four|five|six|\d+))?(?:\h+(?:solid|full|whole|long|good|clear|free|spare|quiet|rainy|single))?\h+(secs?|seconds?|mins?|minutes?|hrs?|hours?|days?|evenings?|nights?|mornings?|afternoons?|weekends?|wks?|weeks?|fortnights?|months?|sprints?|yrs?|years?|mondays?|tuesdays?|wednesdays?|thursdays?|fridays?|saturdays?|sundays?)(?:\h+(?:an?|per|each|every)\h+(?:day|night|evening|week|weekend|month|year|(?:mon|tues|wednes|thurs|fri|satur|sun)day)|\h+of\h+(?:mornings|afternoons|evenings|nights|weekends|saturdays|sundays|work)|\h+or\h+(?:two|so))?\b/.ignoresCase()
        // "$20 a month" is a price, "twice a day" is how often, "7 years old" is how old somebody is and "a good night's sleep" is sleep.
        let rate = /(?:[$£€]\h?[\d.,]+|\b(?:dollars|pounds|euros|bucks|quid|cents|percent|once|twice|times))\h+$/.ignoresCase()
        let point = /^(?:['’]s|\h+(?:old|ago|later|early|earlier|late|apart|ahead|before|after|in\h+advance))\b/.ignoresCase()
        return words.text.matches(of: length).last { match in
            let span = words.text.span(match.range), said = words.tokens.filter { $0.span.overlaps(span) }
            let before = Array(words.tokens.prefix { $0.span.start < span.start }.reversed().prefix { !$0.isBreak })
            // "No more than two weekends" is still two weekends. "Not a weekend" isn't one.
            guard !said.contains(where: \.isUnwanted), before.first?.lower == "than" || !said.contains(where: \.isDenied) else { return false }
            guard words.text[..<match.range.lowerBound].firstMatch(of: rate) == nil, words.text[match.range.upperBound...].firstMatch(of: point) == nil else { return false }
            let unit = match.output.1.lowercased(), isRate = ["a day", "a night", "a week", "a month", "a year"].contains(match.output.0.lowercased()) && before.first?.isNoun == true
            return isGiven(before, isRate: isRate, isQuick: unit.hasPrefix("sec") || unit.hasPrefix("min"))
        }.map { words.text.span($0.range) }
    }

    /// Whether the words before a length of time, nearest first, give it that long. "Find a note in two hours" says how it works instead.
    private static func isGiven(_ before: [Words.Token], isRate: Bool, isQuick: Bool) -> Bool {
        guard let last = before.first, !["maybe", "perhaps", "probably"].contains(last.lower) else { return true }
        // "Nobody works two weekends in a row" gives nothing.
        guard !before.contains(where: { $0.isNobody && !Words.lacks.contains($0.lower) }) else { return false }
        guard let verb = before.first(where: { $0.isVerb && !$0.isNegation && !Words.helpers.contains($0.lower) }) else { return !isQuick }
        if Words.givingVerbs.contains(verb.lemma) { return true }
        // "One thing a day" is how often.
        if isRate { return false }
        // "It takes a week" is about the work, and "the median reply takes an hour" about the reply.
        let isAboutWork = !before.contains { $0.isNoun && !Words.vague.contains($0.lower) || ["he", "she", "they"].contains($0.lower) }
        return !isQuick && (Words.plainVerbs.contains(verb.lemma) || isAboutWork && Words.workingVerbs.contains(verb.lemma))
    }

    /// When it has to be done by, for someone who names a day rather than how long they'd give it.
    private static func deadline(in words: Words) -> Span? {
        let day = /\b(?:by|before|until|till)\h+(?:the\h+)?(?:end\h+of\h+)?(?:the\h+|this\h+|next\h+)?(?:\d{1,2}(?:st|nd|rd|th)?\h+(?:of\h+)?)?(?:(?:mon|tues|wednes|thurs|fri|satur|sun)day|(?:january|february|march|april|may|june|july|august|september|october|november|december)(?:\h+(?:the\h+)?\d{1,2}(?:st|nd|rd|th)?)?|spring|summer|autumn|fall|winter|christmas|easter|new\h+year|tomorrow|tonight|weekend|week|month|year|\d{1,2}(?:st|nd|rd|th))\b/.ignoresCase()
        return words.text.matches(of: day).map { words.text.span($0.range) }.first { span in
            !words.tokens.contains { $0.span.overlaps(span) && ($0.isUnwanted || $0.isDenied) }
        }
    }

    /// What would be seen to happen: the action after "can", or the first verb with what it acts on.
    private static func outcome(in words: Words, besides time: Span?) -> Span? {
        let all = words.tokens, able = all.firstIndex { ["can", "could", "able"].contains($0.lower) } ?? 0
        // "I can put in a sprint" is about the sprint.
        func givesTime(_ index: Int) -> Bool { Words.givingVerbs.contains(all[index].lemma) && all[index...].prefix { !$0.isBreak }.contains { time?.overlaps($0.span) ?? false } }
        let acts = all.indices.filter { isAct($0, in: all) && !givesTime($0) }
        guard let verb = acts.first(where: { $0 > able }) ?? acts.first else { return nil }
        let clause = (all[..<verb].lastIndex(where: \.isBreak) ?? -1) + 1, clauseEnd = (all[verb...].firstIndex { $0.isBreak && !Words.exceptions.contains($0.lower) } ?? all.count) - 1
        // "Nobody sits next to their ex" says the opposite without its "nobody", and "nobody opens a box" isn't what "until I say so" was said about.
        // In "someone I don't know buys a bowl", though, it's the knowing that's denied.
        if let start = all[clause..<verb].firstIndex(where: { $0.isNegation || $0.isNobody }), !all[start..<verb].contains(where: { $0.lemma == "know" }) { return span(from: start, to: clauseEnd, of: all, within: longest) }
        if let end = end(of: verb, in: all, before: time) { return end > verb ? span(from: verb, to: end, of: all, within: 34) : nil }
        // Everything in "we go a month without a row" is in the "without".
        return all[verb...clauseEnd].prefix(6).contains { $0.lower == "without" } ? span(from: verb, to: clauseEnd, of: all, within: longest) : nil
    }

    /// The most a pin can say when nothing can be left out of it.
    private static let longest = 56

    private static func span(from start: Int, to end: Int, of all: [Words.Token], within longest: Int) -> Span? {
        let length = all[end].span.end - all[start].span.start
        return length <= longest ? Span(all[start].span.start, length) : nil
    }

    /// Whether the word at `index` says something that would be seen to happen.
    private static func isAct(_ index: Int, in all: [Words.Token]) -> Bool {
        let word = all[index], last = index > 0 ? all[index - 1] : nil, next = index + 1 < all.count ? all[index + 1] : nil
        // "Has" says little, except in "nobody has to phone".
        let clause = all[..<index].reversed().prefix { !$0.isBreak }
        guard word.isVerb, !word.isNegation, !word.isUnwanted, !clause.contains(where: { ["mind", "care"].contains($0.lemma) }), !Words.plainVerbs.contains(word.lemma) || clause.contains(where: { $0.isNobody || $0.lower == "no" }) else { return false }
        // "Customers keep ringing me" is what happens now, unless it's "when they keep coming back". "Up to speed" has nothing to do with speeding.
        let isKept = word.lemma == "keep" && next?.lower.hasSuffix("ing") == true || last?.lemma == "keep" && word.lower.hasSuffix("ing")
        if isKept && !clause.contains(where: { ["if", "when", "because", "that"].contains($0.lower) }) || last?.lower == "to" && index > 1 && all[index - 2].lower == "up" { return false }
        // "Go to sleep" isn't what would be seen to happen in "they want it every night before they go to sleep".
        return !all[..<index].reversed().prefix { !$0.endsClause && $0.text != "," }.contains { Words.asides.contains($0.lower) }
    }

    /// Where the action that starts with `verb` can end, or nil when what fits would stop in the middle of a thought.
    private static func end(of verb: Int, in all: [Words.Token], before time: Span?) -> Int? {
        var end = verb, isWhole = false, link: Int?
        for index in all.indices.dropFirst(verb + 1).prefix(7) {
            if Words.links.contains(all[index].lower) {
                // "Takes them" says little. "Takes them on time" says what would be seen.
                if all[verb...end].contains(where: \.isNoun) { isWhole = true }
                link = link ?? index
            }
            if time.map(all[index].span.overlaps) ?? false {
                while end > verb, !all[end].canEnd { end -= 1 }
                return end
            }
            if isWhole || all[index].isBreak || all[index].lower == "instead" { isWhole = true; break }
            // It looked this far only to see whether the thought was over.
            if index > verb + 6 { break }
            end = index
        }
        if end + 1 == all.count { isWhole = true }
        // "Plays back twice without touching the" stops in the middle of what's extra, so none of that is kept.
        if let link, !isWhole || all[end].span.end - all[verb].span.start > 34 {
            end = link - 1
            // "Ask me" says nothing without the rest of "ask me to read it again".
            guard all[verb...end].contains(where: { $0.isNoun || $0.isDescriber || $0.tag == .adverb }) else { return nil }
        } else if !isWhole {
            // Nor can it stop at the "who" of "a story about a knight who", or partway through a run of nouns.
            while end > verb, !all[end].canEnd { end -= 1 }
            if all[end + 1].isNoun { return nil }
        }
        guard end + 1 < all.count, Words.links.contains(all[end + 1].lower) else { return end }
        // "Leave the house four minutes" is waiting for its "before it's due".
        if ["before", "after"].contains(all[end + 1].lower), let last = all[verb...end].lastIndex(where: { !$0.isDeterminer && !Words.partial.contains($0.lemma) }), last > verb, all[last].canEnd { end = last }
        // "See what 3 nights" says nothing without "in a row do to me", nor "go a month" without "without a row".
        let kept = all[(verb + 1)..<(end + 1)], asking = kept.firstIndex { ["what", "how", "why", "who", "whose", "whether"].contains($0.lower) }
        let isUnasked = asking.map { !kept[$0...].contains(where: \.isVerb) } ?? false
        let isOnlyTime = all[end + 1].lower == "without" && kept.allSatisfy { $0.isDeterminer || $0.isDescriber || Words.partial.contains($0.lemma) }
        return isUnasked || isOnlyTime ? nil : end
    }

    // MARK: Limits

    /// One forbidden action, and the word that forbids it.
    struct Limit {
        /// The first word of what has to be said with it: the word that forbids, or whom or when it's about.
        let opening: Int
        let negation: Int
        let action: ArraySlice<Words.Token>
        /// Its place among the actions that word forbids.
        let place: Int

        /// The action without what's extra to it, as "share it" is without "with friends".
        var core: ArraySlice<Words.Token> {
            action[..<(action.indices.dropFirst(2).first { Words.links.contains(action[$0].lower) } ?? action.endIndex)]
        }

        /// What stands for it. What's extra counts only when the action itself has no picture, as in "bother me with
        /// notifications". "Tell me what to buy" is all about the telling.
        var barrier: Vocabulary.Barrier {
            let own = Vocabulary.barrier(for: Array(core))
            return own == Vocabulary.unknown && !["what", "how", "where", "who"].contains(core.last?.lower) ? Vocabulary.barrier(for: Array(action)) : own
        }
    }

    /// Everything that's forbidden, in the order it was said.
    static func limits(in words: Words) -> [Limit] {
        let all = words.tokens
        var found: [Limit] = [], index = 0
        guard !words.isNothing else { return found }
        while index < all.count {
            guard words.forbids(at: index), let opening = opening(before: index, after: found.last?.action.endIndex ?? 0, in: words) else { index += 1; continue }
            let actions = actions(in: all[(index + 1)...].prefix { !$0.endsClause }, after: all[index].lower), end = actions.last?.endIndex ?? index + 1
            if !words.isTakenBack(at: end) {
                for (place, action) in actions.enumerated() { found.append(Limit(opening: opening, negation: index, action: action, place: place)) }
            }
            index = end
        }
        return found
    }

    /// What a negative clause forbids. "Never share my location or interrupt a hike" is two limits. "Never share it with
    /// friends or family" is one, and stays whole, since "never family" is nothing anyone said.
    private static func actions(in clause: ArraySlice<Words.Token>, after negation: String) -> [ArraySlice<Words.Token>] {
        var pieces: [ArraySlice<Words.Token>] = [], start = clause.startIndex, end = clause.endIndex
        for index in clause.indices {
            let word = clause[index].lower, rest = clause[(index + 1)...], previous = index > clause.startIndex ? clause[index - 1].lower : negation
            // "So nobody has to" gives a reason. "Until I say so", "anyone but me" and "because of a dead battery" are still the limit.
            let isReason = word == "but" && !Words.anyones.contains(previous) || word == "because" && rest.first?.lower != "of" || word == "so" && !rest.isEmpty
            // "Never email me, actually emails are fine" takes it back.
            let isSecondThought = word == "," && ["actually", "wait", "sorry"].contains(rest.first?.lower)
            if isReason || isSecondThought || clause[index].isNegation && startsAnother(at: index, in: clause) { end = index; break }
            guard Words.joins.contains(word), let next = rest.first, !Words.joins.contains(next.lower) else { continue }
            let piece = clause[start..<index], isAction = next.isVerb && hasObject(piece)
            // "Never take sides, and if I hide something" is on to something else, unless there was an "if" before.
            if word == "and", Words.clauseOpeners.contains(next.lower), !piece.contains(where: { $0.lower == next.lower }) { end = index; break }
            if Words.exceptions.contains(next.lower) { continue }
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

    /// Whether a "no" or a "not" goes on to another limit, as in "no ads, no accounts". In "never take an order we can't fill" it's part of the one.
    private static func startsAnother(at index: Int, in clause: ArraySlice<Words.Token>) -> Bool {
        let word = clause[index].lower
        guard index > clause.startIndex, !Words.exceptions.contains(word) else { return false }
        let previous = clause[index - 1], next = index + 1 < clause.endIndex ? clause[index + 1].lower : ""
        // "Whether or not it saved" and "never throw one away, not even a blurry one" go on with what was said.
        if Words.joins.contains(previous.lower) { return word != "not" || previous.lower != "or" && next != "even" }
        // Someone who's talking may leave out the comma.
        return ["no", "never"].contains(word) && (previous.isNoun || previous.isDescriber)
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
        if let first = rest.first, Words.subjects.contains(first.lower) || ["always", "please", "just"].contains(first.lower) { return true }
        let after = rest.drop { $0.isDeterminer || $0.isDescriber || $0.isNoun }
        return after.count < rest.count && (after.first.map { $0.lower == "must" || Words.plainVerbs.contains($0.lemma) } ?? false)
    }

    /// Where a limit starts. "Volunteers under 18 can't sign up" is only about them and "at night, it must never ring" only
    /// about the night, so they start there, while "it must never" starts at the "never". It's nil when what's denied is no
    /// limit but when or why something holds, as in "if there's no signal, save it".
    private static func opening(before negation: Int, after last: Int, in words: Words) -> Int? {
        let all = words.tokens
        let sentence = (all[..<negation].lastIndex { $0.endsClause || ["but", "so"].contains($0.lower) } ?? -1) + 1
        if let first = all[sentence..<negation].first, Words.conditions.contains(first.lower), all[sentence..<negation].contains(where: { $0.text == "," }) {
            // The next limit after "at night, it must never ring" may be only about the night too, and there's no telling.
            return last > sentence ? nil : sentence
        }
        var start = (all[sentence..<negation].lastIndex { $0.text == "," || $0.lower == "because" } ?? sentence - 1) + 1
        // "I love it and my photos never leave" has a whole clause before the one that matters.
        if let join = all[start..<negation].lastIndex(where: { $0.lower == "and" }), join == negation - 1 || all[start..<join].contains(where: \.isVerb) { start = join + 1 }
        if start < negation, all[start].lower == "and" { start += 1 }
        let own = all[start..<negation]
        if start > 0, all[start - 1].lower == "because" || all[start - 1].lower == "so" && words.isPurpose(at: negation) { return nil }
        if let first = own.first, Words.clauseOpeners.contains(first.lower) {
            // "When it's dark it must never flash" has its condition whole. In "when it can't connect" there's nothing but the condition.
            guard let verb = own.dropFirst().firstIndex(where: { $0.isVerb || $0.lower.contains("'") }) else { return nil }
            return all[negation].isNobody || own[(verb + 1)...].contains { $0.isNoun || $0.tag == .pronoun } ? start : nil
        }
        // What it's about goes without saying only when that's the thing itself, or whoever is talking.
        let place = own.lastIndex { $0.isNoun || $0.tag == .pronoun }, subject = place.map { all[$0] }
        let isItself = subject.map { Words.itself.contains($0.lower) || $0.isNoun && Words.vague.contains($0.lower) && !Vocabulary.isPerson($0) || $0.lower == "there" && all[negation].lower == "no" } ?? true
        // "She doesn't have a phone" is about her, and nothing it could do.
        let isSomeone = subject.map { ["he", "she", "they"].contains($0.lower) || Vocabulary.isPerson($0) } ?? false
        if ["don't", "doesn't", "didn't", "isn't", "aren't", "hasn't", "haven't"].contains(all[negation].lower), isSomeone || subject != nil && ["have", "own"].contains(all[negation + 1].lemma) && subject?.lower != "it" { return nil }
        // In "the way it looks must never change", "it" is only part of what it's about.
        let isPart = !["no", "without"].contains(all[negation].lower) && place.map { own[($0 + 1)...].contains { $0.isVerb && !Words.helpers.contains($0.lower) } } ?? false
        if !isItself || isPart || own.contains(where: { $0.isVerb && !Words.plainVerbs.contains($0.lemma) && !Words.helpers.contains($0.lower) }) { return start }
        // "Must not" isn't said without its "must", nor "no circumstances" without its "under".
        let isShort = all[negation].lower == "not" && own.last?.isVerb == true || all[negation].lower == "no" && own.last.map { ["under", "at", "on", "in", "by"].contains($0.lower) } ?? false
        return isShort ? negation - 1 : negation
    }

    /// A limit's pin. It says the whole clause, and a clause too long for a pin doesn't get one: part of a limit is a different limit.
    private static func candidate(for limit: Limit, in words: Words) -> Candidate? {
        let all = words.tokens, action = limit.action, opening = all[limit.opening].span.start
        guard let first = action.first, let last = action.last, let no = words.text.text(at: Span(opening, all[limit.negation].span.end - opening)),
              let said = words.text.text(at: Span(first.span.start, last.span.end - first.span.start)) else { return nil }
        // The ellipsis stands for the limits in between, which have pins of their own.
        let label = no.capitalizedFirst + (limit.place == 0 ? " " : " … ") + said
        guard label.count <= longest else { return nil }
        // What's coloured is the action, with its exception when it has one and without the rest.
        let isExcepted = action.contains { Words.exceptions.contains($0.lower) || $0.lower == "but" }
        let end = isExcepted ? last : limit.core.last ?? last
        return Candidate(
            span: Span(opening, last.span.end - opening), kind: .limit, score: 3 - Double(limit.place) * 0.1, symbol: limit.barrier.symbol,
            label: label, negation: all[limit.negation].span, action: Span(first.span.start, end.span.end - first.span.start)
        )
    }
}
