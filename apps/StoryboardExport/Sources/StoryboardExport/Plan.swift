import Foundation

struct Scenario {
    let id: String
    let slug: String
    let text: String
}

struct Plan {
    var title = ""
    var intent = ""
    var refs: Set<String> = []
    var constraints: [Constraint] = []
    var scenarios: [Scenario] = []
    /// The lines with characters that don't show.
    var hidden: [Int] = []
}

private let headings: [Substring: Character] = [
    "## Principles": "P", "## Map": "M", "## Constraints": "C", "## Scenarios": "S",
    "## Decisions": "D", "## Taste": "T", "## Questions": "Q", "## Ideas": "I",
]

/// JavaScript's trim, which Keyframes uses. Foundation's also takes a zero-width space.
private func trimmed(_ text: Substring) -> String {
    let blank = { (point: Unicode.Scalar) in point.properties.isWhitespace || point == "\u{FEFF}" }
    let points = text.unicodeScalars.drop(while: blank)
    return points.lastIndex { !blank($0) }.map { String(points[...$0]) } ?? ""
}

/// A title without any hashes that close it, which aren't part of a heading.
private func title(from line: Substring) -> String {
    let words = trimmed(line.dropFirst(2))
    guard let end = words.lastIndex(where: { $0 != "#" }), words[end] == " " else { return words }
    return trimmed(words[..<end])
}

/// Keyframes hides comments and fenced code, ends an item at a rule, and splits lines only at LF
/// or CRLF. The planner writes none of these, and no control character.
private func isPlain(_ line: Substring) -> Bool {
    let start = line.drop { $0 == " " }
    return !line.unicodeScalars.contains { $0.value < 32 || [0x7F, 0x85, 0x2028, 0x2029].contains($0.value) }
        && !line.contains("<!--") && !start.hasPrefix("```") && !start.hasPrefix("~~~")
        && (start.isEmpty || !start.allSatisfy { " =-*_".contains($0) })
}

/// Reads the lines src/emit/keyframes.ts writes and refuses any other, by its number. Keyframes
/// reads more than that, so a guess here could export a promise the plan doesn't make.
func parsePlan(_ data: Data) throws -> Plan {
    guard data.count <= largestFile, let text = String(validating: data, as: UTF8.self) else {
        throw Problem("plan.invalid", "Expected UTF-8 of at most 1 MB in keyframes.md.")
    }
    enum Place { case start, title, intent, section, text, notes }
    var plan = Plan(), place = Place.start, letter: Character = " ", used = Set<String>()
    var items: [(id: String, slug: String, text: String)] = []
    // Keyframes reads past one byte order mark.
    let lines = (text.first == "\u{FEFF}" ? text.dropFirst() : text[...])
        .split(omittingEmptySubsequences: false) { $0 == "\n" || $0 == "\r\n" }
    for (index, line) in lines.enumerated() {
        let refusal = Problem("plan.invalid", "Line \(index + 1) of keyframes.md isn't in the form Storyboard writes, so it could be read two ways.")
        // Storyboard writes a person's words as they are, so this one can be its own.
        if line.contains("<!--") {
            throw Problem("plan.invalid", "Line \(index + 1) of keyframes.md has \"<!--\" in it, which Keyframes reads as the start of a hidden comment. An export can't hold a line that Keyframes and a person would read differently.")
        }
        guard isPlain(line) else { throw refusal }
        if hasHiddenText(line) { plan.hidden.append(index + 1) }
        let words = trimmed(line)
        if words.isEmpty {
            // Keyframes gives an item any indented text after a blank line, even below its notes.
            if place == .text || place == .notes { place = .section }
        } else if place == .start {
            plan.title = title(from: line)
            guard line.hasPrefix("# "), !plan.title.isEmpty else { throw refusal }
            place = .title
        } else if place == .title {
            guard line == "## Intent" else { throw refusal }
            place = .intent
        } else if let next = headings[line] {
            guard used.insert(String(line)).inserted else { throw refusal }
            (letter, place) = (next, .section)
        } else if place == .intent {
            // Keyframes reads an item wherever a line opens with a bold ID.
            guard !line.hasPrefix("#"),
                  line.prefixMatch(of: /\ *(?:(?:[-*+]|[0-9]{1,9}[.)]) +)?(?:\*\*|__)[A-Za-z][0-9]/) == nil else { throw refusal }
            plan.intent += (plan.intent.isEmpty ? "" : " ") + words
        } else if let item = line.wholeMatch(of: /- \*\*([A-Z][1-9][0-9]{0,5}) \(([a-z0-9]+(?:-[a-z0-9]+)*)\)\*\*: (.+)/) {
            let (id, slug, text) = (String(item.1), String(item.2), trimmed(item.3))
            guard id.first == letter, used.insert(id).inserted, used.insert(slug).inserted, !text.isEmpty else { throw refusal }
            items.append((id, slug, text))
            place = .text
        } else if place == .text || place == .notes, line.wholeMatch(of: /\  - (?:because|held-by|paths): .+/) != nil {
            place = .notes
        } else {
            // Any other nested bullet is the item's text to Keyframes, so it can't be dropped as a note.
            guard line.wholeMatch(of: /\ *(?:[-*+]|[0-9]{1,9}[.)])(?: .*)?/) == nil else { throw refusal }
            switch place {
            case .text where line.hasPrefix("  "): items[items.count - 1].text += " " + words
            case .notes where line.hasPrefix("    "): break
            default: throw refusal
            }
        }
    }
    guard !plan.intent.isEmpty else {
        throw Problem("plan.invalid", "Start keyframes.md with a title followed by ## Intent.")
    }
    for (id, slug, text) in items where "PCSDT".contains(id.prefix(1)) {
        plan.refs.insert(id)
        if id.hasPrefix("C") { plan.constraints.append(Constraint(id: id, text: text)) }
        if id.hasPrefix("S") { plan.scenarios.append(Scenario(id: id, slug: slug, text: text)) }
    }
    return plan
}
