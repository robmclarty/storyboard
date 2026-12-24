import Foundation

private func validKey(_ value: String) -> Bool {
    value.utf8.count <= 48 && value.wholeMatch(of: /[a-z][a-z0-9]*(?:-[a-z0-9]+)*/) != nil
}

private func validText(_ value: String, _ limit: Int) -> Bool {
    let points = value.unicodeScalars
    return points.count <= limit && points.contains { !$0.properties.isWhitespace }
        && !points.contains { $0.value < 32 || [127, 0x2028, 0x2029].contains($0.value) }
}

/// Whether `text` has characters nobody sees and an agent still reads, such as a tag, a zero-width
/// space or a mark that turns the text around it. Joiners and emoji styles don't count, since
/// ordinary words need them.
public func hasHiddenText(_ text: some StringProtocol) -> Bool {
    text.unicodeScalars.contains {
        ($0.properties.isDefaultIgnorableCodePoint || $0.properties.generalCategory == .control)
            && ![0x200C, 0x200D, 0xFE0E, 0xFE0F].contains($0.value)
    }
}

func validate(_ review: Review, plan: Plan, revision: String) -> (problems: [Problem], notes: [Problem]) {
    var problems: [Problem] = [], notes: [Problem] = []
    var ids = Set<String>()
    func require(_ condition: Bool, _ code: String, _ message: String) {
        if !condition { problems.append(Problem(code, message)) }
    }
    func text(_ value: String, _ field: String, _ limit: Int = 360) {
        require(validText(value, limit), "invalidText",
                "\(field) must contain visible text within \(limit) code points and no forbidden characters.")
        if hasHiddenText(value) {
            notes.append(Problem("hiddenInReview", "\(field) has characters that don't show. An agent would still read them."))
        }
    }
    func unique(_ id: String, _ path: String) {
        require(validKey(id), "invalidKey", "\(path).id must be a lowercase key of up to 48 characters.")
        require(ids.insert(id).inserted, "duplicateID", "\(path).id repeats \(id).")
    }

    require(review.format == "storyboard.review/1", "format", "Set format to storyboard.review/1.")
    require(review.source.file == "keyframes.md", "sourceFile", "Set source.file to keyframes.md.")
    require(review.source.sha256 == revision, "sourceRevision", "The source.sha256 must match the plan bytes.")
    require(validKey(review.project.id), "invalidKey", "Use a lowercase key for project.id.")
    text(review.project.title, "project.title", 80)
    require(review.project.title.utf8.elementsEqual(plan.title.utf8), "changedTitle", "The project.title must be the plan's own title.")
    text(review.project.goal, "project.goal")
    text(review.project.budget, "project.budget", 80)

    var remaining = Dictionary(uniqueKeysWithValues: plan.constraints.map { ($0.id, $0.text) })
    require((1...16).contains(review.constraints.count), "constraintCount", "Include 1 to 16 constraints.")
    for item in review.constraints {
        require(item.id.wholeMatch(of: /C[1-9][0-9]{0,5}/) != nil, "constraintID", "Invalid constraint ID \(item.id).")
        text(item.text, "Constraint \(item.id).text")
        guard let expected = remaining.removeValue(forKey: item.id) else {
            problems.append(Problem("extraConstraint", "Constraint \(item.id) is extra or repeated."))
            continue
        }
        require(expected.utf8.elementsEqual(item.text.utf8), "changedConstraint", "Constraint \(item.id) differs from the plan.")
    }
    for id in remaining.keys.sorted() {
        problems.append(Problem("missingConstraint", "Constraint \(id) is missing."))
    }

    require((2...16).contains(review.frames.count), "frameCount", "Include 2 to 16 frames.")
    for (i, frame) in review.frames.enumerated() {
        let path = "frames[\(i)]"
        unique(frame.id, path)
        text(frame.title, "\(path).title", 80)
        text(frame.decision, "\(path).decision")
        text(frame.proof, "\(path).proof")
        require(frame.gate == "human", "gate", "Set \(path).gate to human.")
        require(frame.fixed, "fixed", "Set \(path).fixed to true.")
        require((1...16).contains(frame.refs.count) && Set(frame.refs).count == frame.refs.count,
                "refs", "Include 1 to 16 unique items in \(path).refs.")
        for ref in frame.refs {
            require(ref.wholeMatch(of: /[PCSDT][1-9][0-9]{0,5}/) != nil && plan.refs.contains(ref),
                    "invalidRef", "The reference \(ref) in \(path).refs must name a plan item.")
        }
    }

    require((1...15).contains(review.gaps.count) && review.gaps.count == review.frames.count - 1,
            "gapCount", "Include one gap between each pair of successive frames.")
    for (i, gap) in review.gaps.enumerated() {
        let path = "gaps[\(i)]"
        unique(gap.id, path)
        require(i + 1 < review.frames.count && gap.from == review.frames[i].id && gap.to == review.frames[i + 1].id,
                "gapOrder", "\(path).from and .to must connect successive frames in order.")
        text(gap.delegate, "\(path).delegate")
        text(gap.limits, "\(path).limits")
        require((1...12).contains(gap.steps.count), "stepCount", "Include 1 to 12 steps in \(path).steps.")
        for (j, step) in gap.steps.enumerated() {
            unique(step.id, "\(path).steps[\(j)]")
            text(step.title, "\(path).steps[\(j)].title", 80)
        }
    }
    return (problems, notes)
}
