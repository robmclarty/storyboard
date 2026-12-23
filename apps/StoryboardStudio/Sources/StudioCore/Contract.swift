import Foundation

/// One chunk of the planner's review, as it's played back.
public struct Chunk: Equatable, Sendable, Decodable {
    public let id: String
    public let place: Int
    public let of: Int
    public let text: String

    public init(id: String, place: Int, of: Int, text: String) {
        self.id = id
        self.place = place
        self.of = of
        self.text = text
    }
}

/// What one `storyboard turn --json` shows. The kinds are the planner's, pinned by its contract test.
public enum Reply: Equatable, Sendable {
    case questions(lens: String, [Question])
    case research(message: String)
    case chunk(Chunk)
    /// The review ended with nothing corrected. Further corrections go under this id.
    case accept(id: String)
    case accepted(path: String, snippet: String)
    case refused(problem: String)
    case noPlanner(message: String)
    case error(problem: String)
}

extension Reply: Decodable {
    private enum Key: String, CodingKey { case kind, lens, questions, message, id, path, snippet, problem }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        switch try values.decode(String.self, forKey: .kind) {
        case "questions": self = .questions(lens: try values.decode(String.self, forKey: .lens), try values.decode([Question].self, forKey: .questions))
        case "research": self = .research(message: try values.decode(String.self, forKey: .message))
        case "chunk": self = .chunk(try Chunk(from: decoder))
        case "accept": self = .accept(id: try values.decode(String.self, forKey: .id))
        case "accepted": self = .accepted(path: try values.decode(String.self, forKey: .path), snippet: try values.decode(String.self, forKey: .snippet))
        case "refused": self = .refused(problem: try values.decode(String.self, forKey: .problem))
        case "no-planner": self = .noPlanner(message: try values.decode(String.self, forKey: .message))
        case "error": self = .error(problem: try values.decode(String.self, forKey: .problem))
        case let kind: throw DecodingError.dataCorruptedError(forKey: .kind, in: values, debugDescription: "This version doesn't know the reply “\(kind)”.")
        }
    }
}

/// The staged plan, exactly as an accept would write it, and the revision that names it.
public struct Preview: Equatable, Sendable, Decodable {
    public struct Check: Equatable, Sendable, Decodable {
        public enum Verdict: String, Sendable, Decodable { case passed, failed, unavailable }
        public struct Finding: Equatable, Sendable, Decodable {
            public let line: Int
            public let severity: String
            public let message: String
        }
        public let verdict: Verdict
        public let problem: String?
        public let findings: [Finding]

        public init(verdict: Verdict, problem: String? = nil, findings: [Finding] = []) {
            self.verdict = verdict
            self.problem = problem
            self.findings = findings
        }
    }

    public let revision: String
    public let path: String
    public let exists: Bool
    public let text: String
    public let check: Check

    public init(revision: String, path: String, exists: Bool, text: String, check: Check) {
        self.revision = revision
        self.path = path
        self.exists = exists
        self.text = text
        self.check = check
    }

    /// Whether an accept could write it. The planner decides again when it's asked to.
    public var canBeWritten: Bool { check.verdict == .passed && !exists }
}

/// Where a session is, read without advancing it.
public struct Status: Equatable, Sendable, Decodable {
    public struct Said: Equatable, Sendable, Decodable {
        public let id: String
        public let question: String
        public let text: String
        /// False while its round still waits.
        public let sent: Bool

        public init(id: String, question: String, text: String, sent: Bool) {
            self.id = id
            self.question = question
            self.text = text
            self.sent = sent
        }
    }

    /// Counts that move whenever the session does, whoever moved it.
    public struct Metrics: Equatable, Sendable, Decodable {
        public let rounds: Int
        public let answered: Int
        public let drafts: Int
        public let reviewed: Int
        public let corrections: Int

        public init(rounds: Int, answered: Int, drafts: Int, reviewed: Int, corrections: Int) {
            self.rounds = rounds
            self.answered = answered
            self.drafts = drafts
            self.reviewed = reviewed
            self.corrections = corrections
        }
    }

    public enum Next: String, Sendable, Decodable {
        case intake, answer, classify, research, ask, draft, play, accept, accepted
        case noPlanner = "no-planner"

        /// Whether asking what's waiting would only read. At any other point it would set a model to work.
        public var isWaiting: Bool { [.intake, .answer, .play, .accept, .accepted, .noPlanner].contains(self) }
    }

    public let next: Next
    public let quick: Bool
    public let saved: Int
    public let answers: [Said]
    public let metrics: Metrics

    public init(next: Next, quick: Bool, saved: Int, answers: [Said], metrics: Metrics) {
        self.next = next
        self.quick = quick
        self.saved = saved
        self.answers = answers
        self.metrics = metrics
    }

    /// What has to be unchanged for something the person reviewed to still be what's waiting.
    public struct Mark: Equatable, Sendable {
        let next: Next
        let saved: Int
        let metrics: Metrics
    }
    public var mark: Mark { Mark(next: next, saved: saved, metrics: metrics) }
}
