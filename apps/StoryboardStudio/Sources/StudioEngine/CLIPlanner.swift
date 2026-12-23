import Foundation
import StudioCore

/// The planner in this repository, one `storyboard` command at a time.
public struct CLIPlanner: Planner {
    public let isScripted = false
    public let project: URL
    let engine: Engine
    let environment: [String: String]

    public init(engine: Engine, project: URL, environment: [String: String]) {
        self.engine = engine
        self.project = project
        self.environment = environment
    }

    /// The session's name, which the planner takes from the folder. It's passed every time, so each
    /// command is about the same session.
    var slug: String { project.lastPathComponent }

    public func status() async throws -> Status? {
        let output = try await run(["status", slug, "--json"])
        if output.status == 0 { return try decode(Status.self, from: output) }
        // Before the first turn it says so on stderr and prints nothing.
        if output.stderr.contains("No session yet") { return nil }
        throw PlannerProblem.unreadable(problem(in: output))
    }

    public func start() async throws -> Reply { try await turn(["--quick", "--no-input"]) }
    public func look() async throws -> Reply { try await turn(["--no-input"]) }

    public func send(_ answers: [String: String], report: @escaping Report) async throws -> Reply {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try await turn([], input: String(decoding: encoder.encode(answers), as: UTF8.self), report: report)
    }

    public func resume(report: @escaping Report) async throws -> Reply { try await turn([], report: report) }
    public func skipResearch(report: @escaping Report) async throws -> Reply { try await turn(["--skip-research"], report: report) }

    public func preview() async throws -> Preview {
        let output = try await run(["preview", slug, "--json"])
        guard output.status == 0 else {
            if case .error(let problem)? = try? JSONDecoder().decode(Reply.self, from: output.stdout) { throw PlannerRefusal(problem: problem) }
            throw PlannerProblem.unreadable(problem(in: output))
        }
        return try decode(Preview.self, from: output)
    }

    public func accept(revision: String, report: @escaping Report) async throws -> Reply {
        try await turn(["--accept", "--revision", revision], report: report)
    }

    private func turn(_ flags: [String], input: String = "", report: @escaping Report = { _ in }) async throws -> Reply {
        let output = try await run(["turn", slug, "--json", "--progress"] + flags, input: input) { line in
            if let step = try? JSONDecoder().decode(Step.self, from: Data(line.utf8)), step.kind == "progress" { report(step.text) }
        }
        return try decode(Reply.self, from: output)
    }

    private struct Step: Decodable {
        let kind: String
        let text: String
    }

    private func run(_ arguments: [String], input: String = "", onLine: @escaping @Sendable (String) -> Void = { _ in }) async throws -> Command.Output {
        try await Command(
            executable: engine.node, arguments: [engine.script.path] + arguments + ["--dir", project.path], environment: environment, folder: project
        ).run(input: input, onLine: onLine)
    }

    private func decode<T: Decodable>(_ type: T.Type, from output: Command.Output) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: output.stdout)
        } catch {
            throw PlannerProblem.unreadable(problem(in: output))
        }
    }

    /// The last thing it said, which is where a crash or a usage error explains itself.
    private func problem(in output: Command.Output) -> String {
        let said = output.stderr.split(separator: "\n").filter { !$0.hasPrefix("{\"kind\":\"progress\"") }.suffix(3).joined(separator: "\n")
        return said.isEmpty ? "It stopped with exit code \(output.status)." : said
    }
}

/// The planner read the session and declined, in its own words.
public struct PlannerRefusal: Error, Equatable, Sendable {
    public let problem: String

    public init(problem: String) { self.problem = problem }
}
