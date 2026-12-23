import Foundation

/// A question as the planner words it. Its id is what the answer is sent under.
public struct Question: Equatable, Sendable, Codable, Identifiable {
    public let id: String
    public let slots: [String]
    public let text: String
    public let options: [String]
    public let recommended: String?

    public init(id: String, slots: [String] = [], text: String, options: [String] = [], recommended: String? = nil) {
        self.id = id
        self.slots = slots
        self.text = text
        self.options = options
        self.recommended = recommended
    }

    /// Which of the three scenes this question opens, for intake's three questions.
    public var role: Role? { Role.allCases.first { $0.questionID == id } }
}

/// The three things a brief shows, in the order they're asked.
public enum Role: Int, CaseIterable, Sendable {
    case idea, success, boundaries

    public var questionID: String { "intake-\(rawValue + 1)" }
    public var title: String { ["The idea", "Success & time", "Boundaries"][rawValue] }
    public var number: String { "0\(rawValue + 1)" }

    /// Intake's question as `lenses/frame/questions.md` words it. An idea can be spoken before its
    /// project is chosen, so the wording can't wait for the planner. A test holds it to the lens,
    /// and once a project is open the planner's own questions replace it.
    public var intake: Question {
        let text = [
            "What is it, and who's it for?",
            "What would make it a success, and how much time is it worth?",
            "What must it never do?",
        ][rawValue]
        return Question(id: questionID, text: text)
    }

    public static var intakeQuestions: [Question] { allCases.map(\.intake) }
}
