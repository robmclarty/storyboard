import Foundation
import StudioCore
import StudioEngine

/// An Ollama with a few models listed and one answer to give, on a port of its own.
public final class FakeOllama {
    private let process = Process(), open = Pipe()
    public let address: String

    public init() async throws {
        let said = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["node", URL(filePath: #filePath).deletingLastPathComponent().appending(path: "fake-ollama").path]
        process.environment = await LoginShell.environment()
        process.standardInput = open
        process.standardOutput = said
        try process.run()
        address = String(decoding: said.fileHandleForReading.availableData, as: UTF8.self).trimmed
    }

    public func close() { try? open.fileHandleForWriting.close() }
}

/// This repository's planner as it's installed, with stand-ins for both of its models: a local one that answers, and
/// a `claude` command that starts, says so, and never finishes. Nothing here can reach a real one.
public final class SlowModel {
    private let root: URL
    private let ollama: FakeOllama
    public let planner: CLIPlanner

    public init() async throws {
        root = FileManager.default.temporaryDirectory.appending(path: "studio-slow-\(UUID().uuidString)")
        let commands = root.appending(path: "bin"), project = root.appending(path: "inkwell")
        for folder in [commands, project] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let claude = commands.appending(path: "claude")
        try "#!/bin/sh\necho $$ > '\(root.path)/claude.pid'\nexec sleep 60\n".write(to: claude, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: claude.path)

        ollama = try await FakeOllama()
        let shell = await LoginShell.environment()
        // Only what's named here, so no key of the person's gets anywhere near it.
        let environment = [
            "PATH": "\(commands.path):\(shell["PATH"] ?? "/usr/bin:/bin")", "HOME": root.path, "STORYBOARD_LOCAL_MODEL": "fake", "OLLAMA_HOST": ollama.address, "STORYBOARD_FRONTIER_MODEL": "opus",
            "STORYBOARD_ENGINE": URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../bin/storyboard.js").standardizedFileURL.path,
        ]
        planner = CLIPlanner(engine: try await Engine.locate(environment: environment), project: project, environment: environment)
    }

    /// The process id of the `claude` command, once it has started.
    public var claude: pid_t? { (try? String(contentsOf: root.appending(path: "claude.pid"), encoding: .utf8)).flatMap { pid_t($0.trimmed) } }

    public func close() {
        ollama.close()
        if let claude { kill(claude, SIGKILL) }
        try? FileManager.default.removeItem(at: root)
    }
}
