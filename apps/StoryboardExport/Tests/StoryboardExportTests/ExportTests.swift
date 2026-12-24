import Foundation
import Testing
@testable import StoryboardExport

private let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Fixtures/TrailJournal")
let trailPlan = try! Data(contentsOf: fixture.appending(path: "keyframes.md"))
private let preview = try! Data(contentsOf: fixture.appending(path: "preview.json"))
let trailReview = try! Data(contentsOf: fixture.appending(path: "storyboard.json"))
/// The same plan's companion before anyone corrects it.
let trailProposal = try! Data(contentsOf: fixture.appending(path: "proposed.json"))
private let review = trailReview

private func replace(_ data: Data, _ old: String, _ new: String) -> Data {
    Data(String(decoding: data, as: UTF8.self).replacingOccurrences(of: old, with: new).utf8)
}

@Test func revision() {
    let good = check(plan: trailPlan, preview: preview, review: review)
    #expect(good.status == "done")
    #expect(good.summary?.stepCount == 7)
    #expect(good.planSHA256 == "96a274c659a54992da1ecfc93f9cd80a8b52d53faee2e113db16059d622f8eba")
    for (old, new) in [("Journal", "journal"), ("é", "e\u{301}")] {
        let original = replace(trailPlan, "Journal", old)
        let updated = replace(original, old, new)
        let staged = replace(replace(preview, "Journal", old), good.planSHA256, sha256(original))
        let edited = replace(review, good.planSHA256, sha256(updated))
        #expect(check(plan: updated, preview: staged, review: edited).problems.contains { $0.code == "staleRevision" })
    }
    for verdict in ["failed", "unavailable"] {
        #expect(check(plan: trailPlan, preview: replace(preview, "passed", verdict), review: review).status == "refused")
    }
}

@Test func invalidFields() {
    for (old, new) in [
        ("record-note", "brief"), ("record-note", "record"), ("record-note", "hear-note"),
        (#""to": "capture""#, #""to": "return""#), (#""S1""#, #""S9""#),
        ("Never share", "Always share"), (#""id": "C2""#, #""id": "C3""#),
        (#""project":"#, #""extra":1,"project":"#), (#""goal":"#, #""goal":"x","goal":"#),
        ("Two Saturdays", ""), ("Two Saturdays", String(repeating: "🦊", count: 81)),
        ("Two Saturdays", "\u{2028}"), ("Solo hikers", String(repeating: "a", count: 361)),
        (#""fixed": true"#, #""fixed": 1"#), (#""gate": "human""#, #""gate": "auto""#)
    ] {
        let bad = replace(review, old, new)
        #expect(check(plan: trailPlan, preview: preview, review: bad).status == "refused", "\(old) -> \(new)")
    }
}

@Test func relations() throws {
    var value = try JSONDecoder().decode(Review.self, from: review)
    func refused(_ value: Review) throws -> Bool {
        check(plan: trailPlan, preview: preview, review: try JSONEncoder().encode(value)).status == "refused"
    }
    value.gaps.swapAt(0, 1)
    #expect(try refused(value))
    value.gaps.swapAt(0, 1)
    value.constraints.append(Constraint(id: "C3", text: "Extra"))
    #expect(try refused(value))
    value.constraints.removeLast(2)
    #expect(try refused(value))
}

@Test func publication() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appending(path: "export-tests-\(UUID())")
    try fm.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: root) }
    let out = root.appending(path: "pair")
    let input = root.appending(path: "review.json")
    func publish() throws -> Report {
        try write(plan: fixture.appending(path: "keyframes.md"), preview: fixture.appending(path: "preview.json"),
                  review: input, confirm: sha256(review), out: out)
    }
    try (review + Data([32])).write(to: input)
    #expect(try publish().status == "refused")
    #expect(!fm.fileExists(atPath: out.path))
    try review.write(to: input)
    #expect(throws: Problem.self) {
        try publishPair(plan: trailPlan, review: review, out: out) { data, url in
            if url.lastPathComponent == "storyboard.json" { throw Problem("failure", "Injected failure.") }
            try data.write(to: url)
        }
    }
    #expect(try fm.contentsOfDirectory(atPath: root.path) == ["review.json"])
    #expect(try publish().status == "done")
    #expect(try Data(contentsOf: out.appending(path: "keyframes.md")) == trailPlan)
    let copy = try Data(contentsOf: out.appending(path: "storyboard.json"))
    #expect(copy == review)
    #expect(try JSONDecoder().decode(Review.self, from: copy) == JSONDecoder().decode(Review.self, from: review))
    try Data([42]).write(to: out.appending(path: "keyframes.md"))
    #expect(try publish().status == "refused")
    #expect(try Data(contentsOf: out.appending(path: "keyframes.md")) == Data([42]))
}

@Test func previewBindsBothTextAndRevision() {
    let hash = sha256(trailPlan)
    let staged = replace(replace(preview, "Journal", "Café"), hash, sha256(replace(trailPlan, "Journal", "Cafe\u{301}")))
    let source = replace(trailPlan, "Journal", "Cafe\u{301}")
    let companion = replace(replace(review, hash, sha256(source)), "Journal", "Cafe\u{301}")
    #expect(check(plan: source, preview: staged, review: companion).problems.map(\.code) == ["staleRevision"])
    let wrongHash = replace(preview, hash, String(repeating: "0", count: 64))
    #expect(check(plan: trailPlan, preview: wrongHash, review: review).problems.map(\.code) == ["staleRevision"])
    // A preview can be of a staged plan nobody accepted, so the exporter says only what it knows.
    #expect(check(plan: source, preview: staged, review: companion).problems.map(\.message) == ["keyframes.md isn't the plan in the preview."])
}

@Test func scalarBoundaries() throws {
    var value = try JSONDecoder().decode(Review.self, from: review)
    value.frames[0].title = String(repeating: "e\u{301}", count: 40)
    value.frames[0].proof = String(repeating: "🌲", count: 360)
    func status(_ value: Review) throws -> String {
        check(plan: trailPlan, preview: preview, review: try JSONEncoder().encode(value)).status
    }
    #expect(try status(value) == "done")
    value.frames[0].title += "x"
    #expect(try status(value) == "refused")
    value.frames[0].title = "Agree on the walk"
    for budget in ["   ", "a\u{0}", "a\u{1f}", "a\u{7f}", "a\u{2029}"] {
        value.project.budget = budget
        #expect(try status(value) == "refused")
    }
}

@Test func competingEmptyFolderSurvivesRename() throws {
    let fm = FileManager.default
    let out = fm.temporaryDirectory.appending(path: "export-tests-\(UUID())")
    defer { try? fm.removeItem(at: out) }
    do {
        try publishPair(plan: trailPlan, review: review, out: out) { data, url in
            try data.write(to: url)
            if url.lastPathComponent == "storyboard.json" {
                try fm.createDirectory(at: out, withIntermediateDirectories: false)
            }
        }
        Issue.record("The export replaced a competing folder.")
    } catch let problem as Problem {
        #expect(problem.code == "outputExists")
    }
    #expect(try fm.contentsOfDirectory(atPath: out.path).isEmpty)
}

@Test func wrappedConstraintMatchesOnlyExactText() throws {
    let wrapped = replace(trailPlan, "hiker’s location", "hiker’s\n  café")
    let staged = replace(replace(preview, "hiker’s location", "hiker’s\\n  café"), sha256(trailPlan), sha256(wrapped))
    let companion = replace(replace(review, "hiker’s location", "hiker’s café"), sha256(trailPlan), sha256(wrapped))
    #expect(check(plan: wrapped, preview: staged, review: companion).status == "done")
    let edited = replace(companion, "café", "cafe\u{301}")
    #expect(check(plan: wrapped, preview: staged, review: edited).problems.map(\.code) == ["changedConstraint"])
}
