import Foundation
import StudioCore
import StudioEngine
import StudioFixtures
import StudioVoice
import Testing
@testable import StudioUI

/// The whole way from answers to a file, through this repository's real CLI on scripted models.
@MainActor @Suite("From answers to a written plan")
struct Planning {
    private func isIdle(_ idea: Idea) -> Bool { idea.work == nil }

    /// An interview with its project open and three answers written.
    private func ready(_ project: Project, _ answers: [String] = ["Notes for one writer.", "A writer finds a note. Two weekends.", "Never send a note anywhere."]) async throws -> Idea {
        let idea = await answered(answers)
        idea.open(project.planner)
        await idea.workSettled()
        #expect(idea.problem == nil)
        idea.go(to: .handoff)
        return idea
    }

    /// The planner wraps its lines, so words that sit together may have a line break between them.
    private func unwrapped(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// Passes every part of the review, up to the plan itself.
    private func passAll(_ idea: Idea) async throws -> Preview {
        while case .reviewing = idea.standing {
            #expect(idea.place == .plan)
            idea.passChunk()
            await idea.workSettled()
            try #require(idea.problem == nil, "\(idea.problem?.text ?? "")")
        }
        guard case .proofing(let preview) = idea.standing else {
            Issue.record("it stopped at \(idea.standing)")
            throw TookTooLong()
        }
        return preview
    }

    @Test("a new project goes from three answers to the exact file that was reviewed")
    func whole() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = try await ready(project)
        #expect(idea.canSend && !idea.isSent)
        idea.sendAnswers()
        #expect(idea.place == .scene(.boundaries), "the filmstrip stays there to look at")
        #expect(!idea.canCorrect && !idea.canSend)
        await idea.workSettled()
        #expect(idea.isSent && idea.place == .plan)
        let preview = try await passAll(idea)
        #expect(preview.path == project.plan.resolvingSymlinksInPath().path || preview.path == project.plan.path)
        #expect(preview.canBeWritten && project.written == nil)
        idea.write()
        await idea.workSettled()
        guard case .written(let path, let snippet) = idea.standing else { Issue.record("\(idea.standing) \(idea.problem?.text ?? "")"); return }
        #expect(path.hasSuffix("inkwell/keyframes.md") && snippet.contains("keyframes.md"))
        #expect(project.written == preview.text)
        #expect(idea.brief.answers.map(\.text) == ["Notes for one writer.", "A writer finds a note. Two weekends.", "Never send a note anywhere."])
    }

    @Test("a skipped answer is left out of what's sent, and the scene says so afterwards")
    func skipped() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = try await ready(project)
        idea.go(to: .capture(1))
        idea.skip()
        idea.go(to: .handoff)
        idea.sendAnswers()
        await idea.workSettled()
        let status = try #require(try await project.planner.status())
        #expect(status.answers.map(\.id) == ["intake-1", "intake-3"])
        #expect(idea.brief.answers[1].skipped && idea.brief.answers[1].text.isEmpty)
    }

    @Test("a double click sends once")
    func once() async throws {
        let project = try await Project(script: ["delay": 60])
        defer { project.close() }
        let idea = try await ready(project)
        idea.sendAnswers()
        idea.sendAnswers()
        idea.passChunk()
        idea.write()
        #expect(idea.work != nil)
        await idea.workSettled()
        let metrics = try #require(try await project.planner.status()?.metrics)
        #expect(metrics.rounds == 1 && metrics.answered == 3 && metrics.drafts == 1 && metrics.reviewed == 0)
    }

    @Test("a slow planner says what it's doing in its own words, and can be stopped without losing anything")
    func stopped() async throws {
        let project = try await Project(script: ["delay": 700])
        defer { project.close() }
        let idea = try await ready(project)
        idea.sendAnswers()
        try await until("the planner's own words") { idea.work?.steps.contains { $0.contains("Reading your answers") } == true }
        idea.go(to: .scene(.idea))
        idea.stopWork()
        await idea.workSettled()
        #expect(idea.work == nil && idea.problem?.text.hasPrefix("Stopped") == true)
        #expect(idea.brief.answers.allSatisfy { $0.isAnswered })
        // Whatever it got to, the app shows it and offers the step that's really next.
        let next = try #require(try await project.planner.status()?.next)
        if next == .answer { #expect(idea.canSend) } else { #expect(idea.standing == .interrupted) }
    }

    @Test("a model that fails before the answers land leaves them ready to send again")
    func failsReading() async throws {
        let project = try await Project(script: ["fail": "interpret"])
        defer { project.close() }
        let idea = try await ready(project)
        idea.sendAnswers()
        await idea.workSettled()
        #expect(idea.problem?.text.contains("the scripted interpret call failed") == true)
        #expect(!idea.isSent && idea.canSend && idea.brief.answers.allSatisfy { $0.isAnswered })
        #expect(project.written == nil)
    }

    @Test("a model that fails after they land isn't sent them again: it's picked up where it stopped")
    func failsDrafting() async throws {
        let project = try await Project(script: ["fail": "draft"])
        defer { project.close() }
        let idea = try await ready(project)
        idea.sendAnswers()
        await idea.workSettled()
        #expect(idea.isSent && idea.standing == .interrupted && idea.place == .plan)
        #expect(idea.problem?.text.contains("the scripted draft call failed") == true)

        // The model is back.
        let again = Idea(microphone: { Mouth() })
        again.open(try await Project.planner(for: project.folder))
        await again.workSettled()
        #expect(again.standing == .interrupted && again.isSent)
        #expect(again.brief.answers.map(\.text) == idea.brief.answers.map(\.text))
        again.continueWork()
        await again.workSettled()
        _ = try await passAll(again)
        #expect(try await project.planner.status()?.metrics.answered == 3)
    }

    @Test("a correction in the review brings a new draft, which is reviewed again")
    func corrected() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = try await ready(project)
        idea.sendAnswers()
        await idea.workSettled()
        guard case .reviewing = idea.standing else { Issue.record("\(idea.standing)"); return }
        idea.startRemark()
        idea.typedRemark("It also has to work offline.")
        idea.sendRemark()
        await idea.workSettled()
        #expect(idea.remark == nil && idea.problem == nil)
        let preview = try await passAll(idea)
        #expect(unwrapped(preview.text).contains("work offline"))
        // And once more from the plan itself.
        idea.startRemark()
        idea.typedRemark("Say it’s for novelists.")
        idea.sendRemark()
        await idea.workSettled()
        guard case .reviewing = idea.standing else { Issue.record("a correction at the end has to be reviewed: \(idea.standing)"); return }
        #expect(try await passAll(idea).text != preview.text)
    }

    @Test("a plan that another client changed after the preview isn't written, and has to be reviewed again")
    func changedUnderneath() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = try await ready(project)
        idea.sendAnswers()
        await idea.workSettled()
        let reviewed = try await passAll(idea)
        // A terminal corrects the plan and passes its review while this one is still on screen.
        let other = try await Project.planner(for: project.folder)
        guard case .accept(let id) = try await other.look() else { Issue.record("not at the accept"); return }
        try await project.pass(from: other.send([id: "It must also work on a plane."]) { _ in })

        idea.write()
        await idea.workSettled()
        #expect(project.written == nil)
        #expect(idea.problem?.text.contains("no longer the one you reviewed") == true)
        guard case .proofing(let fresh) = idea.standing else { Issue.record("\(idea.standing)"); return }
        #expect(fresh.revision != reviewed.revision && unwrapped(fresh.text).contains("work on a plane"))
        idea.write()
        await idea.workSettled()
        #expect(project.written == fresh.text)
    }

    @Test("a pass is refused when the text under review was replaced")
    func replacedChunk() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = try await ready(project)
        idea.sendAnswers()
        await idea.workSettled()
        guard case .reviewing(let chunk) = idea.standing else { Issue.record("\(idea.standing)"); return }
        let other = try await Project.planner(for: project.folder)
        _ = try await other.send([chunk.id: "It must also work on a plane."]) { _ in }
        let before = try await project.planner.status()
        idea.passChunk()
        await idea.workSettled()
        #expect(idea.problem?.text.contains("moved on") == true)
        guard case .reviewing(let fresh) = idea.standing else { Issue.record("\(idea.standing)"); return }
        #expect(fresh != chunk)
        #expect(try await project.planner.status() == before)
    }

    @Test("answers another client sent first stand, and mine are offered back rather than lost")
    func beaten() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = try await ready(project, ["A recipe box for my family.", "Dinner is decided by five. One weekend.", "Never post a recipe."])
        _ = try await Project.planner(for: project.folder).send(Project.answers) { _ in }
        idea.sendAnswers()
        await idea.workSettled()
        #expect(idea.isSent && idea.problem?.text.contains("nothing was sent") == true)
        #expect(idea.problem?.remedy == .copyUnsent && idea.displaced?.text.contains("A recipe box for my family.") == true)
        #expect(idea.brief.answers[0].text == Project.answers["intake-1"])
        #expect(try await project.planner.status()?.metrics.rounds == 1)

        // They're still there to copy after looking around, and leaving asks first, until they have been.
        idea.go(to: .scene(.idea))
        idea.openMap()
        #expect(idea.problem?.remedy == .copyUnsent && idea.hasUnsent)
        #expect(idea.takeUnsent()?.contains("Never post a recipe.") == true)
        idea.go(to: .scene(.success))
        #expect(idea.problem == nil && !idea.hasUnsent && idea.displaced != nil)
    }

    @Test("a project folder that's gone when they send is named and not made again, and their answers stay")
    func gone() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = try await ready(project)
        try FileManager.default.removeItem(at: project.folder)
        idea.sendAnswers()
        await idea.workSettled()
        #expect(idea.problem?.text.contains("isn't there") == true, "\(idea.problem?.text ?? "")")
        #expect(!idea.isSent && idea.brief.answers.allSatisfy(\.isAnswered))
        #expect(!FileManager.default.fileExists(atPath: project.folder.path))
    }

    @Test("answers written before the project had a session aren't lost to one that began elsewhere")
    func beganElsewhere() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = await answered(["A recipe box for my family.", "Dinner is decided by five.", "Never post a recipe."])
        idea.missingSettings = { ["a local model"] }
        idea.open(project.planner)
        await idea.workSettled()
        idea.missingSettings = { [] }
        let other = try await Project.planner(for: project.folder)
        _ = try await other.start()
        _ = try await other.send(Project.answers) { _ in }
        idea.sendAnswers()
        await idea.workSettled()
        #expect(idea.isSent && idea.brief.answers[0].text == Project.answers["intake-1"])
        #expect(idea.problem?.remedy == .copyUnsent && idea.displaced?.text.contains("A recipe box for my family.") == true)
    }

    @Test("sending waits for the last words, so what goes is all of what was said")
    func lastWordsSent() async throws {
        let project = try await Project()
        defer { project.close() }
        let mouth = Mouth(onFinish: { mouth in
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.15) {
                mouth.say(.final("Never send a note anywhere."))
                mouth.end(.finished)
            }
        })
        let idea = await answered(["Notes for one writer.", "A writer finds a note.", ""], microphone: { mouth })
        idea.open(project.planner)
        await idea.workSettled()
        idea.go(to: .capture(2))
        idea.toggleDictation()
        mouth.say(.interim("never send a"))
        try await until("the words") { !idea.brief.answers[2].text.isEmpty }
        idea.go(to: .handoff)
        idea.sendAnswers()
        await idea.workSettled()
        #expect(try await project.planner.status()?.answers.last?.text == "Never send a note anywhere.")
    }

    /// At the review, with a reply written about what's under it.
    private func replying(_ project: Project, _ text: String) async throws -> Idea {
        let idea = try await ready(project)
        idea.sendAnswers()
        await idea.workSettled()
        guard case .reviewing = idea.standing else { throw Project.Unexpected(reply: try await project.planner.look()) }
        idea.startRemark()
        idea.typedRemark(text)
        return idea
    }

    @Test("a correction that couldn't be sent stays written, wherever they go meanwhile")
    func correctionKept() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = try await replying(project, "It also has to work offline.")
        idea.use(try await Project.planner(for: project.folder, script: ["fail": "interpret"]))
        idea.sendRemark()
        // It's on its way, so it can't be changed or dropped until there's an answer.
        idea.typedRemark("Something else.")
        idea.cancelRemark()
        idea.toggleRemarkDictation()
        #expect(idea.listening == nil)
        await idea.workSettled()
        #expect(idea.problem?.text.contains("the scripted interpret call failed") == true)
        #expect(idea.isReplying && idea.remark?.text == "It also has to work offline.")
        idea.go(to: .scene(.idea))
        #expect(!idea.isReplying && idea.hasUnsent)
        idea.go(to: .plan)
        #expect(idea.isReplying && idea.canSendRemark)

        idea.use(try await Project.planner(for: project.folder))
        idea.sendRemark()
        await idea.workSettled()
        #expect(idea.remark == nil && idea.problem == nil && !idea.hasUnsent)
        #expect(unwrapped(try await passAll(idea).text).contains("work offline"))
    }

    @Test("a correction that landed before the new draft failed isn't asked for twice")
    func correctionLanded() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = try await ready(project)
        idea.sendAnswers()
        await idea.workSettled()
        // A correction of the last part is drafted from straight away.
        _ = try await passAll(idea)
        idea.startRemark()
        idea.typedRemark("It also has to work offline.")
        idea.use(try await Project.planner(for: project.folder, script: ["fail": "draft"]))
        idea.sendRemark()
        await idea.workSettled()
        #expect(idea.standing == .interrupted && idea.remark == nil && !idea.hasUnsent)
        idea.use(try await Project.planner(for: project.folder))
        idea.continueWork()
        await idea.workSettled()
        #expect(unwrapped(try await passAll(idea).text).contains("work offline"))
        #expect(try await project.planner.status()?.metrics.corrections == 1)
    }

    @Test("a correction of a plan that was written meanwhile is offered back")
    func correctionTooLate() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = try await replying(project, "It also has to work offline.")
        let other = try await Project.planner(for: project.folder)
        try await project.pass(from: other.look())
        _ = try await other.accept(revision: other.preview().revision) { _ in }
        idea.sendRemark()
        await idea.workSettled()
        guard case .written = idea.standing else { Issue.record("\(idea.standing)"); return }
        #expect(idea.problem?.remedy == .copyUnsent && idea.displaced?.text.contains("work offline") == true)
        #expect(idea.remark == nil && idea.hasUnsent)
    }

    @Test("a file that's already there is never written over")
    func existing() async throws {
        let project = try await Project()
        defer { project.close() }
        try "Mine.".write(to: project.plan, atomically: true, encoding: .utf8)
        let idea = try await ready(project)
        idea.sendAnswers()
        await idea.workSettled()
        let preview = try await passAll(idea)
        #expect(preview.exists && !preview.canBeWritten)
        idea.write()
        #expect(idea.work == nil)
        #expect(project.written == "Mine.")

        // Moved out of the way, it's found on the next look, and the plan that was reviewed goes there.
        try FileManager.default.moveItem(at: project.plan, to: project.folder.appending(path: "mine.md"))
        idea.lookAgain()
        await idea.workSettled()
        guard case .proofing(let now) = idea.standing else { Issue.record("\(idea.standing)"); return }
        #expect(now.canBeWritten && now.text == preview.text)
        idea.write()
        await idea.workSettled()
        #expect(project.written == preview.text)
    }

    @Test("news from the planner waits in Brief for someone who's looking at something else")
    func news() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = try await ready(project)
        idea.sendAnswers()
        #expect(idea.place == .scene(.boundaries))
        idea.openMap()
        await idea.workSettled()
        #expect(idea.place == .map && idea.hasNews)
        idea.openBrief()
        #expect(idea.place == .plan && !idea.hasNews)
        // From there it's one step back to the scenes, and Brief returns to where they were last.
        idea.previous()
        #expect(idea.place == .scene(.idea))
        idea.openMap()
        idea.openBrief()
        #expect(idea.place == .scene(.idea))
        idea.openCapture()
        #expect(idea.place == .capture(2) && !idea.canAnswer)
    }

    @Test("work that's too small to plan says so, and writes nothing")
    func tooSmall() async throws {
        let project = try await Project(script: ["size": "tiny"])
        defer { project.close() }
        let idea = try await ready(project)
        idea.sendAnswers()
        await idea.workSettled()
        guard case .tooSmall(let message) = idea.standing else { Issue.record("\(idea.standing)"); return }
        #expect(!message.isEmpty && project.written == nil)
        #expect(Idea.transcript(idea.brief).contains("Notes for one writer."))
    }

    @Test("a session picked up later shows where it was, and looking doesn't move it")
    func restored() async throws {
        let project = try await Project()
        defer { project.close() }
        try await project.review()
        let before = try await project.planner.status()
        let idea = Idea(microphone: { Mouth() })
        idea.open(project.planner)
        await idea.workSettled()
        guard case .proofing(let preview) = idea.standing else { Issue.record("\(idea.standing)"); return }
        #expect(preview.canBeWritten)
        #expect(idea.isSent && !idea.canAnswer)
        #expect(idea.brief.answers.map(\.text) == ["intake-1", "intake-2", "intake-3"].map { Project.answers[$0] })
        #expect(try await project.planner.status() == before)
    }

    @Test("answers left unsent at the terminal carry on here, and skipping one keeps it out")
    func terminalAnswers() async throws {
        let project = try await Project()
        defer { project.close() }
        _ = try await project.planner.start()
        let session = project.folder.appending(path: ".storyboard/inkwell/pending.json")
        try JSONSerialization.data(withJSONObject: ["intake-1": "Said at the terminal."]).write(to: session)
        let idea = Idea(microphone: { Mouth() })
        idea.open(project.planner)
        await idea.workSettled()
        #expect(idea.brief.questions.map(\.id) == ["intake-1", "intake-2", "intake-3"])
        #expect(idea.brief.answers[0].text == "Said at the terminal.")
        idea.go(to: .capture(0))
        idea.skip()
        for (index, text) in [(1, "A writer finds a note."), (2, "Never send a note.")] {
            idea.type(index)
            idea.typed(text)
        }
        idea.endTyping()
        idea.go(to: .handoff)
        idea.sendAnswers()
        await idea.workSettled()
        #expect(idea.problem == nil)
        #expect(try await project.planner.status()?.answers.map(\.id) == ["intake-2", "intake-3"])
    }

    /// A full interview begun at the terminal, with its first three answers in and a further round waiting.
    private func fullInterview() async throws -> Project {
        let project = try await Project()
        _ = try await project.planner.resume { _ in }
        let reply = try await project.planner.send(Project.answers) { _ in }
        guard case .questions = reply else { throw Project.Unexpected(reply: reply) }
        return project
    }

    @Test("a further round opens with what the terminal saved for it, and survives a call that fails")
    func furtherRound() async throws {
        let project = try await fullInterview()
        defer { project.close() }
        let first = try #require(try await project.planner.status()).answers.count
        guard case .questions(_, let questions) = try await project.planner.look() else { Issue.record("Nothing’s waiting"); return }
        try JSONSerialization.data(withJSONObject: [questions[0].id: "Said at the terminal."]).write(to: project.folder.appending(path: ".storyboard/inkwell/pending.json"))

        let idea = Idea(microphone: { Mouth() })
        idea.open(try await Project.planner(for: project.folder, script: ["fail": "interpret"]))
        await idea.workSettled()
        #expect(idea.isSent && idea.round?.questions.map(\.id) == questions.map(\.id) && idea.place == .capture(0))
        #expect(idea.round?.answers[0].text == "Said at the terminal." && idea.brief.answers.allSatisfy(\.isAnswered))
        for index in questions.indices.dropFirst() {
            idea.type(index)
            idea.typed("Answer \(index).")
        }
        idea.endTyping()
        let mine = idea.round
        idea.go(to: .handoff)
        idea.sendAnswers()
        await idea.workSettled()
        #expect(idea.problem?.text.contains("the scripted interpret call failed") == true)
        #expect(idea.round == mine && idea.place == .handoff && idea.canSend)

        // The model is back, through settings changed while the project was open.
        idea.use(try await Project.planner(for: project.folder))
        idea.sendAnswers()
        await idea.workSettled()
        #expect(idea.problem == nil && idea.round == nil)
        guard case .research = idea.standing else { Issue.record("\(idea.standing)"); return }
        #expect(try #require(try await project.planner.status()).answers.filter(\.sent).count == first + questions.count)
    }

    @Test("a round that another client answered first isn't sent, and what was written for it is offered back")
    func roundAnsweredElsewhere() async throws {
        let project = try await fullInterview()
        defer { project.close() }
        let idea = Idea(microphone: { Mouth() })
        idea.open(project.planner)
        await idea.workSettled()
        let questions = try #require(idea.round?.questions)
        for index in questions.indices {
            idea.type(index)
            idea.typed("Mine, \(index).")
        }
        idea.endTyping()
        _ = try await project.planner.send(Dictionary(uniqueKeysWithValues: questions.map { ($0.id, "Theirs.") }), report: { _ in })
        idea.go(to: .handoff)
        idea.sendAnswers()
        await idea.workSettled()
        #expect(idea.problem?.text.contains("moved on somewhere else") == true)
        #expect(idea.problem?.remedy == .copyUnsent && idea.displaced?.text.contains("Mine, 0.") == true && idea.round == nil)
        #expect(try #require(try await project.planner.status()).answers.filter { $0.text.hasPrefix("Mine") }.isEmpty)
    }

    @Test("without model settings a project opens, says what's missing, and sends nothing")
    func noSettings() async throws {
        let project = try await Project()
        defer { project.close() }
        let idea = await answered()
        idea.missingSettings = { ["a local model"] }
        idea.open(project.planner)
        await idea.workSettled()
        #expect(idea.problem == nil && !idea.canSend)
        idea.sendAnswers()
        #expect(idea.work == nil)
        #expect(try await project.planner.status() == nil)
        // Once they're there, the same project starts and sends.
        idea.missingSettings = { [] }
        idea.sendAnswers()
        await idea.workSettled()
        #expect(idea.isSent && idea.problem == nil)
    }

    @Test("the demo runs the same way, from its script to a file in a folder of its own")
    func demo() async throws {
        let planner = DemoPlanner(pace: .zero)
        defer { try? FileManager.default.removeItem(at: planner.project.deletingLastPathComponent()) }
        // Every word as soon as the last is in, so a busy Mac waits on the work and not on a clock.
        let prompter = Prompter()
        prompter.flow()
        let idea = Idea(isDemo: true, planner: planner, microphone: { Issue.record("the demo opened a microphone"); return Mouth() }, demoCue: { await prompter.cue() })
        for index in 0..<3 {
            if index == 0 { idea.playDemo() } else { idea.next() }
            try await until("answer \(index + 1)") { idea.isDemoLineDone }
        }
        await idea.pinsSettled()
        idea.go(to: .scene(.success))
        let answer = idea.brief.answers[1]
        idea.select(answer.phrases.first { $0.label == Demo.time }?.span, in: 1)
        idea.correct()
        try await until("the spoken correction") { idea.correcting?.phase == .reviewing }
        idea.useCorrection()
        #expect(idea.brief.answers[1].text.hasSuffix("I’d give it two Saturdays."))
        idea.next()
        idea.next()
        #expect(idea.place == .handoff && idea.canSend)
        idea.sendAnswers()
        await idea.workSettled()
        let preview = try await passAll(idea)
        #expect(preview.text.contains("Budget: two Saturdays."))
        idea.write()
        await idea.workSettled()
        guard case .written(let path, _) = idea.standing else { Issue.record("\(idea.standing)"); return }
        #expect(try String(contentsOfFile: path, encoding: .utf8) == preview.text)
    }
}
