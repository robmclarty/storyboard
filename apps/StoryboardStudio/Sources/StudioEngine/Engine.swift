import Foundation

/// The planner's command line and the Node that runs it.
public struct Engine: Equatable, Sendable {
    public let node: URL
    public let script: URL

    public init(node: URL, script: URL) {
        self.node = node
        self.script = script
    }

    /// Finds both. `STORYBOARD_ENGINE` names another planner script, which the tests use to run the
    /// real planner on scripted models.
    public static func locate(environment: [String: String], resources: URL? = Bundle.main.resourceURL) async throws -> Engine {
        let bundled = resources?.appending(path: "engine/bin/storyboard.js")
        let named = environment["STORYBOARD_ENGINE"].flatMap { $0.isEmpty ? nil : URL(filePath: $0) }
        guard let script = named ?? bundled, FileManager.default.fileExists(atPath: script.path) else { throw PlannerProblem.noEngine }
        return Engine(node: try await findNode(environment: environment), script: script)
    }

    /// Whether the shell would find a command by this name.
    public static func finds(_ command: String, in environment: [String: String]) -> Bool {
        (environment["PATH"] ?? "").split(separator: ":").contains { FileManager.default.isExecutableFile(atPath: "\($0)/\(command)") }
    }

    static let oldestNode = 24

    /// The first Node on the path that's new enough, then the places installers put one.
    private static func findNode(environment: [String: String]) async throws -> URL {
        let home = environment["HOME"] ?? NSHomeDirectory()
        let path = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let usual = ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.volta/bin", "\(home)/.local/share/mise/shims", "\(home)/.asdf/shims"]
        let managed = ["\(home)/.nvm/versions/node", "\(home)/.local/share/fnm/node-versions"].flatMap { root in
            ((try? FileManager.default.contentsOfDirectory(atPath: root)) ?? []).sorted { $0.compare($1, options: .numeric) == .orderedDescending }
                .flatMap { ["\(root)/\($0)/bin", "\(root)/\($0)/installation/bin"] }
        }
        var old: String?
        var tried = Set<String>()
        for folder in path + usual + managed where tried.insert(folder).inserted {
            let node = URL(filePath: folder).appending(path: "node")
            guard FileManager.default.isExecutableFile(atPath: node.path) else { continue }
            guard let output = try? await Command(executable: node, arguments: ["--version"], environment: environment).run(), output.status == 0 else { continue }
            let version = String(decoding: output.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if let major = Int(version.drop { $0 == "v" }.prefix { $0.isNumber }), major >= oldestNode { return node }
            old = old ?? version
        }
        throw old.map(PlannerProblem.oldNode) ?? .noNode
    }
}

/// The person's own shell environment. An app opened from the Finder doesn't get it, and the
/// planner's settings, its keys and the commands it runs are all found there.
public enum LoginShell {
    /// Reads it once, the way a new terminal window would, falling back to this process's own.
    public static func environment() async -> [String: String] {
        let own = ProcessInfo.processInfo.environment
        let shell = own["SHELL"] ?? "/bin/zsh"
        guard FileManager.default.isExecutableFile(atPath: shell) else { return own }
        // A profile can print anything, so the variables are read from between two marks.
        let mark = "storyboard-\(UUID().uuidString)"
        let command = Command(
            executable: URL(filePath: shell), arguments: ["-ilc", "printf '%s' '\(mark)'; /usr/bin/env -0; printf '%s' '\(mark)'"], environment: own,
            folder: URL(filePath: NSHomeDirectory())
        )
        let read = Task { try? await command.run() }
        let limit = Task {
            try? await Task.sleep(for: .seconds(6))
            read.cancel()
        }
        defer { limit.cancel() }
        guard let output = await read.value else { return own }
        let parts = String(decoding: output.stdout, as: UTF8.self).components(separatedBy: mark)
        guard parts.count >= 3 else { return own }
        let found = parts[1].split(separator: "\0").reduce(into: [String: String]()) { found, line in
            let pair = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            if pair.count == 2 { found[String(pair[0])] = String(pair[1]) }
        }
        return own.merging(found) { _, shell in shell }
    }
}
