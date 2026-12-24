import Foundation
import StudioCore
import StudioEngine
import StudioFixtures
import StudioVoice
import Testing
@testable import StudioUI

@MainActor @Suite("Going between ideas and projects")
struct BetweenIdeas {
    /// The app as it opens, with settings of its own and a shell that says what the test says.
    private func studio(_ shell: [String: String] = [:], defaults: UserDefaults? = nil) -> Studio {
        let studio = Studio(defaults: defaults ?? own(), demoPace: .milliseconds(2), demoPlanner: { DemoPlanner(pace: .zero) }, shell: { shell }, microphone: { Mouth() })
        return studio
    }

    private func own() -> UserDefaults {
        let name = "storyboard.studio.tests"
        UserDefaults.standard.removePersistentDomain(forName: name)
        return UserDefaults(suiteName: name)!
    }

    private func write(_ text: String, in idea: Idea) {
        idea.type(0)
        idea.typed(text)
        idea.endTyping()
    }

    @Test("a new idea asks before it loses any words, and starts with none of them")
    func newIdea() async throws {
        let studio = studio()
        var asked: [String] = [], agrees = false
        studio.confirm = { title, detail, _ in
            asked.append("\(title) \(detail)")
            return agrees
        }
        // Nothing would be lost yet, so nothing's asked.
        studio.newIdea()
        #expect(!studio.isShowingDemo && asked.isEmpty)

        write("A map of tide pools.", in: studio.own)
        await studio.own.pinsSettled()
        let mine = studio.own
        studio.newIdea()
        try await until("the question") { asked.count == 1 }
        #expect(asked[0].contains("haven’t been sent"))
        #expect(studio.own === mine && mine.brief.answers[0].text == "A map of tide pools.")

        agrees = true
        studio.newIdea()
        try await until("the new idea") { studio.own !== mine }
        #expect(!studio.own.brief.hasContent && studio.own.listening == nil && studio.idea === studio.own)
    }

    @Test("the example and a person's own idea never mix")
    func demoApart() async throws {
        let studio = studio()
        #expect(studio.isShowingDemo)
        studio.showOwnIdea()
        write("A map of tide pools.", in: studio.own)
        studio.playDemo()
        #expect(studio.idea.isDemo && studio.hasOwnIdea)
        try await until("the example's words") { studio.demo.brief.hasContent }
        #expect(studio.own.brief.answers[0].text == "A map of tide pools.")
        studio.showOwnIdea()
        #expect(studio.idea.brief.answers[0].text == "A map of tide pools." && !studio.demo.isListening)
    }

    @Test("answers go with the first folder that's opened, and once they're sent another folder gets a new idea")
    func projects() async throws {
        let first = try await Project(named: "tide-pools"), second = try await Project(named: "soup")
        defer {
            first.close()
            second.close()
        }
        let studio = studio(first.environment)
        studio.showOwnIdea()
        for (index, text) in ["A map of tide pools.", "Kids find a crab. A weekend.", "Never share where we live."].enumerated() {
            studio.own.type(index)
            studio.own.typed(text)
        }
        studio.own.endTyping()
        let mine = studio.own
        await studio.open(first.folder)
        await studio.own.workSettled()
        #expect(studio.own === mine && mine.project?.path == first.folder.path && mine.brief.answers[0].text == "A map of tide pools." && mine.problem == nil)

        // Not sent yet, so it can still go to a different folder.
        await studio.open(second.folder)
        await studio.own.workSettled()
        #expect(studio.own === mine && mine.project?.path == second.folder.path && mine.canSend)
        mine.sendAnswers()
        await mine.workSettled()
        #expect(mine.isSent && mine.problem == nil)

        await studio.open(first.folder)
        await studio.own.workSettled()
        #expect(studio.own !== mine && studio.own.project?.path == first.folder.path && !studio.own.brief.hasContent && !studio.own.isSent)
        #expect(try await second.planner.status()?.metrics.answered == 3)
    }

    @Test("model settings are remembered and reach the project that's open, and a key is never kept")
    func settings() async throws {
        let project = try await Project()
        defer { project.close() }
        let names = ["STORYBOARD_LOCAL_MODEL", "OLLAMA_HOST", "STORYBOARD_FRONTIER_MODEL"]
        let bare = project.environment.filter { !names.contains($0.key) }, defaults = own()
        let studio = studio(bare, defaults: defaults)
        await studio.open(project.folder)
        await studio.own.workSettled()
        #expect(studio.own.missingSettings().count == 3 && studio.own.problem == nil)
        #expect(try await project.planner.status() == nil)

        studio.use(ModelSettings(localModel: "test", ollamaHost: "localhost", frontierModel: "test"))
        try await until("the planner’s questions", within: .seconds(60)) { studio.own.mark != nil && studio.own.work == nil }
        #expect(studio.own.missingSettings().isEmpty)
        #expect(self.studio(bare, defaults: defaults).models == studio.models)
        let kept = try #require(defaults.dictionary(forKey: "models") as? [String: String])
        #expect(Set(kept.keys) == Set(names + ["STORYBOARD_FRONTIER_PROVIDER"]))
    }

    @Test("quotation marks and apostrophes are set as print sets them, and only on screen")
    func typeset() {
        #expect("Who's it for, and what's \"done\"?".typeset == "Who’s it for, and what’s “done”?")
        #expect("('quoted') the hikers' 'way'".typeset == "(‘quoted’) the hikers’ ‘way’")
    }
}
