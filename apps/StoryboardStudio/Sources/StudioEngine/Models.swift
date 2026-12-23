import Foundation

/// Which models the planner asks. Keys stay in the person's shell: the app reads whether one is there and never keeps it.
public struct ModelSettings: Equatable, Sendable {
    public enum Provider: String, CaseIterable, Sendable, Identifiable {
        case claude = "claude-cli", anthropic, openrouter
        public var id: String { rawValue }
        public var name: String { ["claude-cli": "Claude Code", "anthropic": "Anthropic API", "openrouter": "OpenRouter"][rawValue] ?? rawValue }
        public var key: String? { ["anthropic": "ANTHROPIC_API_KEY", "openrouter": "OPENROUTER_API_KEY"][rawValue] }
        /// A model as this provider names it, the one the planner's own notes use.
        public var example: String { ["claude-cli": "opus", "anthropic": "claude-opus-5-5", "openrouter": "anthropic/claude-opus-5.5"][rawValue] ?? "" }
    }

    public var localModel: String
    public var ollamaHost: String
    public var provider: Provider
    public var frontierModel: String

    public init(localModel: String = "", ollamaHost: String = "", provider: Provider = .claude, frontierModel: String = "") {
        self.localModel = localModel
        self.ollamaHost = ollamaHost
        self.provider = provider
        self.frontierModel = frontierModel
    }

    /// What the shell sets, with anything chosen in the app over it.
    public init(environment: [String: String], chosen: [String: String] = [:]) {
        func value(_ name: String) -> String {
            [chosen[name], environment[name]].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
        }
        self.init(
            localModel: value("STORYBOARD_LOCAL_MODEL"), ollamaHost: value("OLLAMA_HOST"),
            provider: Provider(rawValue: value("STORYBOARD_FRONTIER_PROVIDER")) ?? .claude, frontierModel: value("STORYBOARD_FRONTIER_MODEL")
        )
    }

    public var variables: [String: String] {
        [
            "STORYBOARD_LOCAL_MODEL": localModel, "OLLAMA_HOST": ollamaHost,
            "STORYBOARD_FRONTIER_PROVIDER": provider.rawValue, "STORYBOARD_FRONTIER_MODEL": frontierModel,
        ].filter { !$0.value.isEmpty }
    }

    /// What still has to be set before anything can be sent.
    public func missing(in environment: [String: String]) -> [String] {
        var missing: [String] = []
        if localModel.isEmpty { missing.append("a local model") }
        if ollamaHost.isEmpty { missing.append("where Ollama runs") }
        if frontierModel.isEmpty { missing.append("a frontier model") }
        if let key = provider.key, (environment[key] ?? "").isEmpty { missing.append("\(key) in your shell profile") }
        return missing
    }

    /// Fills in what's still blank with what this Mac has. It's only an offer: nobody's asked anything until the person
    /// saves it.
    public mutating func offer(_ ollama: Ollama, hasClaude: Bool) {
        if let models = ollama.models {
            if ollamaHost.isEmpty { ollamaHost = ollama.host }
            if localModel.isEmpty, let small = models.first(where: \.suitsSmallWork) { localModel = small.name }
        }
        if frontierModel.isEmpty, provider == .claude, hasClaude { frontierModel = provider.example }
    }

    /// Who reads the answers, for the handoff.
    public var readers: String {
        "\(localModel) on \(ollamaHost), then \(frontierModel) through \(provider.name)"
    }
}

/// What the Ollama at an address has, so nobody needs to know a model's name by heart.
public struct Ollama: Equatable, Sendable {
    public struct Model: Equatable, Sendable, Identifiable {
        public let name: String
        public let bytes: Int
        public var id: String { name }

        public init(name: String, bytes: Int) {
            self.name = name
            self.bytes = bytes
        }

        /// The local model picks a kind and a size from two short lists. One made to follow instructions does that best.
        var suitsSmallWork: Bool { name.contains("instruct") && !name.contains("coder") }

        /// Whether it would take more than half of this Mac's memory. One that takes most of it can lock the Mac up.
        public var isTooBigHere: Bool { bytes > Int(ProcessInfo.processInfo.physicalMemory / 2) }
    }

    /// Where Ollama is when it's on this Mac.
    public static let here = "127.0.0.1:11434"

    public let host: String
    /// The ones that can answer, smallest first. It's nil when nothing answered at the address.
    public let models: [Model]?

    public init(host: String, models: [Model]?) {
        self.host = host
        self.models = models
    }

    /// Whether that's this Mac.
    public var isHere: Bool { ["127.0.0.1", "localhost", "0.0.0.0", "[::1]"].contains { host.contains($0) } }

    /// Asks for its list of models, and nothing else.
    public static func look(at host: String) async -> Ollama {
        let host = host.trimmed.isEmpty ? here : host.trimmed
        let nothing = Ollama(host: host, models: nil)
        guard let url = url(of: host) else { return nothing }
        let quick = URLSessionConfiguration.ephemeral
        quick.timeoutIntervalForRequest = 4
        let session = URLSession(configuration: quick)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200, let list = try? JSONDecoder().decode(List.self, from: data) else { return nothing }
        return Ollama(host: host, models: list.answering)
    }

    /// Reads an address the way the planner does: with no scheme it's http, on Ollama's port unless it names another.
    static func url(of host: String) -> URL? {
        guard !host.contains("://") else { return URL(string: host)?.appending(path: "api/tags") }
        let address = host.prefix { $0 != "/" }
        return URL(string: "http://\(address)\(address.contains(/:\d+$/) ? "" : ":11434")/api/tags")
    }

    struct List: Decodable {
        struct Entry: Decodable {
            struct Details: Decodable { let family: String? }
            let name: String
            let size: Int?
            /// Set when the model really runs on somebody else's machine.
            let remote_host: String?
            let details: Details?
        }
        let models: [Entry]

        /// Leaves out the ones that only measure text, and any that aren't local at all.
        var answering: [Model] {
            models.filter { !$0.name.contains("embed") && !($0.details?.family ?? "").contains("bert") && ($0.remote_host ?? "").isEmpty }
                .map { Model(name: $0.name, bytes: $0.size ?? 0) }.sorted { ($0.bytes, $0.name) < ($1.bytes, $1.name) }
        }
    }
}
