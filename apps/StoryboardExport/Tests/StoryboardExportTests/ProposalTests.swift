import Foundation
import Testing
@testable import StoryboardExport

private let sample = """
# Field Notes

## Intent

Record observations
on a walk.

## Principles

- **P1 (simple)**: Use one hand.

## Map

- **M1 (editor)**: Note editor.

## Constraints

- **C1 (local)**: Keep notes
  on this device.
  - because: Walks take place
    offline.
  - held-by: review,
    file:tests/local.swift (new)
- **C2 (free)**: No subscriptions.

## Scenarios

- **S1 (add)**: A walker saves
  a note.
  - held-by: review
- **S2 (read)**: The note appears on reopening.

## Decisions

- **D1 (text)**: Use plain text.
  - because: Anyone can read it.

## Taste

- **T1 (quiet)**: No animations.

## Questions

- **Q1 (later)**: Add photos?
"""

@Test func planExtractsOnlyReviewableItems() throws {
    let plan = try parsePlan(Data(sample.utf8))
    #expect(plan.refs == ["P1", "C1", "C2", "S1", "S2", "D1", "T1"])
    #expect(plan.constraints == [
        Constraint(id: "C1", text: "Keep notes on this device."),
        Constraint(id: "C2", text: "No subscriptions."),
    ])
}

@Test func proposalKeepsOrderAndIdentity() throws {
    let original = try propose(plan: Data(sample.utf8))
    let edited = try propose(plan: Data(sample.replacingOccurrences(of: "note.", with: "record.").utf8))
    #expect(original.project.title == "Field Notes")
    #expect(original.project.goal == "Record observations on a walk.")
    #expect(original.project.budget.isEmpty)
    #expect(original.frames.count == 4)
    #expect(original.frames[1].refs.contains("S1"))
    #expect(original.frames[2].refs.contains("S2"))
    #expect(original.frames.allSatisfy { $0.fixed && $0.gate == "human" })
    #expect(original.gaps.map(\.from) == original.frames.dropLast().map(\.id))
    #expect(original.gaps.map(\.to) == original.frames.dropFirst().map(\.id))
    #expect(original.frames.map(\.id) == edited.frames.map(\.id))
    #expect(original.gaps.map(\.id) == edited.gaps.map(\.id))
    #expect(original.gaps.flatMap(\.steps).map(\.id) == edited.gaps.flatMap(\.steps).map(\.id))
    #expect(original.source.sha256 != edited.source.sha256)
}

@Test func malformedPlanFails() {
    #expect(throws: Problem.self) { try propose(plan: Data([0xff])) }
    #expect(throws: Problem.self) {
        try propose(plan: Data(sample.replacingOccurrences(of: "C2", with: "C1").utf8))
    }
}

@Test func trailBudgetAndGoalComeFromIntent() throws {
    let review = try propose(plan: trailPlan)
    #expect(review.project.id == "trail-journal")
    #expect(review.project.budget == "Two Saturdays")
    #expect(review.project.goal == "Solo hikers leave voice notes along a trail and hear them again when they return to the same spot.")
    #expect(review.frames.count == 3)
}

@Test func planWithoutScenariosStillEndsWithReview() throws {
    let brief = sample.components(separatedBy: "## Scenarios")[0]
    let review = try propose(plan: Data(brief.utf8))
    #expect(review.frames.map(\.id) == ["brief", "review"])
    #expect(review.gaps.count == 1)
}

@Test func longSlugsKeepDistinctIDsWithinBounds() throws {
    let prefix = String(repeating: "very-long-", count: 6)
    let markdown = sample.replacingOccurrences(of: "(add)", with: "(\(prefix)add)")
        .replacingOccurrences(of: "(read)", with: "(\(prefix)read)")
    let review = try propose(plan: Data(markdown.utf8))
    let ids = review.frames.map(\.id) + review.gaps.map(\.id) + review.gaps.flatMap(\.steps).map(\.id)
    #expect(Set(ids).count == ids.count)
    #expect(ids.allSatisfy { $0.count <= 48 })
}

@Test func shortenedSlugCannotHideAnotherScenario() throws {
    let slug = String(repeating: "a", count: 45)
    let short = String(slug.prefix(18)) + "-" + sha256(Data(slug.utf8)).prefix(12)
    let plan = sample.replacingOccurrences(of: "(add)", with: "(\(slug))")
        .replacingOccurrences(of: "(read)", with: "(\(short))")
    let draft = try propose(plan: Data(plan.utf8))
    #expect(Set(draft.frames.map(\.id)).count == 4)
}

@Test func budgetStopsAtSentenceBoundary() throws {
    let plan = sample.replacingOccurrences(of: "on a walk.", with: "on a walk. Budget: Two days! Keep notes private.")
    #expect(try propose(plan: Data(plan.utf8)).project.budget == "Two days")
}
