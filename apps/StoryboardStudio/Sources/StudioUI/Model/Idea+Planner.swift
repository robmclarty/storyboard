import Foundation
import StudioCore
import StudioEngine
import StudioVoice

/// Working with the planner.
///
/// Each step first checks that the session is still where the person left it, and none that may
/// have landed is ever sent again. After anything goes wrong the session is read afresh, so what
/// shows is where it really is.
extension Idea {
    /// Another client moved the session on, so what the person was looking at isn't what's waiting.
    private struct MovedOn: Error {}

    public var project: URL? { planner?.project }

    /// What would be sent, by question id. An answer the terminal saved for a skipped question is
    /// overridden with a blank, which the planner takes as no answer. Otherwise it would slip back in.
    public var outgoing: Outgoing {
        guard case .ready(var answers) = asked.outgoing else { return asked.outgoing }
        for id in saved where answers[id] == nil { answers[id] = "" }
        return .ready(answers)
    }

    // MARK: Opening

    /// Takes a project and shows where its session is. Looking never moves a session on.
    public func open(_ planner: any Planner) {
        guard work == nil else { return }
        self.planner = planner
        begin("Opening \(planner.project.lastPathComponent)…") { idea, _ in
            try await idea.catchUp()
            // They opened it to go on with it, so it opens where it was left.
            if idea.hasNews { idea.go(to: .plan) }
        }
    }

    /// Goes on with the same project through a planner that has new settings.
    public func use(_ planner: any Planner) {
        if mark == nil, work == nil { return open(planner) }
        self.planner = planner
    }

    /// Reads the session again, such as after a file that was in the way has been moved.
    public func lookAgain() {
        guard work == nil, planner != nil else { return }
        begin("Checking again…") { idea, _ in try await idea.catchUp() }
    }

    /// Reads where the session is and shows that. A project without one starts one, once there are models to start it with.
    private func catchUp() async throws {
        guard let planner else { return }
        guard let status = try await planner.status(), status.next != .intake else {
            mark = nil
            saved = []
            if missingSettings().isEmpty {
                try await receive(planner.start())
                mark = try await planner.status()?.mark
            }
            return
        }
        learn(status)
        mark = status.mark
        // At these points even an empty turn would set a model to work.
        if [.classify, .ask, .draft].contains(status.next) {
            standing = .interrupted
            endRound()
            return reveal()
        }
        try await receive(planner.look())
    }

    /// Takes in what the session already holds.
    private func learn(_ status: Status) {
        let sent = Dictionary(status.answers.filter(\.sent).map { ($0.id, $0.text) }, uniquingKeysWith: { $1 })
        let waiting = status.answers.filter { !$0.sent }
        saved = Set(waiting.map(\.id))
        landed = sent
        // A correction can land and then lose its reply, such as when the new draft fails. It isn't theirs to send again.
        if let before = correctionsBefore, status.metrics.corrections > before { remark = nil }
        correctionsBefore = nil
        let isUnderway = status.next != .answer || !sent.isEmpty
        if isUnderway {
            // What was sent is what shows, whoever sent it.
            var told = Interview(questions: brief.questions.count == 3 ? brief.questions : Role.intakeQuestions)
            for role in Role.allCases {
                if let text = sent[role.questionID] { told.write(text, to: role.rawValue) } else { told.skip(role.rawValue) }
            }
            if told.answers.map(\.text) != brief.answers.map(\.text) || !isSent {
                if typing != nil, round == nil { endTyping() }
                if !isSent { setAside(brief) }
                brief = told
            }
            isSent = true
            drafts = [:]
            Role.allCases.forEach { pin($0.rawValue) }
        } else {
            // Answers left unsent at the terminal carry on here, unless there's something newer.
            for said in waiting {
                if let role = Role.allCases.first(where: { $0.questionID == said.id }), !brief.answers[role.rawValue].isSettled {
                    brief.write(said.text, to: role.rawValue)
                    pin(role.rawValue)
                }
            }
        }
    }

    // MARK: Sending

    /// Whether everything is in place to send.
    public var canSend: Bool {
        guard canAnswer, planner != nil, missingSettings().isEmpty, case .ready = asked.outgoing else { return false }
        return true
    }

    /// Sends the reviewed answers, once and together.
    public func sendAnswers() {
        guard canSend, let planner else { return }
        if typing != nil { endTyping() }
        let isRound = round != nil
        begin("Sending your answers…") { idea, report in
            if idea.mark == nil {
                // The project had no session when it was opened. Another client may have started one since.
                try await idea.catchUp()
                guard !idea.isSent, idea.mark != nil else { throw MovedOn() }
            } else {
                guard try await planner.status()?.mark == idea.mark else { throw MovedOn() }
            }
            guard case .ready(let answers) = idea.outgoing else { return }
            let reply = try await planner.send(answers, report: report)
            if case .error = reply {} else if case .refused = reply {} else {
                idea.isSent = true
                idea.drafts = [:]
                if isRound { idea.round = nil }
            }
            try await idea.receive(reply)
        }
        // The scenes stay there to look at while the planner works.
        if !isRound { go(to: .scene(.boundaries)) }
    }

    /// Passes the part of the plan under review.
    public func passChunk() {
        guard case .reviewing(let chunk) = standing, work == nil, remark == nil, let planner else { return }
        begin("Going on…") { idea, report in
            guard case .chunk(chunk) = try await planner.look() else { throw MovedOn() }
            try await idea.receive(planner.send([chunk.id: ""], report: report))
        }
    }

    /// What a reply about the plan goes under, or nil when there's nothing to reply to.
    var replyID: String? {
        switch standing {
        case .research: "frame"
        case .reviewing(let chunk): chunk.id
        case .proofing: proofID
        default: nil
        }
    }

    /// Sends a correction of the plan under review. It stays in the editor until the planner has taken it.
    public func sendRemark() {
        guard canSendRemark, let planner, let id = replyID, let text = remark?.text.trimmed else { return }
        let standing = standing
        begin("Sending your correction…") { idea, report in
            // It has to land on the text that was being read.
            switch standing {
            case .reviewing(let chunk): guard case .chunk(chunk) = try await planner.look() else { throw MovedOn() }
            case .proofing(let shown):
                do { guard try await planner.preview().revision == shown.revision else { throw MovedOn() } } catch is PlannerRefusal { throw MovedOn() }
            case .research(let message): guard case .research(message) = try await planner.look() else { throw MovedOn() }
            default: throw MovedOn()
            }
            idea.correctionsBefore = try await planner.status()?.metrics.corrections
            let reply = try await planner.send([id: text], report: report)
            if case .error = reply {} else if case .refused = reply {} else {
                idea.remark = nil
                idea.correctionsBefore = nil
            }
            try await idea.receive(reply)
        }
    }

    /// Goes on from the research stop without searching.
    public func skipResearch() {
        guard case .research = standing, work == nil, remark == nil, let planner else { return }
        begin("Going on…") { idea, report in try await idea.receive(planner.skipResearch(report: report)) }
    }

    /// Lets the planner's model search the web, which takes minutes.
    public func searchWeb() {
        guard case .research = standing, work == nil, remark == nil, let planner else { return }
        begin("Looking on the web…") { idea, report in try await idea.receive(planner.resume(report: report)) }
    }

    /// Picks up work that stopped partway.
    public func continueWork() {
        guard standing == .interrupted, work == nil, let planner else { return }
        begin("Picking up where it stopped…") { idea, report in
            // Someone else may have picked it up already.
            guard let next = try await planner.status()?.next, [.classify, .ask, .draft].contains(next) else { return try await idea.catchUp() }
            try await idea.receive(planner.resume(report: report))
        }
    }

    /// Writes the plan on screen, and only that one: the planner refuses any other revision.
    public func write() {
        guard case .proofing(let shown) = standing, shown.canBeWritten, work == nil, remark == nil, let planner else { return }
        begin("Writing keyframes.md…") { idea, report in
            let reply = try await planner.accept(revision: shown.revision, report: report)
            // Only a plan that was written is the one on screen. Otherwise, whatever is written later is asked about afresh.
            if case .accepted = reply { idea.reviewed = shown }
            try await idea.receive(reply)
        }
    }

    /// Stops the planner. What it had finished by then is kept.
    public func stopWork() { working?.cancel() }

    // MARK: Hearing back

    /// Shows what the planner said.
    private func receive(_ reply: Reply) async throws {
        switch reply {
        case .questions(_, let questions):
            standing = .asking
            guard isSent else { return adoptIntake(questions) }
            // What's sent next has to be for this round, as the session has it now.
            let status = try await planner?.status()
            mark = status?.mark
            startRound(questions, saved: status?.answers.filter { !$0.sent } ?? [])
            return
        case .research(let message): standing = .research(message)
        case .chunk(let chunk): standing = .reviewing(chunk)
        case .accept(let id):
            proofID = id
            guard let planner else { return }
            standing = .proofing(try await planner.preview())
        case .accepted(let path, let snippet):
            // One written before this opened can still go to Runciter. The planner is asked about it when an export
            // starts, since its check can take a while.
            standing = .written(path: path, snippet: snippet)
        case .noPlanner(let message): standing = .tooSmall(message)
        case .refused(let problem), .error(let problem): throw PlannerRefusal(problem: problem)
        }
        endRound()
        reveal()
    }

    /// Takes the planner's own three questions. When the terminal has answered some, it asks only the rest.
    private func adoptIntake(_ questions: [Question]) {
        let asked = Dictionary(questions.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let whole = Role.allCases.map { role in asked[role.questionID] ?? brief.questions.first { $0.role == role } ?? role.intake }
        // A change of wording is all this can be, so an edit under way isn't disturbed.
        guard whole != brief.questions else { return }
        brief.adopt(whole)
        Role.allCases.forEach { pin($0.rawValue) }
    }

    /// Asks a further round. The planner leaves out any the terminal has saved an answer to, but those answers go
    /// along with the rest, so they're shown with them.
    private func startRound(_ rest: [Question], saved waiting: [Status.Said]) {
        saved = Set(waiting.map(\.id))
        let questions = waiting.filter { said in !rest.contains { $0.id == said.id } }.map { Question(id: $0.id, text: $0.question) } + rest
        // The same round again, such as after a call that failed, keeps what was answered here.
        guard round?.questions != questions else { return }
        if typing != nil { endTyping() }
        var next = round ?? Interview(questions: questions)
        next.adopt(questions)
        // What was said here is newer than what the terminal saved.
        for said in waiting { if let index = questions.firstIndex(where: { $0.id == said.id }), !next.answers[index].isSettled { next.write(said.text, to: index) } }
        if let round { setAside(round, unless: questions.map(\.id)) }
        round = next
        lastCapture = 0
        go(to: .capture(0))
        announce("The planner has \(questions.count == 1 ? "one more question" : "\(questions.count) more questions").", waits: true)
    }

    /// The round on screen isn't waiting any more. Unless it was sent, someone else answered it.
    private func endRound() {
        guard round != nil else { return }
        if typing != nil { endTyping() }
        if let round { setAside(round) }
        round = nil
    }

    /// Keeps answers that never reached the session, before another client's take their place on screen. `ids` are the
    /// questions that will still be showing them.
    private func setAside(_ mine: Interview, unless ids: [String] = []) {
        let isLost = zip(mine.questions, mine.answers).contains { question, answer in
            answer.isAnswered && !ids.contains(question.id) && landed[question.id]?.trimmed != answer.text.trimmed
        }
        if isLost { setAside(Self.transcript(mine)) }
    }

    private func setAside(_ words: String) {
        let before = displaced.flatMap { $0.isCopied ? nil : $0.text }
        displaced = Displaced(text: [before, words].compactMap(\.self).joined(separator: "\n\n"))
    }

    /// Brings the plan forward, or marks it as new when the person is looking at something else.
    private func reveal() {
        lastBrief = .plan
        switch place {
        case .capture, .map:
            hasNews = true
            if case .written = standing { announce("Plan written. It’s in Brief.") } else { announce("The planner is waiting for you in Brief.") }
        case .scene, .handoff: go(to: .plan)
        // The next part takes this one's place, with nothing else to say so.
        case .plan: announce(whereabouts)
        }
    }

    // MARK: One request at a time

    /// Runs a request. While one is going, another does nothing, so a second click can't send twice.
    private func begin(_ step: String, _ body: @escaping @MainActor (Idea, @escaping Report) async throws -> Void) {
        guard work == nil else { return }
        stopReading()
        stopListening()
        clearProblem()
        work = Work(began: .now, steps: [step])
        // What the planner says it's doing, in the order it says it, from whichever thread it says it on.
        let (lines, feed) = AsyncStream.makeStream(of: String.self)
        let steps = Task { for await line in lines { work?.steps.append(line) } }
        working = Task {
            // The last words said may be part of what this is about. A listener gives up on them itself before this does.
            await lastWords(within: .seconds(5))
            let before = displaced?.text
            do {
                try await body(self) { feed.yield($0) }
            } catch {
                // Stopping cancels this task, and reading the session afterwards mustn't be cancelled with it.
                await Task { await self.recover(from: error) }.value
            }
            feed.finish()
            await steps.value
            // A reply that can't be answered any more has nowhere to go.
            if let words = remark?.text.trimmed, !words.isEmpty, standing.isOver {
                setAside("A correction of the plan\n\(words)")
                remark = nil
            }
            if displaced?.text != before {
                let why = "This project already has a session, so its answers are the ones showing. Yours weren’t sent, and you can still copy them."
                if problem == nil { announce(why) }
                problem = Problem(text: problem?.text ?? why, remedy: .copyUnsent)
            }
            work = nil
            working = nil
        }
    }

    /// Says what went wrong, then reads where the session is now.
    private func recover(from failure: any Error) async {
        var text: String = switch failure {
        case is MovedOn: "This session moved on somewhere else, so nothing was sent. This is where it is now."
        case PlannerProblem.stopped: "Stopped. What the planner had finished is kept."
        case let failure as PlannerProblem: failure.message
        case let failure as PlannerRefusal: failure.problem
        default: failure.localizedDescription
        }
        do { try await catchUp() } catch {
            // It can't be read at all. The person keeps what's on screen and the reason it stopped, which isn't that the
            // session moved on when it's the whole project folder that has gone.
            if failure is MovedOn, let refusal = error as? PlannerRefusal { text = refusal.problem }
        }
        // The reason shows where they can try again.
        if case .scene = place, standing == .asking, !isSent { go(to: .handoff) }
        let needsModels = !missingSettings().isEmpty && text.contains("STORYBOARD_")
        problem = Problem(text: text, remedy: needsModels ? .models : .none)
        announce(text)
    }

    /// Every answer with its question, for taking elsewhere.
    public static func transcript(_ interview: Interview) -> String {
        zip(interview.questions, interview.answers).filter { $1.isAnswered }.map { "\($0.text)\n\($1.text.trimmed)" }.joined(separator: "\n\n")
    }

    /// What was written here and never sent, for the person to take elsewhere.
    public func takeUnsent() -> String? {
        displaced?.isCopied = true
        return displaced?.text
    }

    /// Waits for the request under way to end. Tests use it.
    func workSettled() async { await working?.value }
}
