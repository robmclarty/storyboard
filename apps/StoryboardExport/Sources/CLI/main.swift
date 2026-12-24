import Foundation
import StoryboardExport

struct Proposal: Encodable {
    let status = "unconfirmed"
    let message = "A person has not confirmed this review."
    let notes: [Problem]
    let review: Review
}

struct Failure: Encodable {
    let status: String
    let problems: [Problem]
}

func printJSON(_ value: some Encodable) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    guard let data = try? encoder.encode(value) else {
        print(#"{"status":"error","problems":[{"code":"encoding","message":"Cannot encode output."}]}"#)
        exit(2)
    }
    print(String(decoding: data, as: UTF8.self))
}

func run(_ arguments: ArraySlice<String>) throws -> Int32 {
    var args = arguments
    let usage = Problem("usage", "Use propose --plan FILE, check with --plan, --preview and --review files, or write with those files plus --confirm HASH and --out NEW_FOLDER.")
    guard let command = args.popFirst(), ["propose", "check", "write"].contains(command) else { throw usage }
    var flags = [String: String]()
    while let flag = args.popFirst() {
        guard let value = args.popFirst(), !value.isEmpty, !value.hasPrefix("--"), flags[flag] == nil else { throw usage }
        flags[flag] = value
    }
    guard let path = flags["--plan"] else { throw usage }
    let plan = URL(fileURLWithPath: path)
    if command == "propose" {
        guard flags.count == 1 else { throw usage }
        let source = try readFile(plan), review = try propose(plan: source)
        printJSON(Proposal(notes: try notes(plan: source, review: review), review: review))
        return 0
    }
    guard let staged = flags["--preview"], let edited = flags["--review"] else { throw usage }
    let preview = URL(fileURLWithPath: staged)
    let review = URL(fileURLWithPath: edited)
    let report: Report
    if command == "check" {
        guard flags.count == 3 else { throw usage }
        report = try check(plan: readFile(plan), preview: readFile(preview, upTo: 8 * largestFile), review: readFile(review))
    } else {
        guard flags.count == 5, let hash = flags["--confirm"], let out = flags["--out"] else { throw usage }
        report = try StoryboardExport.write(plan: plan, preview: preview, review: review, confirm: hash,
                                            out: URL(fileURLWithPath: out))
    }
    printJSON(report)
    return report.status == "done" ? 0 : 1
}

do {
    exit(try run(CommandLine.arguments.dropFirst()))
} catch let problem as Problem {
    let refused = problem.code != "usage"
    printJSON(Failure(status: refused ? "refused" : "error", problems: [problem]))
    exit(refused ? 1 : 2)
} catch {
    printJSON(Failure(status: "error", problems: [Problem("fileIO", error.localizedDescription)]))
    exit(2)
}
