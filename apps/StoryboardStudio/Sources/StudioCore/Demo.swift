import Foundation

/// The Trail Journal: a scripted interview that needs no microphone, model or project.
///
/// Its words, headings and plan were written for it. Everything else, the pins, the map, the
/// scenes, corrections and undo, is the same code a person's own idea goes through.
public enum Demo {
    public static let name = "Trail journal"
    public static let folder = "trail-journal"

    public static let answers = [
        "I’m imagining a trail journal for solo hikers. You leave voice notes along the way, then hear them again when you return to the same spot.",
        "It works if I can find my way back to a note with my phone in my pocket. I’d give it two weekends.",
        "It must never share my location or interrupt a hike with a notification.",
    ]
    public static let headings = ["A journal you can walk through.", "Find the way back.", "Let the trail stay quiet."]

    /// What the scripted voice says when the demo corrects the time.
    public static let time = "two weekends"
    public static let spokenCorrection = "two Saturdays"

    static func isUnchanged(_ text: String, _ role: Role) -> Bool {
        let original = answers[role.rawValue]
        return text.isEmpty || original.hasPrefix(text) || (role == .success && text == original.replacingOccurrences(of: time, with: spokenCorrection))
    }

    private static let authored: [[(words: String, kind: Phrase.Kind, symbol: String)]] = [
        [("trail journal", .subject, "book.closed.fill"), ("solo hikers", .person, "figure.hiking"), ("voice notes", .detail, "waveform")],
        [("find my way back", .outcome, "flag.fill"), (time, .time, "calendar"), ("phone in my pocket", .detail, "iphone")],
    ]

    /// The authored pins that are in the words so far, keeping any that a correction renamed.
    public static func phrases(in text: String, role: Role, keeping: [Phrase]) -> [Phrase] {
        guard role != .boundaries else { return PhraseFinder.find(in: text, role: role, keeping: keeping) }
        let found = authored[role.rawValue].enumerated().compactMap { slot, entry -> Phrase? in
            if let range = text.range(of: entry.words) {
                return Phrase(slot: slot, span: text.span(range), label: entry.words, kind: entry.kind, symbol: entry.symbol)
            }
            return keeping.first { $0.slot == slot && text.text(at: $0.span) == $0.label }
        }
        return found.isEmpty && !isUnchanged(text, role) ? PhraseFinder.find(in: text, role: role, keeping: keeping) : found
    }

    /// The scripted plan, with whatever was changed in the demo carried into it word for word.
    public static func plan(from said: [Role: String]) -> String {
        let idea = said[.idea] ?? "", success = said[.success] ?? "", limits = said[.boundaries] ?? ""
        let time = success.replacingOccurrences(of: Demo.answers[1].replacingOccurrences(of: Demo.time + ".", with: ""), with: "")
        let isKnownSuccess = success.hasPrefix(Demo.answers[1].replacingOccurrences(of: Demo.time + ".", with: ""))
        var lines = ["# Trail journal", "", "## Intent", ""]
        if isUnchanged(idea, .idea), !idea.isEmpty {
            lines += ["Solo hikers leave voice notes along a trail and hear them again", "when they return to the same spot.\(isKnownSuccess ? " Budget: \(time)" : "")"]
        } else {
            lines += [idea.isEmpty ? "What it is, and who it’s for, is still open." : idea] + (isKnownSuccess ? ["Budget: \(time)"] : [])
        }
        if !limits.isEmpty {
            lines += ["", "## Constraints", ""]
            lines += limits == Demo.answers[2]
                ? ["- **C1 (location)**: Never share the hiker’s location.", "- **C2 (quiet)**: Never interrupt a hike with a notification."]
                : ["- **C1 (limits)**: \(limits)"]
        }
        if !success.isEmpty {
            lines += ["", "## Scenarios", ""]
            lines += isKnownSuccess
                ? ["- **S1 (return)**: A hiker finds a note again with their phone", "  in their pocket."]
                : ["- **S1 (success)**: \(success)"]
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
