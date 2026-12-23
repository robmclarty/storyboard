import CryptoKit
import Foundation
import StudioCore

/// Plays the planner's part in the Trail Journal, from a script. It asks no model and reaches no
/// network, and the plan it writes goes in a new folder of its own.
///
/// It keeps the planner's rules, so the demo can't show something the real one wouldn't do: a round
/// is sent once, a corrected chunk brings a fresh draft, and only the reviewed revision is written.
public actor DemoPlanner: Planner {
    public nonisolated let isScripted = true
    public nonisolated let project: URL

    private let pace: Duration
    private var next: Status.Next?
    private var said: [Role: String] = [:]
    private var plan = ""
    private var drafts = 0, reviewed = 0, corrections = 0, rounds = 0
    private var pendingCorrection = false

    /// `pace` is how long each step takes. Tests and screenshots use none.
    public init(folder: URL = DemoPlanner.freshFolder(), pace: Duration = .milliseconds(1100)) {
        project = folder
        self.pace = pace
    }

    public static func freshFolder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "Storyboard Studio Demo \(UUID().uuidString.prefix(8))").appending(path: Demo.folder)
    }

    public func status() -> Status? {
        next.map {
            Status(
                next: $0, quick: true, saved: 0,
                answers: Role.allCases.compactMap { role in said[role].map { Status.Said(id: role.questionID, question: role.intake.text, text: $0, sent: true) } },
                metrics: .init(rounds: rounds, answered: said.count, drafts: drafts, reviewed: reviewed, corrections: corrections)
            )
        }
    }

    public func start() -> Reply {
        if next == nil { next = .answer }
        return look()
    }

    public func look() -> Reply {
        switch next {
        case .play: .chunk(chunk)
        case .accept: .accept(id: chunk.id)
        case .accepted: .accepted(path: destination.path, snippet: Self.snippet)
        default: .questions(lens: "frame", Role.intakeQuestions)
        }
    }

    public func send(_ answers: [String: String], report: @escaping Report) async throws -> Reply {
        if next == .answer {
            for role in Role.allCases { said[role] = answers[role.questionID] }
            guard !said.isEmpty else { return .questions(lens: "frame", Role.intakeQuestions) }
            rounds += 1
            report("Reading your answers…")
            try await wait()
            return try await draft(report)
        }
        guard next == .play || next == .accept, answers.count == 1, let reply = answers[chunk.id] else {
            return .error(problem: "That reply isn’t for the chunk being played.")
        }
        if reply.trimmed.isEmpty {
            if next == .play { reviewed += 1 }
        } else {
            report("Applying your correction…")
            try await wait()
            corrections += 1
            pendingCorrection = true
            // The script knows one correction. It can't interpret any other, so it puts the words where a person can see them.
            let success = said[.success] ?? ""
            said[.success] = reply.contains(Demo.spokenCorrection) && success.contains(Demo.time)
                ? success.replacingOccurrences(of: Demo.time, with: Demo.spokenCorrection)
                : [success, reply.trimmed].filter { !$0.isEmpty }.joined(separator: " ")
        }
        if pendingCorrection { return try await draft(report) }
        next = .accept
        return look()
    }

    public func resume(report: @escaping Report) -> Reply { look() }
    public func skipResearch(report: @escaping Report) -> Reply { look() }

    public func preview() throws -> Preview {
        guard next == .accept else { throw PlannerRefusal(problem: "There’s no reviewed draft to preview yet.") }
        return Preview(
            revision: revision, path: destination.path, exists: FileManager.default.fileExists(atPath: destination.path), text: plan, check: .init(verdict: .passed)
        )
    }

    public func accept(revision: String, report: @escaping Report) async throws -> Reply {
        guard next == .accept || next == .accepted else { return .error(problem: "There’s no draft to accept yet.") }
        guard revision == self.revision else { return .refused(problem: "The plan is no longer the one you reviewed, so nothing was written.") }
        if next == .accept {
            report("Checking the draft…")
            try await wait()
            do {
                try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
                try Data(plan.utf8).write(to: destination, options: .withoutOverwriting)
            } catch {
                return .refused(problem: "The demo couldn’t write \(destination.path): \(error.localizedDescription)")
            }
            next = .accepted
        }
        return look()
    }

    private var destination: URL { project.appending(path: "keyframes.md") }
    private var revision: String { SHA256.hash(data: Data(plan.utf8)).map { String(format: "%02x", $0) }.joined() }
    private var chunk: Chunk { Chunk(id: "chunk-1", place: 1, of: 1, text: plan + "\nWhat's wrong or missing?") }

    private func draft(_ report: Report) async throws -> Reply {
        report("Drafting keyframes.md…")
        try await wait()
        plan = Demo.plan(from: said)
        drafts += 1
        reviewed = 0
        pendingCorrection = false
        next = .play
        return look()
    }

    private func wait() async throws {
        do { try await Task.sleep(for: pace) } catch { throw PlannerProblem.stopped }
    }

    private static let snippet = """
    ## Keyframes

    Read `keyframes.md` at the project root before starting a task: intent, constraints, decisions, \
    taste, scenarios and open questions, in a page or two.

    """
}
