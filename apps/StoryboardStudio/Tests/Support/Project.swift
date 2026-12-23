import Foundation
import StudioCore
import StudioEngine

/// The real planner on scripted models, in a project folder of its own.
///
/// Nothing here is mocked on the Swift side: each step starts Node, runs this repository's CLI and
/// reads what it prints. The models are `fake-planner`'s, so no call leaves this Mac.
public struct Project: Sendable {
    public let folder: URL
    /// What starts the planner on scripted models. The app reads the same names from the person's shell.
    public let environment: [String: String]
    public let planner: CLIPlanner

    public static let answers = ["intake-1": "Notes for one writer.", "intake-2": "A writer finds a note. Two weekends.", "intake-3": "Never send a note anywhere."]

    /// `script` is what the models do, as `fake-planner` describes it.
    public init(named name: String = "inkwell", script: [String: Any] = [:]) async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "studio-tests-\(UUID().uuidString)")
        folder = root.appending(path: name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        environment = try Project.environment(for: folder, script: script)
        planner = CLIPlanner(engine: try await Engine.locate(environment: environment), project: folder, environment: environment)
    }

    /// Another client of the same session, whose models follow a script of their own.
    public static func planner(for folder: URL, script: [String: Any] = [:]) async throws -> CLIPlanner {
        let environment = try environment(for: folder, script: script)
        return CLIPlanner(engine: try await Engine.locate(environment: environment), project: folder, environment: environment)
    }

    private static func environment(for folder: URL, script: [String: Any]) throws -> [String: String] {
        let support = URL(filePath: #filePath).deletingLastPathComponent().standardizedFileURL
        let built = support.appending(path: "../../../../dist/cli.js").standardizedFileURL
        guard FileManager.default.fileExists(atPath: built.path) else { throw NotBuilt() }
        let file = folder.deletingLastPathComponent().appending(path: "script-\(UUID().uuidString).json")
        try JSONSerialization.data(withJSONObject: script).write(to: file)
        var environment = ProcessInfo.processInfo.environment
        environment["STORYBOARD_ENGINE"] = support.appending(path: "fake-planner").path
        environment["FAKE_PLANNER"] = file.path
        environment.merge(["STORYBOARD_LOCAL_MODEL": "test", "OLLAMA_HOST": "localhost", "STORYBOARD_FRONTIER_MODEL": "test"]) { $1 }
        return environment
    }

    public var plan: URL { folder.appending(path: "keyframes.md") }
    public var written: String? { try? String(contentsOf: plan, encoding: .utf8) }

    public func close() { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }

    /// Answers intake and passes every chunk, up to the accept.
    public func review() async throws {
        _ = try await planner.start()
        try await pass(from: planner.send(Self.answers) { _ in })
    }

    public func pass(from reply: Reply) async throws {
        var reply = reply
        while case .chunk(let chunk) = reply { reply = try await planner.send([chunk.id: ""]) { _ in } }
        guard case .accept = reply else { throw Unexpected(reply: reply) }
    }

    public struct Unexpected: Error {
        public let reply: Reply
        public init(reply: Reply) { self.reply = reply }
    }

    public struct NotBuilt: Error, CustomStringConvertible {
        public var description: String { "Run pnpm build in the repository first: these tests run the built planner." }
    }
}

/// Lines from the planner, collected across threads.
public final class Heard: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    public init() {}
    public var all: [String] { lock.withLock { lines } }
    public func hear(_ line: String) { lock.withLock { lines.append(line) } }
}
