import AppKit
import CryptoKit
import StoryboardExport
import StudioCore
import StudioEngine
import StudioFixtures
import SwiftUI
import Testing
@testable import StudioUI

/// A session with one plan in it, reviewed and waiting to be written. It writes exactly the bytes it showed, as the planner does.
private actor OnePlan: Planner {
    nonisolated let isScripted = true
    nonisolated let project: URL
    /// A folder beside the project, for exports to go in.
    nonisolated let elsewhere: URL
    private let plan: Data
    /// What its check says of the plan once it's written, such as on another day with another Keyframes.
    private var later: StudioCore.Preview.Check
    private var isWritten = false

    /// What its check says from now on.
    func judge(_ check: StudioCore.Preview.Check) { later = check }

    init(_ plan: Data, later: StudioCore.Preview.Check = .init(verdict: .passed)) throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "studio-export-\(UUID().uuidString)")
        (project, elsewhere, self.plan, self.later) = (root.appending(path: "trail-journal"), root.appending(path: "elsewhere"), plan, later)
        for folder in [project, elsewhere] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    }

    nonisolated var file: URL { project.appending(path: "keyframes.md") }
    nonisolated func close() { try? FileManager.default.removeItem(at: project.deletingLastPathComponent()) }

    func status() -> Status? { Status(next: isWritten ? .accepted : .accept, quick: true, saved: 0, answers: [], metrics: .init(rounds: 1, answered: 3, drafts: 1, reviewed: 1, corrections: 0)) }
    func start() -> Reply { look() }
    func look() -> Reply { isWritten ? .accepted(path: file.path, snippet: "") : .accept(id: "chunk-1") }
    func send(_ answers: [String: String], report: @escaping StudioEngine.Report) -> Reply { look() }
    func resume(report: @escaping StudioEngine.Report) -> Reply { look() }
    func skipResearch(report: @escaping StudioEngine.Report) -> Reply { look() }

    /// Once it's written it shows the plan again only while keyframes.md is still those bytes, in the planner's words.
    func preview() throws -> StudioCore.Preview {
        if isWritten {
            guard let onDisk = try? Data(contentsOf: file) else { throw PlannerRefusal(problem: "keyframes.md is no longer in the project.") }
            guard onDisk == plan else { throw PlannerRefusal(problem: "keyframes.md has changed since it was accepted.") }
        }
        let revision = SHA256.hash(data: plan).map { String(format: "%02x", $0) }.joined()
        return .init(revision: revision, path: file.path, exists: isWritten, text: String(decoding: plan, as: UTF8.self), check: isWritten ? later : .init(verdict: .passed))
    }

    func accept(revision: String, report: @escaping StudioEngine.Report) throws -> Reply {
        try plan.write(to: file, options: .withoutOverwriting)
        isWritten = true
        return look()
    }
}

/// The exporter's own example: the Trail Journal's plan, what's proposed for it, and a person's further corrections of that.
private func example(_ name: String) throws -> Data {
    try Data(contentsOf: URL(filePath: #filePath).appending(path: "../../../../StoryboardExport/Fixtures/TrailJournal/\(name)").standardizedFileURL)
}

private func names(in folder: URL) throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() }

/// Opens a project whose plan is waiting, and writes it.
@MainActor private func written(by planner: any Planner) async throws -> Idea {
    let idea = Idea(microphone: { Mouth() })
    idea.open(planner)
    await idea.workSettled()
    idea.write()
    await idea.workSettled()
    guard case .written = idea.standing else { throw TookTooLong() }
    return idea
}

@MainActor @Suite("Exporting for Runciter", .serialized)
struct Exports {
    @Test("the Trail Journal goes out as the exporter's own two files, byte for byte, and its project is left alone")
    func trailJournal() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let idea = try await written(by: planner)
        idea.startExport()
        let shown = try #require(idea.exporting).report
        #expect(shown.status == "done" && shown.notes.isEmpty)
        #expect(try names(in: planner.elsewhere).isEmpty)
        idea.export(shown.reviewSHA256, into: planner.elsewhere)

        let out = planner.elsewhere.appending(path: "trail-journal")
        #expect(try names(in: planner.elsewhere) == ["trail-journal"] && names(in: out) == ["keyframes.md", "storyboard.json"])
        #expect(try Data(contentsOf: out.appending(path: "keyframes.md")) == example("keyframes.md"))
        #expect(try Data(contentsOf: out.appending(path: "storyboard.json")) == example("proposed.json"))
        #expect(idea.exporting == nil && idea.notice?.text == "Exported to elsewhere / trail-journal. Nothing was sent to Runciter.")
        #expect(try names(in: planner.project) == ["keyframes.md"])
    }

    @Test("a review that was corrected goes out as it was corrected, byte for byte")
    func corrected() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let idea = try await written(by: planner)
        idea.startExport()
        // Someone took this one further than the sheet does: it has a milestone more.
        idea.exporting?.review = try JSONDecoder().decode(Review.self, from: example("storyboard.json"))
        idea.export(try #require(idea.exporting).report.reviewSHA256, into: planner.elsewhere)
        let out = planner.elsewhere.appending(path: "trail-journal")
        #expect(try Data(contentsOf: out.appending(path: "keyframes.md")) == example("keyframes.md"))
        #expect(try Data(contentsOf: out.appending(path: "storyboard.json")) == example("storyboard.json"))
    }

    @Test("a milestone, a step and the budget can be corrected, a pasted line break becomes a space, and only what was on screen is written")
    func corrections() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let idea = try await written(by: planner)
        idea.startExport()
        let first = try #require(idea.exporting).report.reviewSHA256
        idea.correctExport(\.frames[1].decision, to: "Can a hiker find a note again?")
        idea.correctExport(\.gaps[0].steps[0].title, to: "Save a note\r\nat a spot\u{7}")
        idea.correctExport(\.project.budget, to: "Three Saturdays")
        // It says when the words aren't the plan's, and leaves that to them.
        #expect(try #require(idea.exporting).report.notes.map(\.code) == ["budget"])

        idea.export(first, into: planner.elsewhere)
        #expect(idea.exporting?.problem == "Nothing was exported. The review isn’t the one that was confirmed. Look it over again.")
        #expect(try names(in: planner.elsewhere).isEmpty)

        idea.export(try #require(idea.exporting).report.reviewSHA256, into: planner.elsewhere)
        let review = try JSONDecoder().decode(Review.self, from: Data(contentsOf: planner.elsewhere.appending(path: "trail-journal/storyboard.json")))
        #expect(review.frames[1].decision == "Can a hiker find a note again?" && review.gaps[0].steps[0].title == "Save a note at a spot " && review.project.budget == "Three Saturdays")
    }

    @Test("a plan that changed since it was reviewed isn't exported, whether it changed before the sheet opened or after", arguments: [true, false])
    func changed(isBefore: Bool) async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let idea = try await written(by: planner)
        let refusal = "Nothing was exported. keyframes.md has changed since it was accepted."
        if !isBefore { idea.startExport() }
        try Data(String(decoding: example("keyframes.md"), as: UTF8.self).replacingOccurrences(of: "Never share", with: "Always share").utf8).write(to: planner.file)
        if isBefore {
            idea.startExport()
            #expect(idea.exporting == nil && idea.problem?.text == refusal)
        } else {
            idea.export(try #require(idea.exporting).report.reviewSHA256, into: planner.elsewhere)
            #expect(idea.exporting?.problem == refusal)
        }
        #expect(try names(in: planner.elsewhere).isEmpty)
    }

    @Test("cancelling changes nothing, and so does going somewhere else")
    func cancelled() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let idea = try await written(by: planner), standing = idea.standing
        for leave in [idea.cancelExport, idea.suspend, idea.close] {
            idea.startExport()
            let confirmed = try #require(idea.exporting).report.reviewSHA256
            leave()
            // A folder chosen after that has nothing to go in it.
            idea.export(confirmed, into: planner.elsewhere)
            #expect(idea.exporting == nil && idea.standing == standing && idea.problem == nil)
        }
        #expect(try names(in: planner.elsewhere).isEmpty && Data(contentsOf: planner.file) == example("keyframes.md"))
    }

    @Test("nothing is written over, or into the project or a Git checkout, and what was corrected is kept for another folder")
    func refused() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let idea = try await written(by: planner), folders = FileManager.default
        let taken = planner.elsewhere.appending(path: "taken"), checkout = planner.elsewhere.appending(path: "checkout/notes")
        try folders.createDirectory(at: taken, withIntermediateDirectories: true)
        try Data("Mine.".utf8).write(to: taken.appending(path: "trail-journal"))
        try folders.createDirectory(at: checkout, withIntermediateDirectories: true)
        try folders.createDirectory(at: planner.elsewhere.appending(path: "checkout/.git"), withIntermediateDirectories: true)

        idea.startExport()
        idea.correctExport(\.project.budget, to: "Three Saturdays")
        let confirmed = try #require(idea.exporting).report.reviewSHA256
        for (folder, reason) in [(taken, "already something named trail-journal"), (planner.project, "inside the project"), (checkout, "The folder you chose is inside “checkout”, which is a Git checkout. Choose a folder outside “checkout”"), (planner.elsewhere.appending(path: "gone"), "No such file")] {
            idea.export(confirmed, into: folder)
            let problem = try #require(idea.exporting?.problem)
            #expect(problem.hasPrefix("Nothing was exported. ") && problem.contains(reason), "\(problem)")
        }
        #expect(try String(contentsOf: taken.appending(path: "trail-journal"), encoding: .utf8) == "Mine.")
        #expect(try names(in: planner.project) == ["keyframes.md"] && names(in: checkout).isEmpty)

        idea.export(confirmed, into: planner.elsewhere)
        #expect(idea.exporting == nil)
        #expect(try String(contentsOf: planner.elsewhere.appending(path: "trail-journal/storyboard.json"), encoding: .utf8).contains("Three Saturdays"))
    }

    /// The same project opened again, as on another day.
    private func openAgain(_ planner: any Planner) async -> Idea {
        let again = Idea(microphone: { Mouth() })
        again.open(planner)
        await again.workSettled()
        return again
    }

    @Test("a plan written before the project was opened goes out as it was accepted, byte for byte")
    func reopened() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        _ = try await written(by: planner)
        let fresh = Idea(microphone: { Mouth() })
        fresh.startExport()
        #expect(fresh.problem == nil && fresh.exporting == nil, "there's no plan yet")

        let again = await openAgain(planner)
        guard case .written = again.standing else { throw TookTooLong() }
        // Opening it doesn't ask the planner about it. Starting an export does.
        #expect(again.reviewed == nil && again.needsRecall)
        await again.recallIfNeeded()
        again.startExport()
        let shown = try #require(again.exporting, "\(again.problem?.text ?? "")")
        #expect(shown.plan == (try example("keyframes.md")) && shown.report.status == "done")
        again.export(shown.report.reviewSHA256, into: planner.elsewhere)
        #expect(try again.exporting == nil && Data(contentsOf: planner.elsewhere.appending(path: "trail-journal/keyframes.md")) == example("keyframes.md"))
    }

    @Test("a plan written before the project was opened isn't exported once it has been edited or removed, whether before it was opened or after, in the planner's words", arguments: [true, false])
    func reopenedChanged(isBefore: Bool) async throws {
        let edits: [(String, (URL) throws -> Void)] = [
            ("Nothing was exported. keyframes.md has changed since it was accepted.", { try Data("# Someone else’s\n".utf8).write(to: $0) }),
            ("Nothing was exported. keyframes.md is no longer in the project.", { try FileManager.default.removeItem(at: $0) }),
        ]
        for (refusal, edit) in edits {
            let planner = try OnePlan(example("keyframes.md"))
            defer { planner.close() }
            _ = try await written(by: planner)
            if isBefore { try edit(planner.file) }
            let again = await openAgain(planner)
            if !isBefore { try edit(planner.file) }
            await again.recallIfNeeded()
            again.startExport()
            #expect(again.exporting == nil && again.problem?.text == refusal, "\(again.problem?.text ?? "")")
            #expect(try names(in: planner.elsewhere).isEmpty)
        }
    }

    @Test("the real planner shows a plan accepted earlier again for export, and refuses it once it has been edited")
    func realPlannerReopened() async throws {
        let project = try await realTrailJournal()
        defer { project.close() }
        try await project.review()
        _ = try await written(by: project.planner)
        let folder = project.folder.deletingLastPathComponent().appending(path: "exports")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let again = await openAgain(project.planner)
        await again.recallIfNeeded()
        again.startExport()
        let shown = try #require(again.exporting, "\(again.problem?.text ?? "")")
        #expect(shown.plan == (try Data(contentsOf: project.plan)))
        again.export(shown.report.reviewSHA256, into: folder)
        #expect(try again.exporting == nil && Data(contentsOf: folder.appending(path: "trail-journal/keyframes.md")) == Data(contentsOf: project.plan))

        try Data(((project.written ?? "") + "\nSlipped in.\n").utf8).write(to: project.plan)
        let edited = await openAgain(project.planner)
        await edited.recallIfNeeded()
        edited.startExport()
        #expect(edited.exporting == nil && edited.problem?.text == "Nothing was exported. keyframes.md has changed since it was accepted.", "\(edited.problem?.text ?? "")")
    }

    @Test("words of theirs that were never sent stay there to copy, whether or not the plan can go")
    func unsent() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let idea = try await written(by: planner)
        idea.displaced = .init(text: "Mine.")
        idea.problem = .init(text: "Yours weren’t sent.", remedy: .copyUnsent)
        idea.startExport()
        #expect(idea.exporting != nil && idea.problem?.remedy == .copyUnsent)
        idea.cancelExport()

        try Data("Changed.".utf8).write(to: planner.file)
        idea.startExport()
        #expect(idea.exporting == nil && idea.problem?.text.contains("has changed") == true && idea.problem?.remedy == .copyUnsent)
        #expect(idea.takeUnsent() == "Mine.")
        idea.startExport()
        #expect(idea.problem?.remedy == Idea.Problem.Remedy.none)
    }

    @Test("asking for it goes quiet first, and asking twice opens one")
    func opened() async throws {
        let planner = try OnePlan(example("keyframes.md")), studio = Shots.studio()
        defer { planner.close() }
        studio.show(try await written(by: planner))
        var shown = 0
        studio.showExport = { _ in shown += 1 }
        studio.idea.isReading = true
        studio.openExport()
        studio.openExport()
        #expect(shown == 1 && !studio.idea.isReading && studio.idea.exporting != nil)
    }

    @Test("corrections in the sheet are asked about before anything takes its place or it's cancelled, and after Cancel the sheet is as it was")
    func leavingCorrections() async throws {
        let planner = try OnePlan(example("keyframes.md")), studio = Shots.studio()
        defer { planner.close() }
        let idea = try await written(by: planner)
        studio.show(idea)
        var asked: [String] = [], agrees = false, folders = 0
        studio.confirm = { _, detail, _ in
            asked.append(detail)
            return agrees
        }
        studio.pickFolder = { folders += 1; return nil }
        studio.showExport = { _ in }

        // Nothing was corrected, so nothing is asked.
        studio.openExport()
        studio.chooseProject()
        try await until("the folder panel") { folders == 1 }
        #expect(asked.isEmpty && idea.exporting == nil)
        studio.openExport()
        studio.cancelExport()
        #expect(asked.isEmpty && idea.exporting == nil, "Cancel and Escape close it at once")

        studio.openExport()
        idea.correctExport(\.project.goal, to: "Hikers hear their own notes again.")
        let corrected = try #require(idea.exporting)
        let leaves: [@MainActor () -> Void] = [
            studio.chooseProject, studio.newIdea, studio.playDemo, { studio.openFromElsewhere(planner.elsewhere) }, studio.cancelExport, studio.goBackToOwnIdea,
        ]
        for leave in leaves {
            let before = asked.count
            leave()
            try await until("the question") { asked.count == before + 1 }
            #expect(asked.last?.contains("corrections in the export") == true)
            #expect(idea.exporting == corrected && studio.idea === idea && studio.isShowingDemo && folders == 1)
        }

        agrees = true
        studio.cancelExport()
        try await until("the sheet to close") { idea.exporting == nil }
        #expect(asked.count == 7 && studio.idea === idea)

        // Going back from the example over a sheet with nothing corrected doesn't ask either.
        studio.openExport()
        #expect(idea.exporting != nil)
        studio.goBackToOwnIdea()
        #expect(asked.count == 7 && idea.exporting == nil && !studio.isShowingDemo)
    }

    @Test("a refusal is asked about again each time an export starts, so a plan put back as it was accepted can go")
    func restored() async throws {
        let planner = try OnePlan(example("keyframes.md")), studio = Shots.studio()
        defer { planner.close() }
        _ = try await written(by: planner)
        try Data("# Someone else’s\n".utf8).write(to: planner.file)
        let again = await openAgain(planner)
        studio.show(again)
        var shown = 0
        studio.showExport = { _ in shown += 1 }

        studio.openExport()
        await studio.exportSettled()
        #expect(shown == 0 && again.problem?.text == "Nothing was exported. keyframes.md has changed since it was accepted.")
        try example("keyframes.md").write(to: planner.file)
        studio.openExport()
        await studio.exportSettled()
        #expect(try shown == 1 && again.exporting?.plan == example("keyframes.md"), "\(again.problem?.text ?? "")")
    }

    @Test("a check without a verdict is asked about again at the next export, which a pass then opens and a refusal then stops", arguments: [true, false])
    func restoredAfterNoVerdict(passesSecond: Bool) async throws {
        let planner = try OnePlan(example("keyframes.md"), later: .init(verdict: .unavailable, problem: "keyframes check reached no verdict on it: it took longer than 30 seconds"))
        defer { planner.close() }
        _ = try await written(by: planner)
        let again = await openAgain(planner), studio = Shots.studio()
        studio.show(again)
        var shown = 0
        studio.showExport = { _ in shown += 1 }

        studio.openExport()
        #expect(studio.isCheckingPlan)
        await studio.exportSettled()
        #expect(!studio.isCheckingPlan && shown == 1 && again.exporting?.refusal == "It can’t be exported: keyframes check reached no verdict on it: it took longer than 30 seconds.")
        studio.cancelExport()
        #expect(again.exporting == nil && again.needsRecall)

        if passesSecond { await planner.judge(.init(verdict: .passed)) } else { try Data("# Someone else’s\n".utf8).write(to: planner.file) }
        studio.openExport()
        await studio.exportSettled()
        if passesSecond {
            #expect(shown == 2 && again.exporting?.report.status == "done" && again.exporting?.refusal == nil, "\(again.problem?.text ?? "")")
        } else {
            // What was kept goes with it, so nothing older stands in for the planner's reason.
            #expect(shown == 1 && again.exporting == nil && again.reviewed == nil && again.problem?.text == "Nothing was exported. keyframes.md has changed since it was accepted.", "\(again.problem?.text ?? "")")
        }
    }

    @Test("an accepted plan that doesn't pass its check now says the check's own words, and a field that's empty says so")
    func failsNow() async throws {
        let checks: [(StudioCore.Preview.Check, String)] = [
            (.init(verdict: .failed, problem: "keyframes check found 1 error and 0 warnings in it"), "It can’t be exported: keyframes check found 1 error and 0 warnings in it."),
            (.init(verdict: .unavailable, problem: "keyframes check reached no verdict on it: it isn't installed"), "It can’t be exported: keyframes check reached no verdict on it: it isn't installed."),
        ]
        for (check, words) in checks {
            let planner = try OnePlan(example("keyframes.md"), later: check)
            defer { planner.close() }
            _ = try await written(by: planner)
            let again = await openAgain(planner)
            await again.recallIfNeeded()
            again.startExport()
            let shown = try #require(again.exporting, "\(again.problem?.text ?? "")")
            #expect(shown.report.status == "refused" && shown.refusal == words, "\(shown.refusal ?? "")")
        }
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let idea = try await written(by: planner)
        idea.startExport()
        #expect(idea.exporting?.refusal == nil)
        idea.correctExport(\.project.budget, to: " ")
        #expect(idea.exporting?.refusal == "Something above is empty or too long.")
    }

    @Test("a corrected goal and title carry into the words proposed from them that nobody touched, and no further")
    func follows() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let idea = try await written(by: planner)
        idea.startExport()
        let proposed = try #require(idea.exporting).review
        #expect(proposed.frames[0].proof == proposed.project.goal && proposed.gaps[0].delegate == "Choose how to build and demonstrate “\(proposed.frames[1].title)”.")
        idea.correctExport(\.project.goal, to: "Hikers hear their own notes again.")
        idea.correctExport(\.frames[1].title, to: "Find it again")
        var review = try #require(idea.exporting).review
        #expect(review.frames[0].proof == "Hikers hear their own notes again." && review.gaps[0].delegate == "Choose how to build and demonstrate “Find it again”.")
        // Words a person wrote stay theirs.
        idea.correctExport(\.frames[0].proof, to: "A hiker nods.")
        idea.correctExport(\.project.goal, to: proposed.project.goal)
        review = try #require(idea.exporting).review
        #expect(review.frames[0].proof == "A hiker nods." && review.project.goal == proposed.project.goal)
    }

    private static let rule = "Never share the hiker’s location with anyone, not even with the people who walk the same trail on the same day."

    /// The real planner on models that draft the Trail Journal's plan.
    private func realTrailJournal() async throws -> StudioFixtures.Project {
        try await StudioFixtures.Project(named: "trail-journal", script: ["draft": [[
            "intent": "Solo hikers leave voice notes along a trail and hear them again when they return to the same spot. The first version has a budget of two Saturdays.",
            "items": [
                ["section": "constraints", "slug": "location", "text": Self.rule, "because": NSNull(), "heldBy": [["kind": "review"]]],
                ["section": "scenarios", "slug": "return", "text": "A hiker finds a note again with their phone in their pocket.", "because": NSNull(), "heldBy": [["kind": "review"]]],
            ],
            "open": [],
        ]]])
    }

    @Test("the real planner's plan goes out as it was written, with every constraint in one piece")
    func realPlanner() async throws {
        let rule = Self.rule, project = try await realTrailJournal()
        defer { project.close() }
        try await project.review()
        let idea = try await written(by: project.planner)
        idea.startExport()
        let shown = try #require(idea.exporting, "\(idea.problem?.text ?? "")").report
        #expect(shown.problems == [] && shown.notes == [])
        let folder = project.folder.deletingLastPathComponent().appending(path: "exports")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        idea.export(shown.reviewSHA256, into: folder)
        let plan = try Data(contentsOf: folder.appending(path: "trail-journal/keyframes.md")), review = try JSONDecoder().decode(Review.self, from: Data(contentsOf: folder.appending(path: "trail-journal/storyboard.json")))
        #expect(plan == (try Data(contentsOf: project.plan)) && String(decoding: plan, as: UTF8.self) == project.written)
        #expect(review.source.sha256 == SHA256.hash(data: plan).map { String(format: "%02x", $0) }.joined())
        #expect(review.constraints.map(\.text) == [rule] && review.project.budget == "Two Saturdays")
    }

    @Test("the demo's plan goes out as it was said, budget and all, with nothing to fill in")
    func demo() async throws {
        let planner = DemoPlanner(pace: .zero), out = planner.project.deletingLastPathComponent().appending(path: "exports")
        defer { try? FileManager.default.removeItem(at: out.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        _ = await planner.start()
        _ = try await planner.send(Dictionary(uniqueKeysWithValues: zip(Role.allCases.map(\.questionID), Demo.answers))) { _ in }
        _ = try await planner.send(["chunk-1": ""]) { _ in }
        let idea = try await written(by: planner)
        idea.startExport()
        let shown = try #require(idea.exporting, "\(idea.problem?.text ?? "")").report
        #expect(shown.status == "done" && shown.notes.isEmpty && shown.summary?.budget == "Two weekends", "\(shown.notes)")
        idea.export(shown.reviewSHA256, into: out)
        #expect(idea.exporting == nil)
        #expect(try names(in: out.appending(path: "trail-journal")) == ["keyframes.md", "storyboard.json"])
    }
}

/// The sheet itself, over a window as the app shows it.
///
/// Putting one together holds the main thread, which would hurry the demo past its pause in another test. Suites
/// here take turns in the order of their files, so this one goes last, long after that.
extension InTheWindow {
@MainActor @Suite("The export sheet")
struct ExportSheets {
    /// A window whose sheets are clear, so a test never puts one in front of anybody.
    private final class Host: NSWindow {
        override func beginSheet(_ sheet: NSWindow, completionHandler: ((NSApplication.ModalResponse) -> Void)? = nil) {
            sheet.alphaValue = 0
            sheet.ignoresMouseEvents = true
            sheet.animationBehavior = .none
            super.beginSheet(sheet, completionHandler: completionHandler)
        }
    }

    /// What VoiceOver has to say, in its order, with what each thing holds.
    private func read(_ element: AnyObject, _ depth: Int = 0) -> [(role: String, label: String, value: String)] {
        guard depth < 24 else { return [] }
        let role = (element.accessibilityRole?() as NSAccessibility.Role?)?.rawValue ?? "", value = (element.accessibilityValue?() as Any?).map { "\($0)" } ?? ""
        // The system names the parts of its own scroll bar.
        guard role != NSAccessibility.Role.scrollBar.rawValue else { return [] }
        return [(role, (element.accessibilityLabel?() as String?) ?? "", value)] + ((element.accessibilityChildren?() as [Any]?) ?? []).flatMap { read($0 as AnyObject, depth + 1) }
    }

    private func press(_ key: Front.Key, _ held: NSEvent.ModifierFlags = [], in sheet: NSWindow) {
        let event = Front.event(key, held, in: sheet)
        if !sheet.performKeyEquivalent(with: event) { sheet.sendEvent(event) }
    }

    /// The app with this planner's plan written, and a window for the sheet to open over.
    private func ready(_ planner: OnePlan) async throws -> (studio: Studio, host: Host) {
        NSApplication.shared.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: NSNumber(value: true), with: "AXEnhancedUserInterface")
        let studio = Shots.studio(), host = Host(contentRect: NSRect(x: -30000, y: -30000, width: 720, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
        studio.show(try await written(by: planner))
        studio.showExport = { idea in host.showExport(of: idea, onExport: { studio.export($0, from: idea) }, onCancel: { studio.cancelExport() }) }
        host.appearance = NSAppearance(named: .darkAqua)
        host.isReleasedWhenClosed = false
        host.orderFront(nil)
        return (studio, host)
    }

    @Test("what doesn't show is pointed out: by its line in the plan, and under the field in a correction")
    func hidden() async throws {
        let planner = try OnePlan(Data(String(decoding: example("keyframes.md"), as: UTF8.self).replacingOccurrences(of: "location.", with: "location.\u{E0053}").utf8))
        defer { planner.close() }
        let (studio, host) = try await ready(planner)
        defer { host.orderOut(nil) }
        studio.openExport()
        let sheet = try #require(host.attachedSheet)
        func says(_ words: String) -> Bool { read(sheet.contentView!).contains { $0.value.contains(words) } }
        try await until("the plan's line") { says("don’t show, on line 9.") }
        #expect(!says("Part of this doesn’t show"))
        studio.idea.correctExport(\.frames[0].title, to: "Agree \u{202E}on the brief")
        try await until("the field's own words") { says("Part of this doesn’t show") }
        studio.idea.cancelExport()
        try await until("the sheet to close") { host.attachedSheet == nil }
    }

    @Test("⌘Z undoes typing in a field of the sheet, in what's written as well as what shows, and never a step of the idea behind it")
    func undo() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let (studio, host) = try await ready(planner)
        defer { host.orderOut(nil) }
        studio.openExport()
        let sheet = try #require(host.attachedSheet)
        #expect(Commands.typing(in: sheet) == nil && !Commands.isIdeaWindow(sheet), "with no field chosen, ⌘Z has nothing here to undo")
        let budget = try #require(Front.field("Two Saturdays", in: sheet.contentView))
        sheet.makeFirstResponder(budget)
        let typing = try #require(Commands.typing(in: sheet))
        typing.insertText("Three Saturdays", replacementRange: NSRange(location: 0, length: 13))
        try await until("the correction") { studio.idea.exporting?.review.project.budget == "Three Saturdays" }
        #expect(typing.undoManager?.canUndo == true)
        for (words, held) in [("Two Saturdays", .command), ("Three Saturdays", [.command, .shift]), ("Two Saturdays", .command)] as [(String, NSEvent.ModifierFlags)] {
            #expect(Front.choose(.letter("z"), held, in: sheet, of: studio))
            try await until("\(words) in what's written") { studio.idea.exporting?.review.project.budget == words }
            #expect(budget.stringValue == words)
        }
        #expect(studio.idea.exporting?.isCorrected == false, "undone, so there's nothing to ask about")
        studio.idea.cancelExport()
        try await until("the sheet to close") { host.attachedSheet == nil }
    }

    @Test("it opens with nothing selected, names every field, and goes to the folder and the files by its own keys, never by Return")
    func byKeyboard() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let (studio, host) = try await ready(planner)
        defer { host.orderOut(nil) }
        var folders = 0
        studio.pickExportFolder = { folders += 1; return folders == 1 ? nil : planner.elsewhere }

        studio.openExport()
        let sheet = try #require(host.attachedSheet)
        try await until("the sheet to be read") { read(sheet.contentView!).contains { $0.label == "Export These Files…" } }
        #expect(!(sheet.firstResponder is NSText), "the next key would replace what's selected")
        #expect(sheet.effectiveAppearance.name == NSApplication.shared.effectiveAppearance.name && sheet.frame.width <= 720 && sheet.frame.height <= 600)
        let spoken = read(sheet.contentView!)
        #expect(spoken.first { $0.role == "AXHeading" }?.label == "Export for Runciter")
        let fields = spoken.filter { $0.role == "AXTextField" }.map(\.label)
        #expect(fields.count == 19 && Set(fields).count == 19 && fields.starts(with: ["Goal", "Budget", "Milestone 1, Title"]) && fields.contains("Between milestones 1 and 2, Step 2"), "\(fields)")
        #expect(spoken.filter { $0.role == "AXButton" }.map(\.label) == ["Show keyframes.md", "Show storyboard.json", "Cancel", "Export These Files…"])
        #expect(spoken.contains { $0.value.contains("Nothing is sent to Runciter") })

        // What's typed is what's written.
        let budget = try #require(Front.field("Two Saturdays", in: sheet.contentView))
        sheet.makeFirstResponder(budget)
        try #require(sheet.firstResponder as? NSTextView).insertText("Three Saturdays", replacementRange: NSRange(location: 0, length: 13))
        sheet.contentView!.layoutSubtreeIfNeeded()
        press(.enter, in: sheet)
        press(.enter, .command, in: sheet)
        try await Task.sleep(for: .milliseconds(50))
        #expect(folders == 0 && studio.idea.exporting != nil)
        // Leaving the folder unchosen comes back to the sheet, with nothing written.
        press(.letter("e"), [.command, .shift], in: sheet)
        try await until("the first folder") { folders == 1 }
        #expect(host.attachedSheet === sheet && studio.idea.exporting != nil)
        #expect(try names(in: planner.elsewhere).isEmpty)
        press(.letter("e"), [.command, .shift], in: sheet)
        try await until("the sheet to close") { host.attachedSheet == nil && !sheet.isVisible }
        #expect(try String(contentsOf: planner.elsewhere.appending(path: "trail-journal/storyboard.json"), encoding: .utf8) == String(decoding: example("proposed.json"), as: UTF8.self).replacingOccurrences(of: "Two Saturdays", with: "Three Saturdays"))

        // Escape leaves it, and nothing more is written.
        studio.openExport()
        let another = try #require(host.attachedSheet)
        try await until("the second sheet") { read(another.contentView!).contains { $0.label == "Cancel" } }
        press(.escape, in: another)
        try await until("the second sheet to close") { host.attachedSheet == nil }
        #expect(studio.idea.exporting == nil)
        #expect(try names(in: planner.elsewhere) == ["trail-journal"])
    }
}
}

/// What the app itself does about corrections that only the sheet holds, in its own window.
extension InTheWindow {
@MainActor @Suite("Leaving the export sheet")
struct LeavingTheSheet {
    /// Counts how often the app is asked to quit. It never agrees, since that would end the tests.
    private final class Quitting: NSObject, NSApplicationDelegate {
        var asked = 0
        func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
            asked += 1
            return .terminateCancel
        }
    }

    /// The app with its window open, and this planner's plan in the export sheet with one correction.
    private func corrected(_ planner: OnePlan) async throws -> (app: StudioApp, studio: Studio, window: NSWindow, sheet: NSWindow) {
        let studio = Shots.studio(), app = StudioApp(Launch(["--size", "900x700"]), studio: studio), window = app.openWindow()
        window.ignoresMouseEvents = true
        studio.show(try await written(by: planner))
        studio.openExport()
        studio.idea.correctExport(\.project.goal, to: "Hikers hear their own notes again.")
        return (app, studio, window, try #require(window.attachedSheet))
    }

    private func button(_ title: String, in view: NSView?) -> NSButton? {
        guard let view else { return nil }
        return (view as? NSButton).flatMap { $0.title == title ? $0 : nil } ?? view.subviews.lazy.compactMap { button(title, in: $0) }.first
    }

    @Test("the question opens over the sheet. Return chooses nothing, Escape keeps the sheet as it was, and agreeing closes both")
    func question() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let (app, studio, window, sheet) = try await corrected(planner)
        defer { withExtendedLifetime(app) { window.orderOut(nil) } }
        let before = try #require(studio.idea.exporting)

        func ask() async throws -> NSWindow {
            studio.cancelExport()
            try await until("the question") { sheet.attachedSheet != nil }
            #expect(window.attachedSheet === sheet, "over the sheet, not in its place")
            return try #require(sheet.attachedSheet)
        }
        func press(_ key: Front.Key, in question: NSWindow) {
            let event = Front.event(key, in: question)
            if !question.performKeyEquivalent(with: event) { question.sendEvent(event) }
        }

        // Return chooses nothing, and Escape is Cancel.
        let first = try await ask()
        press(.enter, in: first)
        try await Task.sleep(for: .milliseconds(300))
        #expect(sheet.attachedSheet === first && studio.idea.exporting == before)
        press(.escape, in: first)
        try await until("the question to close") { sheet.attachedSheet == nil }
        #expect(window.attachedSheet === sheet && studio.idea.exporting == before)

        let question = try await ask()
        try #require(button("Close Export", in: question.contentView)).performClick(nil)
        try await until("the sheet to close") { window.attachedSheet == nil }
        #expect(studio.idea.exporting == nil)
    }

    @Test("the app doesn't quit while the sheet is open, so what was corrected there isn't lost")
    func quitting() async throws {
        let planner = try OnePlan(example("keyframes.md"))
        defer { planner.close() }
        let (app, studio, window, sheet) = try await corrected(planner)
        defer { withExtendedLifetime(app) { window.orderOut(nil) } }
        let before = try #require(studio.idea.exporting), quitting = Quitting(), usual = NSApp.delegate
        NSApp.delegate = quitting
        defer { NSApp.delegate = usual }
        try #require(NSApp.delegate === quitting)

        NSApp.terminate(nil)
        #expect(quitting.asked == 0, "the system refuses before it asks the app")
        #expect(window.attachedSheet === sheet && studio.idea.exporting == before)

        // With the sheet gone it does ask, so it was the sheet that kept it.
        studio.idea.cancelExport()
        try await until("the sheet to close") { window.attachedSheet == nil }
        NSApp.terminate(nil)
        #expect(quitting.asked == 1)
    }
}
}
