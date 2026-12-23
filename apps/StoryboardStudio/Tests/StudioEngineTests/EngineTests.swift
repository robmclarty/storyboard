import Foundation
import StudioCore
import StudioFixtures
import Testing
@testable import StudioEngine

@Suite("The planner through its command line")
struct RealPlanner {
    @Test("a quick interview runs from its questions to a written plan, with exactly the previewed bytes")
    func whole() async throws {
        let project = try await Project(named: "mon café & notes")
        defer { project.close() }
        #expect(try await project.planner.status() == nil)
        guard case .questions(_, let questions) = try await project.planner.start() else { Issue.record("no questions"); return }
        #expect(questions.map(\.id) == ["intake-1", "intake-2", "intake-3"])
        #expect(questions.map(\.text) == Role.intakeQuestions.map(\.text))

        let heard = Heard()
        let reply = try await project.planner.send(Project.answers) { heard.hear($0) }
        #expect(heard.all.first == "Reading your answers…")
        #expect(heard.all.last == "Drafting keyframes.md…")
        let status = try #require(try await project.planner.status())
        #expect(status.next == .play)
        #expect(status.answers.map(\.text) == ["Notes for one writer.", "A writer finds a note. Two weekends.", "Never send a note anywhere."])
        #expect(status.answers.map(\.sent) == [true, true, true])

        try await project.pass(from: reply)
        let preview = try await project.planner.preview()
        #expect(preview.canBeWritten)
        #expect(URL(filePath: preview.path).standardizedFileURL.path == project.plan.standardizedFileURL.path)
        #expect(project.written == nil)
        guard case .accepted(let path, let snippet) = try await project.planner.accept(revision: preview.revision, report: { _ in }) else { Issue.record("not accepted"); return }
        #expect(path == preview.path)
        #expect(snippet.contains("keyframes.md"))
        #expect(project.written == preview.text)
    }

    @Test("a plan another client changed after the preview isn't published, and nothing is written")
    func changedInBetween() async throws {
        let project = try await Project()
        defer { project.close() }
        try await project.review()
        let seen = try await project.planner.preview()

        let other = try await Project.planner(for: project.folder)
        guard case .accept(let id) = try await other.look() else { Issue.record("nothing to correct"); return }
        try await project.pass(from: other.send([id: "I meant two Saturdays."]) { _ in })

        guard case .refused(let problem) = try await project.planner.accept(revision: seen.revision, report: { _ in }) else { Issue.record("it was published"); return }
        #expect(problem.contains("no longer the one you reviewed"))
        #expect(project.written == nil)
        let fresh = try await project.planner.preview()
        #expect(fresh.revision != seen.revision)
        // The planner wraps the plan's lines, so the words can fall on either side of a break.
        #expect(fresh.text.replacingOccurrences(of: "\n", with: " ").contains("I meant two Saturdays."))
    }

    @Test("a file already there is reported, and left as it was")
    func existing() async throws {
        let project = try await Project()
        defer { project.close() }
        try await project.review()
        try "# mine\n".write(to: project.plan, atomically: true, encoding: .utf8)
        let preview = try await project.planner.preview()
        #expect(preview.exists)
        #expect(!preview.canBeWritten)
        guard case .refused(let problem) = try await project.planner.accept(revision: preview.revision, report: { _ in }) else { Issue.record("it was published"); return }
        #expect(problem.contains("never writes over one"))
        #expect(project.written == "# mine\n")
    }

    @Test("a plan whose check fails can be read and can't be written")
    func failingCheck() async throws {
        let broken: [String: Any] = ["intent": "Notes.", "items": [["section": "principles", "slug": "cites", "text": "As [D9 (sync)] settles.", "because": NSNull()]], "open": []]
        let project = try await Project(script: ["draft": [broken]])
        defer { project.close() }
        try await project.review()
        let preview = try await project.planner.preview()
        #expect(preview.check.verdict == .failed)
        #expect(!preview.check.findings.isEmpty)
        #expect(!preview.canBeWritten)
        guard case .refused = try await project.planner.accept(revision: preview.revision, report: { _ in }) else { Issue.record("it was published"); return }
        #expect(project.written == nil)
    }

    @Test("a failed model call takes nothing, and the same answers can be sent again")
    func failedCall() async throws {
        let project = try await Project(script: ["fail": "interpret"])
        defer { project.close() }
        _ = try await project.planner.start()
        guard case .error(let problem) = try await project.planner.send(Project.answers, report: { _ in }) else { Issue.record("no error"); return }
        #expect(problem.contains("interpret call failed"))
        #expect(try await project.planner.status()?.next == .answer)
        let healthy = try await Project.planner(for: project.folder)
        guard case .chunk = try await healthy.send(Project.answers, report: { _ in }) else { Issue.record("no draft"); return }
    }

    @Test("work that stopped after the answers were taken goes on without sending them again")
    func resuming() async throws {
        let project = try await Project(script: ["fail": "draft"])
        defer { project.close() }
        _ = try await project.planner.start()
        guard case .error = try await project.planner.send(Project.answers, report: { _ in }) else { Issue.record("no error"); return }
        let status = try #require(try await project.planner.status())
        #expect(status.next == .draft)
        #expect(!status.next.isWaiting)
        let healthy = try await Project.planner(for: project.folder)
        guard case .chunk = try await healthy.resume(report: { _ in }) else { Issue.record("no draft"); return }
        #expect(try await healthy.status()?.metrics.answered == 3)
    }

    @Test("stopping a slow call ends its whole process group and leaves the session waiting")
    func stopping() async throws {
        let project = try await Project(script: ["delay": 60_000])
        defer { project.close() }
        _ = try await project.planner.start()
        let planner = project.planner
        let heard = Heard()
        let sending = Task { try await planner.send(Project.answers) { heard.hear($0) } }
        while heard.all.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        sending.cancel()
        await #expect(throws: PlannerProblem.stopped) { try await sending.value }
        #expect(try await planner.status()?.next == .answer)
    }

    @Test("stopping ends the model's own command, which the planner starts apart from itself")
    func stoppingTheModel() async throws {
        let slow = try await SlowModel()
        defer { slow.close() }
        let planner = slow.planner
        _ = try await planner.start()
        let sending = Task { try await planner.send(Project.answers) { _ in } }
        while slow.claude == nil { try await Task.sleep(for: .milliseconds(20)) }
        let claude = try #require(slow.claude), clock = ContinuousClock(), asked = clock.now
        #expect(kill(claude, 0) == 0)
        sending.cancel()
        await #expect(throws: PlannerProblem.stopped) { try await sending.value }
        // It's asked, not killed. Killed, the planner couldn't end the model's command on its way out.
        #expect(clock.now - asked < .seconds(2))
        while kill(claude, 0) == 0, clock.now - asked < .seconds(5) { try await Task.sleep(for: .milliseconds(20)) }
        #expect(kill(claude, 0) != 0, "the model went on working for nobody")
        #expect(try await planner.status()?.next == .answer)
    }

    @Test("whatever a stopped program leaves running goes with it", .timeLimit(.minutes(1)))
    func strays() async throws {
        let note = FileManager.default.temporaryDirectory.appending(path: "stray-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: note) }
        // It goes when it's asked to. What it started doesn't, and holds nothing of it open.
        let script = "(trap '' TERM; exec sleep 60 >/dev/null 2>&1) & echo $! > '\(note.path)'; wait"
        let running = Task { try await Command(executable: URL(filePath: "/bin/sh"), arguments: ["-c", script], environment: [:]).run() }
        func stray() -> pid_t? { (try? String(contentsOf: note, encoding: .utf8)).flatMap { pid_t($0.trimmed) } }
        while stray() == nil { try await Task.sleep(for: .milliseconds(10)) }
        running.cancel()
        await #expect(throws: PlannerProblem.stopped) { try await running.value }
        let left = try #require(stray()), clock = ContinuousClock(), end = clock.now + .seconds(3)
        while kill(left, 0) == 0, clock.now < end { try await Task.sleep(for: .milliseconds(10)) }
        #expect(kill(left, 0) != 0)
    }

    @Test("a tiny change gets the planner's own words and no plan")
    func tiny() async throws {
        let project = try await Project(script: ["size": "tiny"])
        defer { project.close() }
        _ = try await project.planner.start()
        guard case .noPlanner(let message) = try await project.planner.send(Project.answers, report: { _ in }) else { Issue.record("it planned"); return }
        #expect(!message.isEmpty)
    }

    @Test("a preview before the review has ended says why there's none")
    func early() async throws {
        let project = try await Project()
        defer { project.close() }
        _ = try await project.planner.start()
        await #expect(throws: PlannerRefusal.self) { try await project.planner.preview() }
    }
}

@Suite("The scripted planner")
struct ScriptedPlanner {
    static let answers = Dictionary(uniqueKeysWithValues: Role.allCases.map { ($0.questionID, Demo.answers[$0.rawValue]) })

    @Test("goes through the same steps, and writes the reviewed plan in a folder of its own")
    func whole() async throws {
        let planner = DemoPlanner(pace: .zero)
        defer { try? FileManager.default.removeItem(at: planner.project.deletingLastPathComponent()) }
        guard case .questions = await planner.start(), case .chunk(let chunk) = try await planner.send(Self.answers, report: { _ in }) else { Issue.record("no draft"); return }
        guard case .accept = try await planner.send([chunk.id: ""], report: { _ in }) else { Issue.record("no accept"); return }
        let preview = try await planner.preview()
        guard case .refused = try await planner.accept(revision: "other", report: { _ in }) else { Issue.record("wrong revision written"); return }
        #expect(!FileManager.default.fileExists(atPath: preview.path))
        guard case .accepted(let path, _) = try await planner.accept(revision: preview.revision, report: { _ in }) else { Issue.record("not accepted"); return }
        #expect(try String(contentsOfFile: path, encoding: .utf8) == preview.text)
    }

    @Test("a correction brings a fresh draft that has to be reviewed again")
    func correcting() async throws {
        let planner = DemoPlanner(pace: .zero)
        _ = await planner.start()
        guard case .chunk(let chunk) = try await planner.send(Self.answers, report: { _ in }) else { Issue.record("no draft"); return }
        _ = try await planner.send([chunk.id: ""], report: { _ in })
        let before = try await planner.preview()
        guard case .chunk(let again) = try await planner.send([chunk.id: "Only in autumn."], report: { _ in }) else { Issue.record("no redraft"); return }
        #expect(again.text.contains("Only in autumn."))
        _ = try await planner.send([again.id: ""], report: { _ in })
        #expect(try await planner.preview().revision != before.revision)
    }
}

@Suite("Finding what the planner needs")
struct Finding {
    @Test("the shell's environment has a path and a home, whatever a profile prints")
    func shell() async {
        let environment = await LoginShell.environment()
        #expect(environment["PATH"]?.isEmpty == false)
        #expect(environment["HOME"]?.isEmpty == false)
    }

    @Test("a missing planner and a missing Node are told apart")
    func missing() async throws {
        await #expect(throws: PlannerProblem.noEngine) { try await Engine.locate(environment: ["STORYBOARD_ENGINE": "/nowhere"]) }
        let old = FileManager.default.temporaryDirectory.appending(path: "old-node-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: old) }
        let node = old.appending(path: "node")
        try writeCommand("echo v18.0.0", to: node)
        let script = old.appending(path: "engine.js")
        try "".write(to: script, atomically: true, encoding: .utf8)
        // The usual install folders are searched too, so this Mac's own Node may answer instead.
        do {
            let found = try await Engine.locate(environment: ["STORYBOARD_ENGINE": script.path, "PATH": old.path, "HOME": old.path])
            #expect(found.node != node)
        } catch { #expect(error as? PlannerProblem == .oldNode("v18.0.0")) }
    }

    @Test("a project that asks for a Node of its own doesn't get to run the planner on it")
    func projectsNode() async throws {
        let project = try await Project()
        defer { project.close() }
        let standIn = project.folder.deletingLastPathComponent().appending(path: "shims/node"), ran = project.folder.appending(path: "ran")
        // What a version manager puts on the path: it runs the Node a folder asks for, or else the usual one. The usual
        // one here can be a version manager's too, so it's asked which Node it runs.
        let found = try await Engine.locate(environment: project.environment).node
        let usual = String(decoding: try await Command(executable: found, arguments: ["-p", "process.execPath"], environment: project.environment).run().stdout, as: UTF8.self).trimmed
        try writeCommand("[ -x ./node ] && exec ./node \"$@\"\nexec '\(usual)' \"$@\"", to: standIn)
        try writeCommand("touch '\(ran.path)'", to: project.folder.appending(path: "node"))
        let environment = project.environment.merging(["PATH": "\(standIn.deletingLastPathComponent().path):\(project.environment["PATH"] ?? "")"]) { $1 }
        let planner = CLIPlanner(engine: try await Engine.locate(environment: environment), project: project.folder, environment: environment)
        #expect(planner.engine.node.path == standIn.path)
        guard case .questions = try await planner.start() else { Issue.record("no questions"); return }
        #expect(!FileManager.default.fileExists(atPath: ran.path))
    }

    @Test("settings chosen in the app go over the shell's, and a missing key is named and never asked for")
    func settings() {
        let shell = ["OLLAMA_HOST": "mini.local", "STORYBOARD_FRONTIER_MODEL": "opus"]
        let settings = ModelSettings(environment: shell, chosen: ["STORYBOARD_LOCAL_MODEL": "qwen3:4b-instruct", "STORYBOARD_FRONTIER_MODEL": "  "])
        #expect(settings.missing(in: shell).isEmpty)
        #expect(settings.frontierModel == "opus")
        #expect(ModelSettings(environment: shell).missing(in: shell) == ["a local model"])
        var paid = settings
        paid.provider = .anthropic
        #expect(paid.missing(in: shell) == ["ANTHROPIC_API_KEY in your shell profile"])
        #expect(paid.variables["ANTHROPIC_API_KEY"] == nil)
    }

    @Test("Ollama is asked at the address the planner would use, and only for models that can answer from there")
    func ollama() async throws {
        let ollama = try await FakeOllama()
        defer { ollama.close() }
        let found = await Ollama.look(at: " \(ollama.address) ")
        #expect(found.host == ollama.address && found.isHere)
        // Smallest first, without two that only measure text and one that runs on somebody else's machine.
        #expect(found.models?.map(\.name) == ["qwen3:4b-instruct", "gemma4:12b"])
        let nobody = await Ollama.look(at: "127.0.0.1:9")
        #expect(nobody.models == nil && nobody.isHere)

        #expect(Ollama.url(of: "mini.local")?.absoluteString == "http://mini.local:11434/api/tags")
        #expect(Ollama.url(of: "mini.local:8080/v1")?.absoluteString == "http://mini.local:8080/api/tags")
        #expect(Ollama.url(of: "https://ollama.example")?.absoluteString == "https://ollama.example/api/tags")
    }

    @Test("what this Mac has is offered for whatever's blank, and never in place of a choice")
    func offers() {
        let names = ["tiny:1b", "qwen2.5-coder:7b-instruct", "qwen3:4b-instruct-2507-q4_K_M", "gemma4:12b"]
        let found = Ollama(host: Ollama.here, models: names.enumerated().map { .init(name: $1, bytes: $0) })
        var blank = ModelSettings()
        blank.offer(found, hasClaude: true)
        #expect(blank == ModelSettings(localModel: "qwen3:4b-instruct-2507-q4_K_M", ollamaHost: "127.0.0.1:11434", frontierModel: "opus"))

        // Only the person can say which paid model to use, or which of several unlikely ones.
        var chosen = ModelSettings(ollamaHost: "mini.local", provider: .anthropic)
        chosen.offer(Ollama(host: "mini.local", models: [.init(name: "tiny:1b", bytes: 1)]), hasClaude: true)
        #expect(chosen == ModelSettings(ollamaHost: "mini.local", provider: .anthropic))
        var nothing = ModelSettings()
        nothing.offer(Ollama(host: Ollama.here, models: nil), hasClaude: false)
        #expect(nothing == ModelSettings())
    }
}
