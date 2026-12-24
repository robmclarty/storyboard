import Foundation
import CryptoKit

/// Why an export is refused, or, as a note, what to look at before confirming one.
public struct Problem: Error, Encodable, Equatable {
    public let code: String
    public let message: String

    public init(_ code: String, _ message: String) {
        self.code = code
        self.message = message
    }
}

public struct Summary: Encodable, Sendable {
    public let id: String
    public let title: String
    public let goal: String
    public let budget: String
    public let constraints: [Constraint]
    public let frames: [Frame]
    public let gaps: [Gap]
    public let stepCount: Int

    init(_ review: Review) {
        id = review.project.id
        title = review.project.title
        goal = review.project.goal
        budget = review.project.budget
        constraints = review.constraints
        frames = review.frames
        gaps = review.gaps
        stepCount = gaps.reduce(0) { $0 + $1.steps.count }
    }
}

public struct Report: Encodable, Sendable {
    public let planSHA256: String
    public let reviewSHA256: String
    /// The plan's own words, which the goal and the budget are copied from.
    public internal(set) var intent: String?
    public internal(set) var summary: Summary?
    public internal(set) var notes: [Problem] = []
    public internal(set) var problems: [Problem] = []
    public var status: String { problems.isEmpty ? "done" : "refused" }

    public func encode(to encoder: Encoder) throws {
        var output = encoder.container(keyedBy: Keys.self)
        try output.encode(status, forKey: .status)
        try output.encode(planSHA256, forKey: .planSHA256)
        try output.encode(reviewSHA256, forKey: .reviewSHA256)
        try output.encode(intent, forKey: .intent)
        try output.encode(summary, forKey: .summary)
        try output.encode(notes, forKey: .notes)
        try output.encode(problems, forKey: .problems)
    }

    private enum Keys: CodingKey { case status, planSHA256, reviewSHA256, intent, summary, notes, problems }
}

func sha256(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

/// The plan as the planner showed it, with its SHA-256 and whether it passed `keyframes check`.
public struct Preview: Sendable {
    let text: String
    let revision: String
    let passed: Bool

    public init(text: String, revision: String, passed: Bool) {
        (self.text, self.revision, self.passed) = (text, revision, passed)
    }

    /// Reads what `storyboard preview --json` prints.
    init(json: Data) throws {
        struct Printed: Decodable {
            struct Check: Decodable { let verdict: String }
            let kind: String, text: String, revision: String, check: Check
        }
        let printed = try decodePreview(Printed.self, from: json)
        self.init(text: printed.text, revision: printed.revision, passed: printed.kind == "preview" && printed.check.verdict == "passed")
    }
}

public func check(plan: Data, preview: Data, review: Data) -> Report {
    check(plan: plan, preview: try? Preview(json: preview), review: review)
}

/// Without a preview, nothing says the plan was checked, so the export is refused.
public func check(plan: Data, preview: Preview?, review: Data) -> Report {
    var result = Report(planSHA256: sha256(plan), reviewSHA256: sha256(review))
    if let preview {
        if !preview.passed {
            result.problems.append(Problem("previewFailed", "The plan hasn't passed its checks."))
        }
        if preview.revision != result.planSHA256 || Data(preview.text.utf8) != plan {
            // The exporter only knows it was given a preview, not whether anyone accepted that plan.
            result.problems.append(Problem("staleRevision", "keyframes.md isn't the plan in the preview."))
        }
    } else {
        result.problems.append(Problem("invalidPreview", "The preview must be what storyboard preview --json printed."))
    }
    do {
        let value = try decodeStrict(Review.self, from: review)
        result.summary = Summary(value)
        let parsed = try parsePlan(plan)
        result.intent = parsed.intent
        let found = validate(value, plan: parsed, revision: result.planSHA256)
        result.notes = notes(on: value.project, plan: parsed) + found.notes
        result.problems += found.problems
    } catch let problem as Problem {
        result.problems.append(problem)
    } catch {
        result.problems.append(Problem("invalidReview", "The review or plan could not be read."))
    }
    return result
}
