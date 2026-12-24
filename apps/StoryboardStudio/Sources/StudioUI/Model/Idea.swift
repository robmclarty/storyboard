import Foundation
import Observation
import StudioCore
import StudioEngine
import StudioVoice

/// One interview, from its first question to the plan on disk: the demo's, or a person's own.
///
/// The screens show it and call it. Every answer changes here and nowhere else, and nothing here
/// decides what a plan says, which is the planner's to do.
@MainActor @Observable
public final class Idea {
    /// Where the person is.
    public enum Place: Equatable, Sendable { case capture(Int), map, scene(Role), handoff, plan }

    /// What the planner is waiting for, as it last said.
    public enum Standing: Equatable, Sendable {
        /// Answers. There may be no project yet.
        case asking
        case research(String)
        case reviewing(Chunk)
        case proofing(Preview)
        case written(path: String, snippet: String)
        /// The work is too small to need a plan, in the planner's words.
        case tooSmall(String)
        /// It stopped partway. Going on sets a model to work, so the person has to ask for it.
        case interrupted
    }

    /// Someone speaking, and what their words go into.
    public struct Listening: Equatable, Sendable {
        public enum Target: Equatable, Sendable {
            case answer(Int)
            /// A correction of one of the three answers.
            case correction(Int)
            case reply
        }
        public enum Phase: Equatable, Sendable {
            case starting
            /// The language's speech model is on its way.
            case preparing(Double?)
            case hearing
            /// The microphone is off, and the last words are being confirmed.
            case finishing
        }
        public let target: Target
        public internal(set) var take: Take
        public internal(set) var phase = Phase.starting

        init(target: Target, take: Take) {
            self.target = target
            self.take = take
        }
    }

    /// An answer open for typing.
    public struct Typing: Equatable, Sendable {
        public let question: Int
        /// How it was before, so the whole edit undoes at once.
        let before: Answer
        /// What to look at in it, and how many times it's been asked for.
        public private(set) var selecting: Span?
        public private(set) var looks = 0
        /// Whether they're adding to the end, where the last word may be only half there.
        var isAdding = false

        init(question: Int, before: Answer, selecting: Span?) {
            self.question = question
            self.before = before
            self.selecting = selecting
        }

        mutating func look(at span: Span) {
            selecting = span
            looks += 1
        }
    }

    /// A passage of one of the three answers. It stops counting as soon as that answer changes.
    public struct Selection: Equatable, Sendable {
        public let question: Int
        public let span: Span
        let revision: Int
        /// Whether the map chose it, to open on something, rather than the person.
        var isSuggested = false
    }

    /// A correction being made in a scene.
    public struct Correcting: Equatable, Sendable {
        public enum Phase: Equatable, Sendable { case listening, reviewing, typing }
        public internal(set) var correction: Correction
        public internal(set) var phase: Phase
        /// Why it can't be used as it is.
        public internal(set) var problem: String?
        /// The passage changed underneath it, so it has to be selected again.
        public internal(set) var isStale = false

        public var canBeUsed: Bool { !isStale && phase != .listening && correction.changesSomething }
    }

    /// What's being sent back about the part of the plan under review. Nil when nothing is being written.
    public struct Remark: Equatable, Sendable {
        public internal(set) var text = ""
    }

    /// A request the planner is carrying out.
    public struct Work: Equatable, Sendable {
        public let began: Date
        /// What it has said it's doing, in order. The last is what it's doing now.
        public internal(set) var steps: [String]
    }

    /// What was written here and never sent, because something from another client took its place.
    public struct Displaced: Equatable, Sendable {
        public internal(set) var text: String
        public internal(set) var isCopied = false
    }

    public struct Problem: Equatable, Sendable {
        public enum Remedy: Equatable, Sendable { case none, microphone, models, copyUnsent }
        public let text: String
        public var remedy = Remedy.none

        init(text: String, remedy: Remedy = .none) {
            self.text = text
            self.remedy = remedy
        }
    }

    /// Something that just happened, with a way to take it back when there is one.
    public struct Notice: Equatable, Sendable {
        public let id: Int
        public let text: String
        public let canUndo: Bool
    }

    // MARK: State

    public let isDemo: Bool
    public internal(set) var place: Place = .capture(0)
    /// Where they were before that.
    public private(set) var cameFrom: Place?
    /// The three answers everything is drawn from.
    public internal(set) var brief = Interview()
    /// What the scenes show, read from the answers as they settle.
    public internal(set) var stories: [Story]
    /// Further questions, in a session that has some.
    public internal(set) var round: Interview?
    /// The three answers have gone to the planner, so they can be read and no longer changed here.
    public internal(set) var isSent = false
    public internal(set) var standing = Standing.asking
    public internal(set) var listening: Listening?
    public internal(set) var typing: Typing?
    /// Corrections being made, by question. One that's left half made waits in its scene.
    var drafts: [Int: Correcting] = [:]
    public internal(set) var remark: Remark?
    public internal(set) var displaced: Displaced?
    public internal(set) var exporting: Exporting?
    public internal(set) var work: Work?
    public internal(set) var problem: Problem?
    public internal(set) var notice: Notice?
    /// The words being read aloud.
    public internal(set) var speaking: Span?
    public internal(set) var isReading = false
    /// The planner has something new, while the person is looking at something else.
    public internal(set) var hasNews = false
    public internal(set) var planner: (any Planner)?
    var chosen: Selection?

    /// Says something to VoiceOver, at once or when it has finished what it's saying. The app sets it.
    @ObservationIgnored public var voiceOver: (_ text: String, _ waits: Bool) -> Void = { _, _ in }
    /// Model settings that are still missing, for a project that asks real models.
    @ObservationIgnored public var missingSettings: () -> [String] = { [] }

    @ObservationIgnored let microphone: @MainActor () -> any Listener
    @ObservationIgnored let demoPace: Duration
    /// What each of the demo's words waits for instead of `demoPace`. Tests use it to say exactly when words come.
    @ObservationIgnored let demoCue: (@Sendable () async -> Void)?
    /// How long whoever's typing stops for once they've finished a word.
    @ObservationIgnored let typingPause: Duration
    @ObservationIgnored public internal(set) var listener: (any Listener)?
    @ObservationIgnored let narrator: Narrator
    @ObservationIgnored var hearing: Task<Void, Never>?
    /// What the person asked for next, which waits for the last take's words.
    @ObservationIgnored var waiting: Task<Void, Never>?
    /// The app isn't in front, so a microphone that was still starting mustn't come on.
    @ObservationIgnored var isAway = false
    @ObservationIgnored var takes = 0
    @ObservationIgnored var pinning: Task<Void, Never>?
    @ObservationIgnored var unpinned: Set<Int> = []
    @ObservationIgnored var pausing: Task<Void, Never>?
    @ObservationIgnored var working: Task<Void, Never>?
    @ObservationIgnored var mark: Status.Mark?
    /// Answers saved from the terminal for the round that's waiting. The planner adds them to whatever is sent.
    @ObservationIgnored var saved: Set<String> = []
    /// Every answer the session has taken in, by question id, whoever sent it.
    @ObservationIgnored var landed: [String: String] = [:]
    /// How many corrections of the plan the session had when the latest was sent. It shows whether that one landed when nothing came back.
    @ObservationIgnored var correctionsBefore: Int?
    @ObservationIgnored var notices = 0
    @ObservationIgnored var lastCapture = 0
    @ObservationIgnored var lastBrief: Place = .scene(.idea)
    /// What a correction of the whole plan goes under, once every chunk has passed.
    @ObservationIgnored var proofID = "chunk-1"
    /// The plan they asked to write, as they reviewed it.
    @ObservationIgnored var reviewed: Preview?
    /// Why the planner wouldn't show a plan that was written before this opened, such as that it has been edited since.
    @ObservationIgnored var unrecalled: String?

    /// `microphone` makes what listens to a person. The demo listens to its own script instead. It's the first closure here,
    /// so one given without a name is never taken for something else while the real microphone comes on.
    public init(
        isDemo: Bool = false, planner: (any Planner)? = nil, demoPace: Duration = .milliseconds(230), typingPause: Duration = .milliseconds(800), microphone: @escaping @MainActor () -> any Listener = { LocalListener() }, demoCue: (@Sendable () async -> Void)? = nil
    ) {
        self.isDemo = isDemo
        self.planner = planner
        self.demoPace = demoPace
        self.demoCue = demoCue
        self.typingPause = typingPause
        self.microphone = microphone
        stories = Story.read(Interview(), isDemo: isDemo)
        narrator = Narrator()
        narrator.onWord = { [weak self] span in
            guard let self else { return }
            speaking = span
            isReading = narrator.isSpeaking
        }
    }

    // MARK: Reading it

    /// The questions on the capture screen: a further round when there is one, and otherwise the three.
    public var asked: Interview { round ?? brief }

    /// Whether the answers on the capture screen can still change.
    public var canAnswer: Bool { (round != nil || !isSent) && work == nil }

    /// Whether the three answers can still be corrected in their scenes.
    public var canCorrect: Bool { !isSent && work == nil }

    public var name: String {
        if isDemo { return Demo.name }
        if let folder = planner?.project.lastPathComponent { return folder }
        return brief.answers.first?.phrases.first { $0.kind == .subject }?.label.capitalizedFirst ?? "New idea"
    }

    /// Whether leaving would lose anything that hasn't been sent.
    public var hasUnsent: Bool {
        if isDemo { return false }
        return (!isSent && brief.hasContent) || round?.hasContent == true || remark?.text.trimmed.isEmpty == false || displaced?.isCopied == false
    }

    /// The correction being made in the scene that shows.
    public internal(set) var correcting: Correcting? {
        get { if canCorrect, case .scene(let role) = place { drafts[role.rawValue] } else { nil } }
        set { if case .scene(let role) = place { drafts[role.rawValue] = newValue } }
    }

    /// The passage selected now, or nil once its answer has changed.
    public var selection: Selection? {
        guard let chosen, brief.answers.indices.contains(chosen.question), brief.answers[chosen.question].revision == chosen.revision else { return nil }
        return chosen
    }

    /// Which question the capture screen shows, and the role it plays when it's one of the three.
    public var question: Int { if case .capture(let index) = place { index } else { lastCapture } }

    /// Words that may still change, which show with less emphasis. The demo's voice is only ever unsure of its latest two.
    public var unsettled: Span? {
        guard let take = listening?.take, let span = take.interimSpan else { return nil }
        guard isDemo, let words = take.text.text(at: span) else { return span }
        let latest = words.split(separator: " ").suffix(2).joined(separator: " ").utf16.count
        return Span(span.end - latest, latest)
    }

    public var isListening: Bool { listening.map { $0.phase != .finishing } ?? false }

    /// How loud the voice is, for the hills. It's read from the audio thread's latest.
    public var loudness: Meter.Reading { listening == nil ? .init() : listener?.meter.latest ?? .init() }

    // MARK: Going somewhere

    public func go(to place: Place) {
        guard place != self.place else { return }
        stopReading()
        if typing != nil { endTyping() }
        // Words still being confirmed go on landing where they were said for.
        stopListening()
        // What was started and has no words yet is dropped. The rest is there when they come back.
        drafts = drafts.filter { brief.stands($1.correction) && ($1.correction.changesSomething || $1.phase == .listening) }
        if remark?.text.trimmed.isEmpty == true, listening?.target != .reply { remark = nil }
        clearProblem()
        // What the map opened on isn't what they chose, and a correction would only change that.
        if chosen?.isSuggested == true { chosen = nil }
        cameFrom = self.place
        self.place = place
        switch place {
        case .capture(let index): lastCapture = index
        case .map: chooseSomething()
        case .scene, .handoff, .plan:
            lastBrief = place
            if place == .plan { hasNews = false }
        }
        announce(whereabouts, waits: true)
    }

    /// The screen they're on, as it's said aloud: what the small line over its title says, then the title.
    var whereabouts: String {
        switch place {
        case .capture(let index): "Question \(index + 1) of \(asked.questions.count). \(asked.questions[index].text)"
        case .map: "Idea map. \(name)"
        case .scene(let role): "Scene \(role.rawValue + 1) of 3, \(role.title). \(stories[role.rawValue].heading.text)"
        case .handoff: "Handoff. Send these answers?"
        case .plan: if case .written = standing { "Plan written. \(name.capitalizedFirst) is ready." } else { "\(standing.title.over). \(standing.title.line)" }
        }
    }

    /// The three tabs.
    public func openCapture() { go(to: .capture(min(lastCapture, asked.questions.count - 1))) }
    public func openMap() { go(to: .map) }
    public func openBrief() {
        if hasNews || (lastBrief == .plan && standing != .asking) { return go(to: .plan) }
        if case .scene = lastBrief { return go(to: lastBrief) }
        go(to: .scene(.idea))
    }

    /// The next question, scene or step. Only the person moves on; silence never does.
    public func next() {
        switch place {
        case .capture(let index):
            guard index + 1 < asked.questions.count else { return go(to: round == nil ? .scene(.idea) : .handoff) }
            go(to: .capture(index + 1))
            // The demo goes on talking. A person's microphone waits for them.
            if isDemo { playDemo() }
        case .map: go(to: .scene(.idea))
        case .scene(let role): Role(rawValue: role.rawValue + 1).map { go(to: .scene($0)) } ?? leaveScenes()
        case .handoff, .plan: break
        }
    }

    /// One step back, or nil when there's nothing before this.
    public var before: Place? {
        switch place {
        case .capture(let index): index > 0 ? .capture(index - 1) : nil
        case .map: nil
        case .scene(let role): Role(rawValue: role.rawValue - 1).map { .scene($0) }
        case .handoff: .scene(.boundaries)
        case .plan: .scene(.idea)
        }
    }

    public func previous() { if let before { go(to: before) } }

    /// From the last scene to the handoff, or back to the plan once the answers have gone.
    public func leaveScenes() {
        if isSent || standing != .asking { go(to: .plan) } else { go(to: .handoff) }
    }

    // MARK: Skipping and undoing

    /// Leaves the question out, and moves on.
    public func skip() {
        guard canAnswer, case .capture(let index) = place else { return }
        // The last question's words may still be on their way, and they aren't what's being skipped.
        if listening?.target == .answer(index) { giveUpSilently() }
        typing = nil
        change { $0.skip(index) }
        pin(index)
        say("Skipped “\(asked.questions[index].role?.title ?? "this question")”", canUndo: true)
        next()
    }

    /// Turns the microphone off and drops whatever else it would have said.
    func giveUpSilently() {
        waiting?.cancel()
        waiting = nil
        listening = nil
        hearing?.cancel()
        hearing = nil
        listener?.finish()
    }

    public var canUndo: Bool { canAnswer && asked.undoName != nil }
    public var undoName: String? { canUndo ? asked.undoName : nil }

    public func undo() {
        guard canUndo, let name = asked.undoName else { return }
        if let index = change({ $0.undo() }) {
            pin(index)
            // Whatever is said from here on goes after what's there now, not after what was undone.
            if let take = listening?.take, listening?.target == .answer(index) { listening?.take = Take(id: take.id, question: index, into: asked.answers[index].text) }
        }
        say("\(name) undone", canUndo: false)
    }

    func change<T>(_ edit: (inout Interview) -> T) -> T {
        if round != nil { return edit(&round!) }
        return edit(&brief)
    }

    func say(_ text: String, canUndo: Bool) {
        notices += 1
        notice = Notice(id: notices, text: text, canUndo: canUndo)
        announce(text)
    }

    /// Says something to VoiceOver. With `waits` it comes after whatever is being said already.
    public func announce(_ text: String, waits: Bool = false) { voiceOver(text, waits) }

    public func dismissNotice(_ id: Int) { if notice?.id == id { notice = nil } }
    public func dismissProblem() { problem = nil }

    /// Clears what went wrong before, except while it's holding words of theirs that they haven't copied.
    func clearProblem() { if problem?.remedy != .copyUnsent || displaced?.isCopied != false { problem = nil } }
}

extension Idea.Standing {
    /// What its screen is headed, and the small line over that.
    var title: (over: String, line: String) {
        switch self {
        case .asking: ("Brief", "")
        case .research: ("Before the questions", "Look on the web first?")
        case .reviewing(let chunk): ("Review \(chunk.place) of \(chunk.of)", "Does this look right?")
        case .proofing: ("Final review", "Write this plan?")
        case .written: ("Plan written", "")
        case .tooSmall: ("No plan needed", "This one’s small.")
        case .interrupted: ("Paused", "It stopped partway.")
        }
    }

    /// Whether the session has ended, so nothing more can be said about the plan.
    var isOver: Bool {
        switch self {
        case .written, .tooSmall: true
        default: false
        }
    }
}
