import Foundation

private func excerpt(_ text: String, limit: Int = 360) -> String {
    guard text.unicodeScalars.count > limit else { return text }
    // Whole characters, so no emoji or accent is cut in half.
    var room = limit - 1
    return text.prefix { room -= $0.unicodeScalars.count; return room >= 0 } + "…"
}

// Reserve space for each kind of node. A long slug keeps a digest, and so does one that looks
// shortened, so an ID depends on its own scenario and never on another or on their order.
private func key(_ slug: String) -> String {
    guard slug.count > 31 || slug.wholeMatch(of: /.{1,18}-[0-9a-f]{12}/) != nil else { return slug }
    return String(slug.prefix(18)).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        + "-" + sha256(Data(slug.utf8)).prefix(12)
}

// The planner's own slug: accents are dropped and their letters stay.
private func projectID(_ title: String) -> String {
    let marks: [Unicode.GeneralCategory] = [.nonspacingMark, .spacingMark, .enclosingMark]
    let letters = title.decomposedStringWithCompatibilityMapping.unicodeScalars.filter { !marks.contains($0.properties.generalCategory) }
    let slug = String(String.UnicodeScalarView(letters)).lowercased().unicodeScalars
        .split { !("a"..."z").contains($0) && !("0"..."9").contains($0) }.map { String($0) }.joined(separator: "-")
    if slug.isEmpty { return "project-" + sha256(Data(title.utf8)).prefix(12) }
    return key(slug.first?.isNumber == true ? "project-" + slug : slug)
}

private func project(from plan: Plan) throws -> Project {
    guard plan.title.unicodeScalars.count <= 80 else {
        throw Problem("plan.invalid", "Shorten the plan title to 80 characters.")
    }
    // The first sentence. "e.g. a note" doesn't end one.
    let end = plan.intent.firstMatch(of: /[.!?]["”’)]*(?= \P{Ll}|$)/)?.range.upperBound ?? plan.intent.endIndex
    // Only a budget stated in so many words. Any other is left for a person, with a note. It ends where the goal's
    // sentence would, so "20 hrs. a week" stays whole. The case of the words before it doesn't change where it ends.
    let budget = plan.intent.firstMatch(of: /(?:^|[.!?]["”’)]* )(?i:the first version has a budget of |budget: )(.+?)(?:[.!?]["”’)]*(?= \P{Ll}|$)|$)/)?.1 ?? ""
    return Project(id: projectID(plan.title), title: plan.title, goal: excerpt(String(plan.intent[..<end])),
                   budget: excerpt(budget.prefix(1).uppercased() + budget.dropFirst(), limit: 80))
}

/// The short word and full stop that `said` ends at in the Intent, such as "Dr." or "hrs.", when the Intent goes on
/// after it. That may be an abbreviation and not the end of a sentence. Guessing which would take a list of them, so
/// the only longer words are five that are often shortened: approx, prof, dept, incl and assoc.
private func shortStop(_ said: String, in intent: String) -> String? {
    guard let found = intent.range(of: said, options: .caseInsensitive) else { return nil }
    var rest = intent[found.upperBound...], text = said
    // A budget leaves its full stop in the Intent.
    if !text.hasSuffix(".") {
        guard rest.first == "." else { return nil }
        rest = rest.dropFirst()
        text += "."
        // A quote that closes after the full stop shows the sentence ended there.
        if let close = rest.first, "\"”’)".contains(close) { return nil }
    }
    guard !rest.allSatisfy(\.isWhitespace), let stop = text.firstMatch(of: /(?:^|\P{L})(\p{L}{1,3}\.|(?i:approx|prof|dept|incl|assoc)\.)$/) else { return nil }
    return String(stop.1)
}

/// Flags a goal or a budget that isn't in the plan's Intent word for word, and anything in the plan
/// that doesn't show. A person decides whether it's right, so a note never stops an export.
func notes(on project: Project, plan: Plan) -> [Problem] {
    let hidden = plan.hidden.prefix(5).map(String.init).joined(separator: ", ") + (plan.hidden.count > 5 ? "…" : "")
    return [("goal", project.goal), ("budget", project.budget)].compactMap { name, words in
        let said = words.hasSuffix("…") ? String(words.dropLast()) : words
        if said.allSatisfy(\.isWhitespace) {
            let open = name == "budget" ? ", or “To decide”" : ""
            return Problem(name, "The \(name) can't be read from the plan's Intent for certain. Write the one it means\(open).")
        }
        if !plan.intent.lowercased().contains(said.lowercased()) {
            return Problem(name, "The plan's Intent doesn't word the \(name) this way.")
        }
        if said != words { return Problem(name, "The \(name) is cut to fit. Check that it still says what the plan means.") }
        return shortStop(said, in: plan.intent).map { Problem(name, "The \(name) ends at \"\($0)\", which may not end the sentence. Check that it says all the plan means.") }
    } + (hidden.isEmpty ? [] : [Problem("hiddenInPlan", "keyframes.md has characters that don't show, on line \(hidden). An agent would still read them.")])
}

public func notes(plan: Data, review: Review) throws -> [Problem] {
    notes(on: review.project, plan: try parsePlan(plan))
}

private func scenarioFrame(_ scenario: Scenario) -> Frame {
    let name = scenario.slug.replacingOccurrences(of: "-", with: " ")
    return Frame(
        id: "scenario-" + key(scenario.slug),
        title: excerpt(name.prefix(1).uppercased() + name.dropFirst(), limit: 80),
        decision: "Does the demonstration match \(scenario.id) under the agreed constraints?",
        proof: excerpt(scenario.text),
        gate: "human", fixed: true, refs: [scenario.id]
    )
}

private func delegate(to title: String) -> String { "Choose how to build and demonstrate “\(title)”." }

/// Carries a person's correction into the words that were proposed from it and that nobody has touched since: the
/// first milestone's proof, which is the goal, and what the agent decides before a milestone, which names its title.
public func follow(_ corrected: Review, from before: Review) -> Review {
    var after = corrected
    if after.project.goal != before.project.goal, after.frames.first?.id == "brief", after.frames[0].proof == before.project.goal {
        after.frames[0].proof = after.project.goal
    }
    for index in after.frames.indices.dropFirst() where before.frames.indices.contains(index) && after.gaps.indices.contains(index - 1) {
        let (old, new) = (before.frames[index].title, after.frames[index].title)
        if old != new, after.gaps[index - 1].delegate == delegate(to: old) { after.gaps[index - 1].delegate = delegate(to: new) }
    }
    return after
}

private func gap(from: Frame, to: Frame) -> Gap {
    let final = to.id == "review"
    let suffix = to.id
    return Gap(
        id: "gap-" + suffix, from: from.id, to: to.id,
        delegate: final ? "Choose how to demonstrate the complete result." : delegate(to: to.title),
        limits: "Keep every constraint in the plan. Stop at the next milestone for a person’s review.",
        steps: [
            Step(id: "prepare-" + suffix, title: final ? "Gather evidence for each constraint" : "Prepare the scenario"),
            Step(id: "show-" + suffix, title: final ? "Demonstrate the complete result" : "Demonstrate the expected outcome"),
        ]
    )
}

public func propose(plan data: Data) throws -> Review {
    let plan = try parsePlan(data)
    if let long = plan.constraints.first(where: { $0.text.unicodeScalars.count > 360 }) {
        // A plan is exported exactly as it was checked, so editing keyframes.md can't make it fit.
        throw Problem("plan.invalid", "This plan can't be exported: \(long.id) has \(long.text.unicodeScalars.count) characters, and an export holds 360 at most. An edited keyframes.md isn't the plan that was checked, so it can't go either. Say \(long.id) in fewer words while a plan is still under review, or plan it again.")
    }
    guard (1...16).contains(plan.constraints.count), plan.scenarios.count <= 14 else {
        throw Problem("plan.invalid", "An export holds 1 to 16 constraints and up to 14 scenarios. The plan has \(plan.constraints.count) and \(plan.scenarios.count).")
    }
    let project = try project(from: plan)
    let refs = plan.constraints.map(\.id)
    let brief = Frame(
        id: "brief", title: "Agree on the brief",
        decision: "Do we agree on the goal and constraints?",
        proof: project.goal, gate: "human", fixed: true, refs: refs
    )
    let review = Frame(
        id: "review", title: "Review the result",
        decision: "Does the result meet the goal within all constraints?",
        proof: "Demonstrate the result and check each constraint against the evidence.",
        gate: "human", fixed: true, refs: refs
    )
    let frames = [brief] + plan.scenarios.map(scenarioFrame) + [review]
    return Review(
        format: "storyboard.review/1", project: project,
        source: Source(file: "keyframes.md", sha256: sha256(data)),
        constraints: plan.constraints, frames: frames,
        gaps: zip(frames, frames.dropFirst()).map { gap(from: $0, to: $1) }
    )
}
