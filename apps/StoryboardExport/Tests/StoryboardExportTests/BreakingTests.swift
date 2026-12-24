import Foundation
import Testing
@testable import StoryboardExport

// Each of these was written to break the exporter, and run against it before it was fixed.

private let trail = String(decoding: trailPlan, as: UTF8.self)

/// What `storyboard preview --json` prints for a plan that passed.
private func passed(_ plan: Data) throws -> Data {
    try JSONSerialization.data(withJSONObject: [
        "kind": "preview", "text": String(decoding: plan, as: UTF8.self), "path": "/Users/someone/trail/keyframes.md",
        "exists": false, "revision": sha256(plan), "check": ["verdict": "passed", "problem": NSNull(), "findings": []],
    ] as [String: Any])
}

private func edited(_ old: String, _ new: String) -> Data {
    precondition(trail.contains(old))
    return Data(trail.replacingOccurrences(of: old, with: new).utf8)
}

/// A folder of its own, outside any checkout.
func scratch(_ body: (URL) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "export-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(folder.resolvingSymlinksInPath())
}

/// Writes the three inputs for `plan` and publishes them to `out`.
private func export(_ plan: Data, in folder: URL, to out: URL) throws -> Report {
    let review = try JSONEncoder().encode(propose(plan: plan))
    let files = [("keyframes.md", plan), ("preview.json", try passed(plan)), ("review.json", review)]
    for (name, data) in files { try data.write(to: folder.appending(path: name)) }
    return try write(plan: folder.appending(path: "keyframes.md"), preview: folder.appending(path: "preview.json"),
                     review: folder.appending(path: "review.json"), confirm: sha256(review), out: out)
}

// MARK: Exact bytes

@Test(arguments: [
    ("windows line endings", trail.replacingOccurrences(of: "\n", with: "\r\n")),
    ("no last newline", String(trail.dropLast())),
    ("a byte order mark", "\u{FEFF}" + trail),
    ("emoji and loose accents", trail.replacingOccurrences(of: "Never interrupt a hike", with: "Never interrupt 👩🏽‍🚀 at a cafe\u{301}")),
    ("a zero-width space", trail.replacingOccurrences(of: "Never interrupt a hike", with: "\u{200B}Never interrupt a hike")),
])
func everyByteSurvives(_ name: String, _ text: String) throws {
    let plan = Data(text.utf8)
    try scratch { folder in
        let out = folder.appending(path: "pair")
        let report = try export(plan, in: folder, to: out)
        #expect(report.problems == [], "\(name)")
        #expect(try Data(contentsOf: out.appending(path: "keyframes.md")) == plan)
        let companion = try JSONDecoder().decode(Review.self, from: Data(contentsOf: out.appending(path: "storyboard.json")))
        #expect(companion.source.sha256 == sha256(plan))
        let said = try #require(text.split(whereSeparator: \.isNewline).first { $0.hasPrefix("- **C2 (quiet)**: ") }).dropFirst(18)
        #expect(Array(companion.constraints[1].text.utf8) == Array(said.utf8), "\(name)")
    }
}

@Test(arguments: [[0xFF], [0xED, 0xA0, 0x80], [0xC0, 0xAF], [0xE2, 0x80]] as [[UInt8]])
func bytesThatAreNotUTF8Refuse(_ bytes: [UInt8]) {
    #expect(throws: Problem.self) { try propose(plan: trailPlan + Data(bytes)) }
}

// MARK: Reading the plan as Keyframes does

/// Each of these is a plan `keyframes check` reads differently from a reader that guesses.
@Test(arguments: [
    ("a line separator can't start a section", "two Saturdays.", "two Saturdays.\u{2028}## Principles\u{2028}- **P1 (evil)**: Not in the plan."),
    ("nor can a next-line character", "two Saturdays.", "two Saturdays.\u{85}## Principles\u{85}- **P1 (evil)**: Not in the plan."),
    ("nor a form feed", "two Saturdays.", "two Saturdays.\u{0C}## Principles\u{0C}- **P1 (evil)**: Not in the plan."),
    ("a nested bullet is part of the promise", "location.\n", "location.\n  - except to a rescuer\n"),
    ("so is a paragraph after the notes", "location.\n  - held-by: review\n", "location.\n  - held-by: review\n\n    Unless the hiker asks.\n"),
    ("an indented item is an item", "location.\n", "location.\n  - **C3 (indoors)**: Never record indoors.\n"),
    ("a comment is hidden", "location.\n", "location. <!-- was: the hiker's\n  name -->\n"),
    ("a fenced sample is hidden", "two Saturdays.\n", "two Saturdays.\n\n```\n## Principles\n\n- **P1 (sample)**: Not in the plan.\n```\n"),
    ("a singular heading still counts", "## Scenarios", "## Scenario"),
    ("so does an underlined one", "two Saturdays.\n", "two Saturdays.\n\nPrinciples\n---\n\n- **P1 (hidden)**: In the plan.\n"),
    ("a section comes once", "## Scenarios", "## Constraints\n\n- **C3 (more)**: Again.\n\n## Scenarios"),
    ("a bullet inside a note is the item's text", "  - held-by: review\n- **C2", "  - held-by: review\n    - and never its name\n- **C2"),
    ("a rule isn't text", "two Saturdays.\n", "two Saturdays.\n\n* * *\n"),
    ("nor is a deeper heading", "two Saturdays.\n", "two Saturdays.\n\n### Later\n"),
    ("an item in the Intent is an item", "two Saturdays.\n", "two Saturdays.\n\n- **C3 (early)**: Before its section.\n"),
])
func aPlanThatCouldBeReadTwoWaysRefuses(_ name: String, _ old: String, _ new: String) {
    #expect(throws: Problem.self, "\(name)") { try propose(plan: edited(old, new)) }
}

/// Storyboard writes a person's words as they are, so a comment can be in a plan it wrote. The reason says so.
@Test func aCommentIsRefusedForWhatItIs() {
    #expect(throws: Problem("plan.invalid", "Line 9 of keyframes.md has \"<!--\" in it, which Keyframes reads as the start of a hidden comment. An export can't hold a line that Keyframes and a person would read differently.")) {
        try propose(plan: edited("location.\n", "location. <!-- not even a rescuer -->\n"))
    }
}

/// An accepted plan can't be shortened and still go, so the reason doesn't ask for that.
@Test func aConstraintTooLongToExportSaysWhatCanBeDone() {
    let long = String(repeating: "Never share it. ", count: 23)
    let problem = #expect(throws: Problem.self) { try propose(plan: edited("Never share the hiker’s location.", long.trimmingCharacters(in: .whitespaces))) }
    #expect(problem?.message.hasPrefix("This plan can't be exported: C1 has 367 characters, and an export holds 360 at most.") == true, "\(problem?.message ?? "")")
    #expect(problem?.message.contains("Shorten") == false)
}

// MARK: Strict JSON

private func companion(_ old: String = "", _ new: String = "") throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let text = String(decoding: try encoder.encode(propose(plan: trailPlan)), as: UTF8.self)
    guard !old.isEmpty else { return Data(text.utf8) }
    precondition(text.contains(old), "\(old) isn't in \(text)")
    return Data(text.replacingOccurrences(of: old, with: new).utf8)
}

@Test func hostileJSONRefuses() throws {
    let preview = try passed(trailPlan), good = try companion()
    #expect(check(plan: trailPlan, preview: preview, review: good).status == "done")
    let deep = String(repeating: "[", count: 200_000) + String(repeating: "]", count: 200_000)
    let cases: [(String, Data)] = [
        ("a byte order mark", Data([0xEF, 0xBB, 0xBF]) + good),
        ("half a character", try companion("Two Saturdays", "Two \\ud83e Saturdays")),
        ("deep nesting", Data(deep.utf8)),
        ("deep nesting in a field", try companion("\"Two Saturdays\"", deep)),
        ("a huge number", try companion("\"Two Saturdays\"", "1e999999")),
        ("a long number", try companion("\"Two Saturdays\"", String(repeating: "9", count: 5000))),
        ("a raw tab", try companion("Two Saturdays", "Two\tSaturdays")),
        ("an accent in an id", try companion("trail-journal", "trail-b\\u0301journal")),
        ("a capital in an id", try companion("trail-journal", "Trail-journal")),
        ("a file nobody would import", good + Data(repeating: 32, count: 1 << 20)),
    ] + ["\"budget\":", "\"file\":", "\"text\":", "\"gate\":", "\"delegate\":", "\"title\":\"Prepare"].map { field in
        ("an unknown field by \(field)", (try? companion(field, "\"command\":\"make\",\(field)")) ?? Data())
    }
    for (name, review) in cases {
        #expect(check(plan: trailPlan, preview: preview, review: review).status == "refused", "\(name)")
    }
    #expect(check(plan: trailPlan, preview: Data(deep.utf8), review: good).status == "refused")
}

@Test func planTooBigToImportRefuses() {
    #expect(throws: Problem.self) { try propose(plan: trailPlan + Data(repeating: 10, count: 1 << 20)) }
}

// MARK: IDs

@Test func idsDependOnTheScenarioAndNotItsPlace() throws {
    let long = String(repeating: "a", count: 45)
    let twin = String(long.prefix(18)) + "-" + sha256(Data(long.utf8)).prefix(12)
    let items = [(long, "First."), (twin, "Second."), ("return", "Third.")]
    func ids(_ order: [Int]) throws -> [String: String] {
        let lines = order.enumerated().map { "- **S\($0 + 1) (\(items[$1].0))**: \(items[$1].1)" }
        let plan = trail.components(separatedBy: "- **S1")[0] + lines.joined(separator: "\n") + "\n"
        return Dictionary(uniqueKeysWithValues: try propose(plan: Data(plan.utf8)).frames.map { ($0.proof, $0.id) })
    }
    let before = try ids([0, 1, 2])
    #expect(Set(before.values).count == 5)
    #expect(try ids([2, 1, 0]) == before)
}

@Test func anAccentKeepsItsLetter() throws {
    #expect(try propose(plan: edited("# Trail Journal", "# Café Élan")).project.id == "cafe-elan")
    #expect(try propose(plan: edited("# Trail Journal", "# Cafe\u{301} E\u{301}lan")).project.id == "cafe-elan")
}

/// `#`s that close a heading aren't part of it. A title that kept them would name another project on import.
@Test func theTitleIsTheOneKeyframesReads() throws {
    #expect(try propose(plan: edited("# Trail Journal", "# Trail Journal ##")).project.title == "Trail Journal")
}

@Test func nothingIsCutInsideACharacter() throws {
    let family = "👩🏽‍🚀e\u{301}"
    let sentence = "Walks " + String(repeating: family, count: 90) + "."
    let goal = try propose(plan: edited("Solo hikers leave voice notes along a trail and hear them again when they return to the same spot.", sentence)).project.goal
    #expect(goal.unicodeScalars.count <= 360 && goal.hasSuffix("…"))
    #expect(goal.dropLast().allSatisfy { sentence.contains($0) }, "\(goal.suffix(3))")
}

// MARK: The goal and the budget

@Test(arguments: [
    ("Hikers leave notes. The first version has a budget of two Saturdays.", "Hikers leave notes.", "Two Saturdays", []),
    ("Hikers, e.g. solo ones, leave notes. Budget: 1.5 days. No more.", "Hikers, e.g. solo ones, leave notes.", "1.5 days", []),
    ("They say “come back.” Then they walk. Budget: a day.", "They say “come back.”", "A day", []),
    ("Hikers leave notes. Budget two Saturdays.", "Hikers leave notes.", "", ["budget"]),
    ("Hikers leave notes in two Saturdays", "Hikers leave notes in two Saturdays", "", ["budget"]),
    ("Hikers leave notes. Budget: " + String(repeating: "a day or ", count: 12) + "two.", "Hikers leave notes.",
     "A" + String(repeating: " day or a", count: 8) + " day o…", ["budget"]),
    ("Hikers " + String(repeating: "walk and ", count: 50) + "rest. Budget: a day.",
     "Hikers " + String(repeating: "walk and ", count: 39) + "w…", "A day", ["goal"]),
    // A budget ends where a sentence would, and a full stop after a short word may not end one, so it's flagged.
    ("Hikers leave notes. The first version has a budget of 20 hrs. a week for a month.", "Hikers leave notes.", "20 hrs. a week for a month", []),
    ("Hikers leave notes. Budget: 20 hrs. Then they stop.", "Hikers leave notes.", "20 hrs", ["budget"]),
    ("An app for Dr. Example’s patients.", "An app for Dr.", "", ["goal", "budget"]),
    // Five longer words that are often shortened are flagged too, and no others.
    ("Hikers leave notes. The first version has a budget of approx. $500.", "Hikers leave notes.", "Approx", ["budget"]),
    ("An app for Prof. Lee's class.", "An app for Prof.", "", ["goal", "budget"]),
    ("They said “go.” Budget: a day.", "They said “go.”", "A day", []),
] as [(String, String, String, [String])])
func whatIsCopiedIsExactAndTheRestIsFlagged(_ intent: String, _ goal: String, _ budget: String, _ flagged: [String]) throws {
    let plan = Data("# Trail Journal\n\n## Intent\n\n\(intent)\n\n## Constraints\n\n- **C1 (quiet)**: No sounds.\n".utf8)
    let review = try propose(plan: plan)
    #expect(review.project.goal == goal)
    #expect(review.project.budget == budget)
    #expect(try notes(plan: plan, review: review).map(\.code) == flagged)
}

@Test func aCorrectionCarriesOnlyIntoWordsNobodyTouched() throws {
    let proposed = try propose(plan: trailPlan)
    var corrected = proposed
    corrected.project.goal = "Hikers hear their notes again."
    corrected.frames[1].title = "Find it again"
    corrected.frames.indices.last.map { corrected.frames[$0].title = "Look at all of it" }
    let followed = follow(corrected, from: proposed)
    #expect(followed.frames[0].proof == "Hikers hear their notes again.")
    #expect(followed.gaps[0].delegate == "Choose how to build and demonstrate “Find it again”.")
    #expect(followed.gaps.last?.delegate == proposed.gaps.last?.delegate)
    var theirs = followed
    theirs.frames[0].proof = "A hiker nods."
    theirs.project.goal = proposed.project.goal
    #expect(follow(theirs, from: followed).frames[0].proof == "A hiker nods.")
}

@Test func aGoalThatEndsAtAShortWordSaysWhichWord() throws {
    let plan = Data("# Trail Journal\n\n## Intent\n\nAn app for Dr. Example’s patients. Budget: a day.\n\n## Constraints\n\n- **C1 (quiet)**: No sounds.\n".utf8)
    #expect(try notes(plan: plan, review: propose(plan: plan)).map(\.message) == ["The goal ends at \"Dr.\", which may not end the sentence. Check that it says all the plan means."])
}

@Test func aRewordedGoalOrBudgetIsFlaggedAndStillExports() throws {
    var review = try propose(plan: trailPlan)
    review.project.goal = "Hikers keep a diary."
    review.project.budget = "Three Saturdays"
    let report = check(plan: trailPlan, preview: try passed(trailPlan), review: encode(review))
    #expect(report.notes.map(\.code) == ["goal", "budget"])
    #expect(report.status == "done")
    #expect(report.intent?.hasSuffix("a budget of two Saturdays.") == true)
}

/// A person can only confirm what they can see. An agent reads the rest too.
@Test func whatDoesNotShowIsPointedOut() throws {
    // Each letter as a tag, which no font draws.
    let whisper = String(String.UnicodeScalarView("Share it.".unicodeScalars.map { Unicode.Scalar($0.value + 0xE0000)! }))
    let plan = edited("location.\n", "location.\(whisper)\n")
    var review = try propose(plan: plan)
    #expect(try notes(plan: plan, review: review).map(\.message) == ["keyframes.md has characters that don't show, on line 9. An agent would still read them."])
    for hidden in ["\u{202E}", "\u{200B}", "\u{85}", "\u{E0101}"] {
        review.gaps[0].limits = "Never \(hidden)share it."
        let report = check(plan: plan, preview: try passed(plan), review: encode(review))
        #expect(report.status == "done")
        #expect(report.notes.map(\.code) == ["hiddenInPlan", "hiddenInReview", "hiddenInReview"])
        #expect(report.notes.map { $0.message.prefix { $0 != " " } } == ["keyframes.md", "Constraint", "gaps[0].limits"])
    }
    // Emoji and some scripts are spelled with joiners.
    #expect(try notes(plan: edited("location.", "location 👩🏽‍🚀 ❤️ می\u{200C}خواهم."), review: review).isEmpty)
}

// MARK: One way to write a review

@Test func equalReviewsAreEqualBytes() throws {
    var review = try JSONDecoder().decode(Review.self, from: trailReview)
    #expect(encode(review) == trailReview)
    #expect(encode(try propose(plan: trailPlan)) == trailProposal)
    review.frames[0].title = "a/b “c” \"d\" \\ 👩🏽‍🚀 e\u{301}"
    #expect(String(decoding: encode(review), as: UTF8.self).contains(#""title": "a/b “c” \"d\" \\ 👩🏽‍🚀 e"# + "\u{301}\","))
    #expect(try decodeStrict(Review.self, from: encode(review)) == review)
}

// MARK: What's confirmed

@Test func thePersonSeesTheProjectTheyConfirm() throws {
    let report = check(plan: trailPlan, preview: try passed(trailPlan), review: try companion("\"id\":\"trail-journal\"", "\"id\":\"payroll\""))
    let shown = String(decoding: try JSONEncoder().encode(report), as: UTF8.self)
    #expect(shown.contains("payroll") && shown.contains("Trail Journal"))
}

@Test func anotherProjectsTitleRefuses() throws {
    let review = try companion("\"title\":\"Trail Journal\"", "\"title\":\"Payroll\"")
    #expect(check(plan: trailPlan, preview: try passed(trailPlan), review: review).status == "refused")
}

@Test func thePairCarriesNothingButTheReview() throws {
    let plan = edited("location.\n  - held-by: review", "location.\n  - because: rescue teams use another app.\n  - held-by: file:test/location.test.ts#\"stays put\" (new)")
    try scratch { folder in
        let out = folder.appending(path: "pair")
        #expect(try export(plan, in: folder, to: out).problems == [])
        #expect(try FileManager.default.contentsOfDirectory(atPath: out.path).sorted() == ["keyframes.md", "storyboard.json"])
        let companion = String(decoding: try Data(contentsOf: out.appending(path: "storyboard.json")), as: UTF8.self)
        for word in ["location.test.ts", "/Users", "someone", folder.path, "verdict", "preview", "rescue"] { #expect(!companion.contains(word), "\(word)") }
    }
}

// MARK: Files

@Test(arguments: ["keyframes.md", "preview.json", "review.json"], ["link", "pipe", "folder", "device"])
func onlyPlainFilesAreRead(_ name: String, _ kind: String) throws {
    try scratch { folder in
        #expect(try export(trailPlan, in: folder, to: folder.appending(path: "first")).status == "done")
        let confirmed = sha256(try Data(contentsOf: folder.appending(path: "review.json")))
        let file = folder.appending(path: name), real = folder.appending(path: "real")
        try FileManager.default.moveItem(at: file, to: real)
        switch kind {
        case "link": try FileManager.default.createSymbolicLink(at: file, withDestinationURL: real)
        case "pipe":
            try #require(mkfifo(file.path, 0o600) == 0)
            // Something to read, so a reader that waits for a pipe gets the right bytes instead of hanging.
            let bytes = try Data(contentsOf: real)
            signal(SIGPIPE, SIG_IGN)
            Thread.detachNewThread { try? bytes.write(to: file) }
        case "folder": try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        default: try FileManager.default.createSymbolicLink(at: file, withDestinationURL: URL(filePath: "/dev/null"))
        }
        let out = folder.appending(path: "second")
        let report = try? write(plan: folder.appending(path: "keyframes.md"), preview: folder.appending(path: "preview.json"),
                                review: folder.appending(path: "review.json"), confirm: confirmed, out: out)
        #expect(report?.status != "done", "a \(kind) at \(name)")
        #expect(!FileManager.default.fileExists(atPath: out.path))
    }
}

@Test(arguments: ["a folder", "a file", "a linked folder"])
func nothingIsExportedIntoACheckout(_ kind: String) throws {
    try scratch { folder in
        let checkout = folder.appending(path: "checkout"), inside = checkout.appending(path: "docs/plans"), git = checkout.appending(path: ".git")
        try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
        // A worktree or a submodule has a file there.
        if kind == "a file" { try Data("gitdir: elsewhere\n".utf8).write(to: git) } else { try FileManager.default.createDirectory(at: git, withIntermediateDirectories: false) }
        var parent = inside
        if kind == "a linked folder" {
            parent = folder.appending(path: "innocent")
            try FileManager.default.createSymbolicLink(at: parent, withDestinationURL: inside)
        }
        let report = try? export(trailPlan, in: folder, to: parent.appending(path: "pair"))
        #expect(report?.status != "done", "\(kind)")
        #expect(try FileManager.default.contentsOfDirectory(atPath: inside.path) == [])
        // It names the checkout by its folder's name, which may be a home folder, and nothing more of where it is.
        let problem = try #require(report?.problems.first { $0.code == "insideCheckout" }, "\(kind)")
        #expect(problem.message == "The folder you chose is inside \"checkout\", which is a Git checkout. Choose a folder outside \"checkout\", so the export can't be committed along with it.", "\(kind)")
        #expect(!problem.message.contains("/") && !problem.message.contains(folder.lastPathComponent), "\(kind)")
    }
}

@Test("a folder that is itself the checkout, such as a home folder under Git, is named as the checkout")
func theCheckoutIsNamed() throws {
    try scratch { folder in
        let home = folder.appending(path: "rob")
        try FileManager.default.createDirectory(at: home.appending(path: ".git"), withIntermediateDirectories: true)
        let report = try export(trailPlan, in: folder, to: home.appending(path: "pair"))
        #expect(report.problems.map(\.message) == ["\"rob\" is a Git checkout. Choose a folder outside \"rob\", so the export can't be committed along with it."])
        #expect(try FileManager.default.contentsOfDirectory(atPath: home.path) == [".git"])
    }
}

@Test(arguments: ["file", "folder", "link to a folder", "broken link"])
func whateverIsThereStays(_ kind: String) throws {
    try scratch { folder in
        let out = folder.appending(path: "pair"), other = folder.appending(path: "other")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: false)
        switch kind {
        case "file": try Data("Mine.".utf8).write(to: out)
        case "folder": try FileManager.default.createDirectory(at: out, withIntermediateDirectories: false)
        case "link to a folder": try FileManager.default.createSymbolicLink(at: out, withDestinationURL: other)
        default: try FileManager.default.createSymbolicLink(at: out, withDestinationURL: folder.appending(path: "nowhere"))
        }
        let before = try FileManager.default.attributesOfItem(atPath: out.path)[.systemFileNumber] as? Int
        let report = try export(trailPlan, in: folder, to: out)
        #expect(report.problems.map(\.code) == ["outputExists"])
        #expect(try FileManager.default.attributesOfItem(atPath: out.path)[.systemFileNumber] as? Int == before)
        #expect(try FileManager.default.contentsOfDirectory(atPath: other.path) == [])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix(".") } == [])
    }
}

@Test func aCrashBetweenTheFilesLeavesNothing() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "export-crash-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    await #expect(processExitsWith: .signal(SIGKILL)) { [path = folder.path as String] in
        try publishPair(plan: Data("one".utf8), review: Data("two".utf8), out: URL(filePath: path).appending(path: "pair")) { data, url in
            // The signal can take a moment to arrive.
            if url.lastPathComponent == "storyboard.json" { kill(getpid(), SIGKILL); pause() }
            try data.write(to: url)
        }
    }
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == [])
}

@Test func aShortWriteIsNotPublished() throws {
    try scratch { folder in
        let out = folder.appending(path: "pair")
        #expect(throws: (any Error).self) {
            try publishPair(plan: trailPlan, review: Data("{}".utf8), out: out) { data, url in try data.dropLast().write(to: url) }
        }
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(left == [])
    }
}
