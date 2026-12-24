import Foundation
import Testing
@testable import StudioCore

func labels(_ text: String, _ role: Role?) -> [String] { PhraseFinder.find(in: text, role: role).map(\.label) }

/// Answers about nothing like a trail, to hold the finder and the scenes to what was said.
let projects: [(idea: String, success: String, limits: String)] = [
    ("A practice log for amateur violinists that marks the hard bars.", "I can hear the marked bar play back twice. Give it three evenings.", "Never share a recording. It must not play sound at night."),
    ("Something that tells renters which bills are due this week.", "Nobody in the apartment pays a bill late. A weekend.", "It can't touch the bank account or send reminders after nine."),
    ("Command line tool for reviewing database migrations", "A reviewer catches a locking migration before deploy. 6 hours.", "No writes to production."),
    ("I want to know when my sourdough is ready.", "The bread comes out right.", "Don't wake the baby."),
]

@Suite("Finding phrases")
struct FindingPhrases {
    @Test("reads the Trail Journal the way it was drawn")
    func trail() {
        #expect(labels(Demo.answers[0], .idea) == ["trail journal", "solo hikers", "voice notes"])
        #expect(labels(Demo.answers[1], .success).contains("two weekends"))
        #expect(labels(Demo.answers[1], .success).contains("find my way back"))
    }

    @Test("every phrase is the person's own words, and none overlap", arguments: projects.indices)
    func verbatim(_ index: Int) {
        let project = projects[index]
        for (text, role) in zip([project.idea, project.success, project.limits], Role.allCases) {
            let found = PhraseFinder.find(in: text, role: role)
            #expect(found.count <= 3)
            for phrase in found {
                #expect(text.text(at: phrase.span) != nil)
                if phrase.kind != .limit { #expect(text.text(at: phrase.span) == phrase.label) }
            }
            for (a, b) in zip(found, found.dropFirst()) where a.kind != .limit { #expect(!a.span.overlaps(b.span)) }
        }
    }

    @Test("a limit is never pinned without the word that forbids it")
    func negation() throws {
        let found = PhraseFinder.find(in: Demo.answers[2], role: .boundaries)
        #expect(found.map(\.label) == ["Never share my location", "Never … interrupt a hike with a notification"])
        for phrase in found {
            #expect(try #require(Demo.answers[2].text(at: phrase.span)).hasPrefix("never"))
            #expect(Demo.answers[2].text(at: try #require(phrase.negation)) == "never")
        }
        #expect(PhraseFinder.find(in: "Share my location. Interrupt a hike.", role: .boundaries).isEmpty)
        for project in projects {
            for phrase in PhraseFinder.find(in: project.limits, role: .boundaries) { #expect(phrase.negation != nil) }
        }
    }

    @Test("a limit keeps its exception, in its pin and in the scene's title")
    func exceptions() {
        #expect(labels("It must never share a recording without asking, and never delete a take.", .boundaries) == ["Never share a recording without asking", "Never delete a take"])
        #expect(labels("Don't publish anything until I say so.", .boundaries) == ["Don't publish anything until I say so"])
        #expect(labels("Never post, unless I approve it.", .boundaries) == ["Never post, unless I approve it"])
        #expect(labels("It has to work without an account.", .boundaries) == ["Without an account"])
        // Part of a limit would be a different limit, so one that's too long for a pin gets none.
        #expect(labels("Never send what I wrote to any of the companies that supply the maps, the weather or the trail reports.", .boundaries).allSatisfy { !$0.contains("companies that") })
        let music = ReadingScenes.interview(("A practice tool for guitarists.", "It plays back.", "It must never share a recording without asking."))
        #expect(Story.read(music)[2].heading == .quote("It must never share a recording without asking."))
        let maps = ReadingScenes.interview(("A map.", "It works.", "Whatever happens on the way there or back, it must never share a recording without asking."))
        #expect(Story.read(maps)[2].heading == .quote("Never share a recording without asking"))
    }

    @Test("a limit is split only where each part forbids something by itself", arguments: [
        ("It can't touch the bank account or send reminders after nine.", ["Can't touch the bank account", "Can't … send reminders after nine"]),
        ("Don't share my location, sell my data or show ads.", ["Don't share my location", "Don't … sell my data", "Don't … show ads"]),
        // "Never family" and "never delete" would be limits nobody set.
        ("Never share my location with friends or family.", ["Never share my location with friends or family"]),
        ("Never delete or overwrite a file.", ["Never delete or overwrite a file"]),
        ("No ads, tracking or accounts.", ["No ads, tracking or accounts"]),
        ("Never ask me to pay or share it.", ["Never ask me to pay or share it"]),
        // Whom it's about is part of it.
        ("Volunteers under 18 can't sign up without a parent.", ["Volunteers under 18 can't sign up without a parent"]),
        ("My data never leaves my laptop.", ["My data never leaves my laptop"]),
        ("I love it and my photos never leave the phone.", ["My photos never leave the phone"]),
        ("The app must not play sound at night.", ["Must not play sound at night"]),
        // What comes after isn't forbidden at all.
        ("Don't show ads and keep it simple.", ["Don't show ads"]),
        ("Don't show ads, keep it simple, and let me export to CSV or PDF.", ["Don't show ads"]),
        ("Don't show ads, and I want it to be fast.", ["Don't show ads"]),
        ("Never share my data and the app must be fast.", ["Never share my data"]),
        // Each line is a limit, with or without a stop.
        ("No ads\nNo accounts\nNever sell my data", ["No ads", "No accounts", "Never sell my data"]),
        ("Dont share my notes. Dont sync.", ["Dont share my notes", "Dont sync"]),
        // Nothing's forbidden here.
        ("It's not only for me. I don't mind ads. I'm not sure yet.", []),
        ("It's not a big deal if it's slow. It doesn't have to sync.", []),
        ("If there's no signal, save it for later. It must always sync.", []),
    ])
    func splitting(_ text: String, _ expected: [String]) {
        #expect(labels(text, .boundaries) == expected)
    }

    @Test("a limit is pinned with whom, what and when it's about, or it would be another limit", arguments: [
        ("Never share my readings with anyone but my doctor.", ["Never share my readings with anyone but my doctor"]),
        ("Never take an order we can't fill. It can't charge a card twice.", ["Never take an order we can't fill", "Can't charge a card twice"]),
        ("He must never see my other appointments.", ["He must never see my other appointments"]),
        ("At night, it must never make a sound.", ["At night, it must never make a sound"]),
        ("While we're voting nobody should see the results.", ["While we're voting nobody should see the results"]),
        // What's taken back in the next breath isn't a limit at all.
        ("don't send emails, actually emails are fine, just no texts", ["No texts"]),
        ("Never show anyone's exact location. Except to friends I've picked.", []),
    ])
    func wholeLimits(_ text: String, _ expected: [String]) {
        #expect(labels(text, .boundaries) == expected)
    }

    @Test("a word is never cut, and a pin never ends in the middle of a thought", arguments: [
        ("A two-person team wants a sign-in page.", Role.idea, ["two-person team", "sign-in page"]),
        ("Let volunteers sign up for beach cleanups", .idea, ["volunteers", "beach cleanups"]),
        ("A museum guide that whispers.", .idea, ["museum guide"]),
        ("Everyone pays their share in two taps. 3 days", .success, ["pays their share", "taps", "3 days"]),
        ("He takes them on time and I stop calling.", .success, ["takes them on time"]),
        ("A marked phrase plays back twice without touching the screen. Three evenings.", .success, ["marked phrase", "plays back twice", "Three evenings"]),
        ("Nobody gets logged out mid-form. A month of evenings.", .success, ["Nobody gets logged out mid-form", "A month of evenings"]),
        ("I write a story about a knight who is going on a quest.", .success, ["write a story about a knight", "quest"]),
        ("They ask me to read it again tomorrow night.", .success, ["tomorrow night"]),
        ("It syncs automatically whenever I come back home from a long trip.", .success, ["syncs automatically", "long trip"]),
        // What happens beside it isn't what would be seen to happen.
        ("My kids want it every night before they go to sleep in their own beds.", .success, ["kids", "night", "beds"]),
        ("He takes them on the same day of every week for the whole of the year.", .success, []),
        ("Before I leave the house, I check the list.", .success, ["house", "check the list"]),
        ("It shows the total monthly grocery delivery budget overview.", .success, []),
        // Names keep all their parts.
        ("A rota for St. Luke's hospice.", .idea, ["rota", "St. Luke's hospice"]),
        ("A D&D campaign tracker.", .idea, ["D&D campaign tracker"]),
        ("A thing for my brother's market stall.", .idea, ["brother's market stall"]),
        // How things are now, or what failing would be, is nothing they'd like to see.
        ("Right now reviews sit for a week. By the summer they don't.", .success, ["By the summer"]),
        ("Failure would be people forgetting their pills.", .success, []),
    ])
    func wholeWords(_ text: String, _ role: Role, _ expected: [String]) {
        #expect(labels(text, role) == expected)
    }

    @Test("no pin goes over from one line to the next", arguments: ["A place for self-\nservice kiosks", "I finish the book in two\nweeks go by", "Never share\nmy notes", "A map of\nSt.\nMary's walks", "By the end of\nMarch"])
    func lines(_ text: String) {
        for role in Role.allCases { #expect(labels(text, role).allSatisfy { !$0.contains(where: \.isNewline) }) }
    }

    @Test("what wouldn't happen is pinned with the word that says so", arguments: [
        ("Everyone has a seat and nobody sits next to their ex.", ["seat", "nobody sits next to their ex"]),
        ("Nobody in the apartment pays a bill late.", ["Nobody in the apartment pays a bill late"]),
        ("No one misses a shift.", ["No one misses a shift"]),
        ("Not one plant dies this summer.", ["Not one plant dies this summer"]),
        ("I never lose a receipt again.", ["never lose a receipt again"]),
        ("It doesn't crash on the train.", ["doesn't crash on the train"]),
        // It would be another promise without its exception, so one that's too long gets no pin.
        ("Nobody opens a box until I say so.", ["Nobody opens a box until I say so"]),
        ("Nobody shares a photo on the wall of the kitchen until the whole family has said that they like it.", []),
        // Whom that's said of comes before it, and somebody else can do the next thing.
        ("Nobody calls me, and I find my notes.", ["Nobody calls me", "notes"]),
        ("It works without internet, and I find my notes.", ["find my notes"]),
        ("My dad didn't miss a dose all month.", ["dad", "didn't miss a dose all month"]),
        ("Fewer patients miss their appointments.", ["Fewer patients miss their appointments"]),
        ("Nobody's left standing in a car park at 6am.", ["Nobody's left standing in a car park at 6am"]),
        ("I couldn't burn the house down if I tried.", ["couldn't burn the house down if I tried"]),
        ("We go a month without a row about pickups.", ["go a month without a row about pickups"]),
    ])
    func denied(_ success: String, _ expected: [String]) {
        #expect(labels(success, .success) == expected)
    }

    @Test("something said to be missing is never pinned or drawn as if it were there", arguments: [
        ("A notes app without a subscription.", ["notes app"], "note.text"), ("No more spreadsheets for our budget.", ["budget"], "creditcard.fill"), ("Not a calendar, a clock.", ["clock"], "timer"),
        ("A garden planner with no ads and no accounts.", ["garden planner"], "leaf.fill"), ("Instead of a spreadsheet, a map of my allotment.", ["map", "allotment"], "map.fill"),
        // Only one of the two apps is denied. Every kind of ad is.
        ("A weather app, not a news app.", ["weather app"], "cloud.sun.fill"), ("A forum without ads. Banner ads are the worst.", ["forum"], "bubble.left.and.bubble.right.fill"),
        // What they'd hate to lose is just what it's about.
        ("I don't want to lose my dad's stories.", ["dad's stories"], "book.fill"),
    ])
    func missing(_ idea: String, _ expected: [String], _ symbol: String) {
        #expect(labels(idea, .idea) == expected)
        #expect(Story.read(ReadingScenes.interview((idea, "It works.", "No."))).first?.object?.symbol == symbol)
    }

    @Test("a day it's needed by is time too, and a length of time says more", arguments: [
        ("You have until Friday.", "until Friday"), ("I send the cards before December 15th.", "before December 15th"), ("Done by Friday.", "by Friday"), ("It ships before Christmas.", "before Christmas"), ("I have a draft by the end of next month.", "by the end of next month"), ("Three evenings, by Friday.", "Three evenings"),
    ])
    func deadlines(_ success: String, _ time: String) {
        #expect(PhraseFinder.find(in: success, role: .success).filter { $0.kind == .time }.map(\.label) == [time])
    }

    @Test("someone is pinned as a person only when they are one", arguments: [
        ("A practice log for amateur violinists.", true), ("Something that tells renters which bills are due.", true), ("Let volunteers sign up for beach cleanups", true), ("A robot that folds laundry for lazy people.", true),
        ("A cooking timer for soups.", false), ("A menu for winter.", false), ("A device driver for old scanners.", false), ("An RSS reader that forgets.", false),
    ])
    func people(_ idea: String, _ isAboutSomeone: Bool) {
        #expect(PhraseFinder.find(in: idea, role: .idea).contains { $0.kind == .person } == isAboutSomeone)
        #expect((Story.read(ReadingScenes.interview((idea, "It works.", "No.")))[0].figure == .person) == isAboutSomeone)
    }

    @Test("what's struck out is the act, not a thing that sounds like one")
    func barriers() {
        func struck(_ limits: String) -> [String] { Story.read(ReadingScenes.interview(("A diary.", "It works.", limits)))[2].barriers.map(\.symbol) }
        #expect(struck("Never share his health records.") == ["paperplane.fill"])
        #expect(struck("Never record my voice.") == ["mic.slash.fill"])
        #expect(struck("Never share my location or play sound.") == ["location.slash.fill", "speaker.slash.fill"])
        // Whoever forbids nothing has nothing struck out, which isn't the same as not having said.
        for nothing in ["Nothing.", "None", "Nothing comes to mind."] {
            #expect(struck(nothing).isEmpty)
            #expect(Story.read(ReadingScenes.interview(("A diary.", "It works.", nothing)))[2].isAnswered)
        }
        #expect(struck("Nothing should ever be deleted.") == ["trash.slash.fill"])
        // The picture of what it must do, struck out, would say the opposite. A raised hand says only that there's a limit.
        for limit in ["It must never stop listening.", "I can't miss a notification.", "Never leave the oven on.", "I don't mind ads as long as it's free.", "It must always sync."] {
            #expect(struck(limit) == [Vocabulary.unknown.symbol], "\(limit)")
        }
        // "Share my location" is what someone says who was asked what it must never do.
        #expect(struck("Share my location with anyone.") == ["location.slash.fill"])
        // Every one is struck out exactly once: by the symbol itself, or by a stroke drawn over it.
        for barrier in Vocabulary.barriers { #expect(Vocabulary.needsStroke(barrier.symbol) != barrier.symbol.contains("slash"), "\(barrier.symbol)") }
        #expect(!Vocabulary.needsStroke(Vocabulary.unknown.symbol))
    }

    @Test("reads only English, and finds nothing in the rest rather than something wrong", arguments: [
        "Una app para recordar mis medicinas cada mañana.", "Ein Tagebuch für Wanderer, das meine Stimme aufnimmt.", "Une application pour suivre mes plantes.", "ランニングの記録をつけるアプリ", "No compartir mi ubicación.",
    ])
    func otherLanguages(_ text: String) {
        for role in Role.allCases { #expect(PhraseFinder.find(in: text, role: role).isEmpty) }
        let stories = Story.read(ReadingScenes.interview((text, text, text)))
        #expect(stories.allSatisfy { $0.object == nil && $0.figure == .none && $0.setting == .hills })
        // It's still theirs to read, and what they won't have is still drawn, with no claim about what it is.
        #expect(stories[0].heading == .quote(text) || stories[0].heading == .question(Role.idea.intake.text))
        #expect(stories[2].barriers == [Vocabulary.Barrier(symbol: "hand.raised.fill", needsStroke: false)])
    }

    @Test("a time budget is the longer stretch, not how fast something should be")
    func budget() {
        #expect(labels("Find any note in two seconds. A few weekends of work.", .success).contains("A few weekends of work"))
        #expect(labels("The median reply takes under an hour. A weekend or two.", .success) == ["median reply", "takes under an hour", "A weekend or two"])
        #expect(labels("A reviewer catches it before deploy. 6 hours.", .success).contains("6 hours"))
        // Nor is it how often something happens, or when.
        func time(_ success: String) -> [String] { PhraseFinder.find(in: success, role: .success).filter { $0.kind == .time }.map(\.label) }
        #expect(time("Nobody works two weekends in a row. A fortnight.") == ["A fortnight"])
        #expect(time("Give it three months. My first customer shows up on a weekend.") == ["three months"])
        #expect(time("I spend an hour a week on it.") == ["an hour a week"])
    }

    @Test("a pin holds its place as more is said, and grows when its phrase does")
    func stable() {
        var interview = Interview()
        // As the app does it: each new hypothesis is written, then looked through, keeping what still stands.
        for said in ["I’m imagining", "I’m imagining a trail", "I’m imagining a trail journal for solo", "I’m imagining a trail journal for solo hikers.", Demo.answers[0]] {
            interview.write(said, to: 0)
            let answer = interview.answers[0]
            interview.pin(PhraseFinder.find(in: said, role: .idea, keeping: answer.phrases), to: 0, revision: answer.revision)
            if said.contains("trail") { #expect(interview.answers[0].phrase(at: 0)?.label.hasPrefix("trail") == true) }
        }
        #expect(interview.answers[0].phrases.map(\.label) == ["trail journal", "solo hikers", "voice notes"])
    }

    @Test("says nothing about an answer that gives it nothing")
    func nothing() {
        #expect(PhraseFinder.find(in: "", role: .idea).isEmpty)
        #expect(PhraseFinder.find(in: "Something for someone.", role: .idea).isEmpty)
    }
}

@Suite("Reading the scenes")
struct ReadingScenes {
    static func interview(_ project: (idea: String, success: String, limits: String)) -> Interview {
        var interview = Interview()
        for (text, role) in zip([project.idea, project.success, project.limits], Role.allCases) {
            interview.write(text, to: role.rawValue)
            interview.pin(PhraseFinder.find(in: text, role: role), to: role.rawValue, revision: 1)
        }
        return interview
    }

    @Test("only the Trail Journal gets a hiker, unless someone's idea is about a trail", arguments: projects.indices)
    func noHikers(_ index: Int) {
        for story in Story.read(Self.interview(projects[index])) {
            #expect(story.figure != .hiker)
            #expect(story.setting != .trail)
        }
        let trail = Story.read(Self.interview(("A checklist for winter camping with beginners.", "One night out.", "No ads.")))
        #expect(trail[0].setting == .trail)
    }

    @Test("a short answer's first sentence is its title, whole", arguments: [
        ("A story about a pirate who finds a lost island. It's for my kids.", "A story about a pirate who finds a lost island."), ("A robot that folds laundry for lazy people.", "A robot that folds laundry for lazy people."), ("pizza", "Pizza"),
        ("A practice log for amateur violinists that marks the hard bars and forgets the rest.", "Practice log"),
    ])
    func wholeSentences(_ idea: String, _ title: String) {
        #expect(Story.read(Self.interview((idea, "It works.", "No.")))[0].heading == .quote(title))
    }

    @Test("a heading is their words or the question, never something made up", arguments: projects.indices)
    func headings(_ index: Int) {
        let interview = Self.interview(projects[index])
        for (story, answer) in zip(Story.read(interview), interview.answers) {
            switch story.heading {
            case .quote(let words):
                let said = words.replacingOccurrences(of: "…", with: "").split(separator: " ").map { $0.lowercased() }
                for word in said { #expect(answer.text.lowercased().contains(word)) }
            case .question(let text): #expect(text == story.role.intake.text)
            case .authored: Issue.record("A person's own idea was given a written heading.")
            }
        }
    }

    @Test("a title never says the opposite of what they meant", arguments: [
        // It isn't a task list, it mustn't share anything, and friends are the exception.
        (Role.idea, "I'm not after a task list. I want to remember decisions."), (.idea, "I don't want another calendar."),
        (.success, "Right now reviews sit for a week. By the summer they don't."), (.success, "Failure would be people forgetting their pills."),
        (.boundaries, "Share my location with anyone."), (.boundaries, "Never show anyone's exact location. Except to friends I've picked."),
    ])
    func opposite(_ role: Role, _ answer: String) {
        var answers = ["A diary.", "It works.", "No ads."]
        answers[role.rawValue] = answer
        #expect(Story.read(Self.interview((answers[0], answers[1], answers[2])))[role.rawValue].heading == .question(role.intake.text))
    }

    @Test("a title says what's wrong today when that's what it's for", arguments: ["I can't keep up with the laundry.", "No more running out of milk.", "I don't want to phone anyone.", "Something that doesn't nag my kids."])
    func grievances(_ idea: String) {
        #expect(Story.read(Self.interview((idea, "It works.", "No.")))[0].heading == .quote(idea))
    }

    @Test("the object is something they named, and stays through all three")
    func objects() {
        #expect(Story.read(Self.interview(projects[1])).map(\.object?.symbol) == Array(repeating: "creditcard.fill", count: 3))
        #expect(Story.read(Self.interview(projects[2])).first?.object?.symbol == "terminal.fill")
        #expect(Story.read(Self.interview(("I want an easier morning.", "I leave on time.", "No."))).first?.object == nil)
    }

    @Test("a word calls up a picture only in its everyday sense", arguments: [
        ("An audit trail for admins, so we know who changed what.", nil),
        ("A boot camp planner for new hires.", nil),
        ("I want to book a table without calling.", nil),
        ("Of course it has to be quick, in order to help.", nil),
        ("A third-party widget for parsing dates.", nil),
        ("Take care of what I forget.", nil),
        ("An event bus for microservices.", nil),
        ("A test runner that shows what broke.", nil),
        ("A random forest that explains itself.", nil),
        ("An alert for interest rate hikes.", nil),
        ("A calculator for a rent hike.", nil),
        ("A script that restarts our servers.", nil),
        ("Letters to my future self.", nil),
        ("A thing for my brother's market stall.", nil),
        ("An app for hiking with dogs.", "figure.hiking"),
        ("A cooking timer for soups.", "fork.knife"),
        ("Something for gardening in small spaces.", "leaf.fill"),
        ("A painting app for kids.", "paintpalette.fill"),
        ("A quiet inbox for tired nurses.", "envelope.fill"),
        ("Keep track of which plants need water.", "leaf.fill"),
        ("A reading log for my daughter's class.", "book.fill"),
        ("A bug tracker for a two-person team.", "terminal.fill"),
    ])
    func everydaySense(_ idea: String, _ symbol: String?) {
        #expect(Story.read(Self.interview((idea, "It works.", "No."))).first?.object?.symbol == symbol)
    }

    @Test("a place is drawn only when it's plainly where it happens", arguments: [
        ("An audit trail for admins.", Vocabulary.Setting.hills), ("A boot camp planner for new hires.", .hills), ("A random forest that explains itself.", .hills), ("An alert for interest rate hikes.", .hills), ("A calculator for a rent hike.", .hills),
        ("An event bus for microservices.", .hills), ("A back office tool for clerks.", .hills), ("A trail of every edit.", .hills),
        ("A hiking app.", .trail), ("Trail conditions for mountain passes.", .trail), ("A checklist for winter camping.", .trail),
        ("Something for my commute.", .city), ("Which street has the next bus.", .city),
    ])
    func places(_ idea: String, _ setting: Vocabulary.Setting) {
        let stories = Story.read(Self.interview((idea, "It works.", "No.")))
        #expect(stories.allSatisfy { $0.setting == setting && ($0.figure != .hiker || setting == .trail) })
    }

    @Test("an unanswered question shows itself and no picture of a limit")
    func unanswered() {
        let stories = Story.read(Interview())
        #expect(stories.map(\.heading) == Role.allCases.map { .question($0.intake.text) })
        #expect(stories[2].barriers.isEmpty)
        #expect(stories.allSatisfy { !$0.isAnswered && $0.figure == .none && $0.object == nil })
    }

    @Test("the demo keeps its written headings until its words change")
    func demo() {
        #expect(Story.read(trailJournal(), isDemo: true).map(\.heading) == Demo.headings.map { .authored($0) })
        var changed = trailJournal()
        changed.write("A diary for bird watchers.", to: 0)
        #expect(Story.read(changed, isDemo: true)[0].heading == .quote("A diary for bird watchers."))
    }
}

@Suite("Sentences")
struct FindingSentences {
    @Test("gives the one a phrase was said in")
    func around() throws {
        #expect(Sentences.around(try span("two weekends", in: Demo.answers[1]), in: Demo.answers[1]) == "I’d give it two weekends.")
        #expect(Sentences.around(try span("solo hikers", in: Demo.answers[0]), in: Demo.answers[0]) == "I’m imagining a trail journal for solo hikers.")
        #expect(Sentences.around(Span(0, 0), in: "") == "")
    }
}

@Suite("The planner's contract")
struct ReadingReplies {
    func reply(_ json: String) throws -> Reply { try JSONDecoder().decode(Reply.self, from: Data(json.utf8)) }

    @Test("reads every kind a turn prints")
    func kinds() throws {
        #expect(try reply(#"{"kind":"questions","lens":"frame","questions":[{"id":"intake-1","slots":[],"text":"What?","options":[],"recommended":null}]}"#) == .questions(lens: "frame", [Question(id: "intake-1", text: "What?")]))
        #expect(try reply(#"{"kind":"research","message":"m"}"#) == .research(message: "m"))
        #expect(try reply(#"{"kind":"chunk","id":"chunk-1","place":1,"of":2,"text":"t"}"#) == .chunk(Chunk(id: "chunk-1", place: 1, of: 2, text: "t")))
        #expect(try reply(#"{"kind":"accept","id":"chunk-2"}"#) == .accept(id: "chunk-2"))
        #expect(try reply(#"{"kind":"accepted","path":"/p/keyframes.md","snippet":"s"}"#) == .accepted(path: "/p/keyframes.md", snippet: "s"))
        #expect(try reply(#"{"kind":"refused","problem":"p"}"#) == .refused(problem: "p"))
        #expect(try reply(#"{"kind":"no-planner","message":"m","work":"feature","size":"tiny"}"#) == .noPlanner(message: "m"))
        #expect(try reply(#"{"kind":"error","problem":"p"}"#) == .error(problem: "p"))
        #expect(throws: DecodingError.self) { try reply(#"{"kind":"surprise"}"#) }
    }

    @Test("a plan can be written only when its check passed and nothing is there")
    func writable() {
        func preview(_ verdict: Preview.Check.Verdict, exists: Bool = false) -> Bool {
            Preview(revision: "r", path: "/p", exists: exists, text: "t", check: .init(verdict: verdict)).canBeWritten
        }
        #expect(preview(.passed))
        #expect(!preview(.passed, exists: true))
        #expect(!preview(.failed))
        #expect(!preview(.unavailable))
    }
}

@Suite("The questions")
struct Questions {
    @Test("are worded as the planner's own lens words them")
    func lens() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../lenses/frame/questions.md")
        let lens = try String(contentsOf: file, encoding: .utf8)
        for role in Role.allCases { #expect(lens.contains(role.intake.text)) }
    }
}

@Suite("The demo's plan")
struct DemoPlan {
    @Test("says two Saturdays once the time was corrected, and is otherwise the same")
    func corrected() {
        let original = Demo.plan(from: [.idea: Demo.answers[0], .success: Demo.answers[1], .boundaries: Demo.answers[2]])
        #expect(original.contains("Budget: two weekends."))
        let changed = Demo.plan(from: [.idea: Demo.answers[0], .success: Demo.answers[1].replacingOccurrences(of: "two weekends", with: "two Saturdays"), .boundaries: Demo.answers[2]])
        #expect(changed == original.replacingOccurrences(of: "two weekends", with: "two Saturdays"))
    }

    @Test("carries what someone changed word for word, and leaves out what they skipped")
    func edited() {
        let plan = Demo.plan(from: [.idea: "A diary for bird watchers.", .boundaries: "No ads."])
        #expect(plan.contains("A diary for bird watchers."))
        #expect(plan.contains("No ads."))
        #expect(!plan.contains("Scenarios"))
        #expect(!plan.contains("hiker"))
    }
}
