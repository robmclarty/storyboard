import Foundation
import StudioCore

/// The planner, as the app talks to it. It owns the session: every question, chunk and plan the app
/// shows comes from here, and nothing here decides what the plan says.
///
/// The app reads where the session is before each step and never repeats a step that may have landed.
public protocol Planner: Sendable {
    /// Whether it follows a script, asking no model and writing only in a folder of its own.
    var isScripted: Bool { get }
    /// The project folder the plan is for.
    var project: URL { get }

    /// Where the session is, or nil before it starts. It never advances the session or asks a model.
    func status() async throws -> Status?
    /// Starts a Quick interview and gives its questions.
    func start() async throws -> Reply
    /// What's waiting for the person. Call it only when `Status.Next.isWaiting`, where it just reads.
    func look() async throws -> Reply
    /// Sends answers, or a reply to a chunk, once. `report` gets what the planner says it's doing.
    func send(_ answers: [String: String], report: @escaping Report) async throws -> Reply
    /// Picks up work that stopped partway, which sets a model to work.
    func resume(report: @escaping Report) async throws -> Reply
    /// Goes on from the research stop without searching the web.
    func skipResearch(report: @escaping Report) async throws -> Reply
    /// The staged plan exactly as it would be written.
    func preview() async throws -> Preview
    /// Writes the plan that `revision` names, or refuses.
    func accept(revision: String, report: @escaping Report) async throws -> Reply
}

public typealias Report = @Sendable (String) -> Void

/// Why the planner couldn't be reached. What it says itself comes back as a `Reply`.
public enum PlannerProblem: Error, Equatable, Sendable {
    case noEngine
    case noNode
    case oldNode(String)
    case couldNotRun(String)
    /// It ran and printed something this app can't read.
    case unreadable(String)
    /// Someone stopped it. What it had finished by then is kept.
    case stopped

    public var message: String {
        switch self {
        case .noEngine: "The planner is missing from this copy of Storyboard Studio. Build the app again with scripts/build."
        case .noNode: "The planner needs Node.js 24 or later, and it isn’t on this Mac’s path. Install it from nodejs.org, then try again."
        case .oldNode(let version): "The planner needs Node.js 24 or later. This Mac’s path has \(version)."
        case .couldNotRun(let why): "The planner couldn’t start. \(why)"
        case .unreadable(let what): "The planner said something this version can’t read. \(what)"
        case .stopped: "The planner was stopped."
        }
    }
}
