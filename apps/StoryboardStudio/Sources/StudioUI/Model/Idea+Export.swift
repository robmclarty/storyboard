import Foundation
import StoryboardExport
import StudioCore
import StudioEngine

/// Taking a written plan to Runciter, as two files in a new folder the person chooses.
///
/// Besides the plan it's the only thing the app writes, and it keeps the same rules: only what was
/// on screen is written, nothing is written over, and leaving changes nothing. It sends nothing anywhere.
extension Idea {
    /// Both files as they'd be written, while the person looks them over.
    public struct Exporting: Equatable, Sendable {
        /// The plan on disk, and what it held when this opened.
        let file: URL
        public let plan: Data
        let reviewed: StudioCore.Preview
        /// What the exporter proposed, before anyone corrected it.
        let proposed: Review
        /// The milestones and what's between them, with the person's corrections.
        public internal(set) var review: Review
        /// Why nothing was written, the last time they tried.
        public internal(set) var problem: String?

        init(file: URL, plan: Data, reviewed: StudioCore.Preview, review: Review) {
            (self.file, self.plan, self.reviewed, proposed, self.review) = (file, plan, reviewed, review, review)
        }

        /// Whether leaving would lose words the person changed.
        public var isCorrected: Bool { review != proposed }

        /// Why these files can't be exported as they are, or nil when they can. A field above that's empty or too long
        /// says so under itself. Any other reason is the report's own, and the planner's for a check that doesn't pass now.
        public var refusal: String? {
            let problems = report.problems
            guard !problems.isEmpty else { return nil }
            guard let other = problems.first(where: { !Self.fieldCodes.contains($0.code) }) else { return "Something above is empty or too long." }
            if other.code == "previewFailed", let why = reviewed.check.problem { return "It can’t be exported: \(why)." }
            return other.message.typeset
        }

        /// What the exporter says about a field that's empty or too long, which the sheet shows under that field.
        private static let fieldCodes: Set = ["invalidText"]

        /// The second file, exactly.
        public var companion: Data { encode(review) }
        /// What the exporter makes of both. Its `reviewSHA256` names exactly these bytes, and they name the plan's.
        public var report: StoryboardExport.Report { check(plan: plan, preview: preview, review: companion) }
        var preview: StoryboardExport.Preview { .init(text: reviewed.text, revision: reviewed.revision, passed: reviewed.check.verdict == .passed) }
    }

    /// What a person reads when the plan on disk isn't the one that was accepted. `storyboard preview` says the same
    /// words (`src/review.ts`), so the reason is the same wherever they ask. The exporter can't know about acceptance and
    /// says only that keyframes.md isn't the plan in the preview, which Studio puts in these words.
    static let changedSinceAccepted = "keyframes.md has changed since it was accepted."
    static let goneSinceAccepted = "keyframes.md is no longer in the project."

    /// Whether starting an export has to ask the planner first: the plan is written, and this has no record of it
    /// passing its check, because it was written before this opened, or the planner refused it, or its check failed or
    /// gave no verdict last time. Asking again each time means neither outlives its reason, such as a keyframes.md that
    /// was edited and then put back, or a check that ran out of time once.
    var needsRecall: Bool {
        guard case .written = standing, reviewed?.check.verdict != .passed, work == nil, planner != nil else { return false }
        return true
    }

    /// Takes in a plan that was written before this opened, as the planner shows it with its checks. It shows it only
    /// while keyframes.md is still exactly what was accepted. Otherwise what was kept goes, and the reason is kept instead.
    func recallAccepted(from planner: any Planner) async {
        do {
            reviewed = try await planner.preview()
            unrecalled = nil
        } catch {
            reviewed = nil
            unrecalled = (error as? PlannerRefusal)?.problem ?? (error as? PlannerProblem)?.message ?? error.localizedDescription
        }
    }

    /// Asks the planner about the written plan again when `needsRecall`. Studio does this each time an export starts.
    func recallIfNeeded() async {
        if needsRecall, let planner { await recallAccepted(from: planner) }
    }

    /// Opens the written plan for export, as long as it's still the one that was accepted: the one written here, or one
    /// written before this opened that the planner showed again. The sheet shows the plan itself and its fingerprint.
    public func startExport() {
        guard case .written(let path, _) = standing, work == nil, exporting == nil else { return }
        clearProblem()
        do {
            guard let reviewed else { throw PlannerRefusal(problem: unrecalled ?? "There’s no record of this plan’s checks.") }
            let file = URL(filePath: path)
            let plan: Data
            do { plan = try readFile(file) } catch let missing as CocoaError where missing.code == .fileReadNoSuchFile { throw PlannerRefusal(problem: Self.goneSinceAccepted) }
            guard plan == Data(reviewed.text.utf8) else { throw PlannerRefusal(problem: Self.changedSinceAccepted) }
            exporting = Exporting(file: file, plan: plan, reviewed: reviewed, review: try propose(plan: plan))
        } catch {
            let text = "Nothing was exported. \(Self.words(error))"
            // Words of theirs that were never sent stay there to copy.
            problem = Problem(text: text, remedy: displaced?.isCopied == false ? .copyUnsent : .none)
            announce(text)
        }
    }

    /// Changes one line of what would be exported. A line holds no breaks, so one that's pasted in becomes a space. Words
    /// that were proposed from it and that nobody has touched, such as the first milestone's proof, follow it.
    func correctExport(_ line: WritableKeyPath<Review, String> & Sendable, to text: String) {
        guard var corrected = exporting?.review else { return }
        let before = corrected
        corrected[keyPath: line] = String(text.map { $0.isNewline || $0.unicodeScalars.contains { $0.properties.generalCategory == .control } ? " " : $0 })
        exporting?.review = StoryboardExport.follow(corrected, from: before)
        exporting?.problem = nil
    }

    public func cancelExport() { exporting = nil }

    /// Writes both files to a new folder inside `folder`. `confirmed` is the fingerprint that was on screen when the person said so.
    public func export(_ confirmed: String, into folder: URL) {
        guard let export = exporting else { return }
        let new = folder.appending(path: export.review.project.id)
        do {
            guard !folder.isInside(export.file.deletingLastPathComponent()) else { throw PlannerRefusal(problem: "That’s inside the project. Choose a folder outside it, so nobody takes the copy for the plan.") }
            let report = try StoryboardExport.write(plan: export.file, preview: export.preview, review: export.companion, confirm: confirmed, out: new)
            // Studio exports only a plan that was accepted, so it can say more than the exporter knows.
            if let problem = report.problems.first {
                if problem.code == "staleRevision" { throw PlannerRefusal(problem: Self.changedSinceAccepted) }
                throw problem
            }
            exporting = nil
            say("Exported to \(folder.lastPathComponent) / \(new.lastPathComponent). Nothing was sent to Runciter.", canUndo: false)
        } catch {
            let text = "Nothing was exported. \(Self.words(error))"
            exporting?.problem = text
            announce(text)
        }
    }

    private static func words(_ error: any Error) -> String {
        switch error {
        case let refused as StoryboardExport.Problem: refused.message.typeset
        case let refused as PlannerRefusal: refused.problem
        default: error.localizedDescription
        }
    }
}

private extension URL {
    func isInside(_ folder: URL) -> Bool { resolvingSymlinksInPath().pathComponents.starts(with: folder.resolvingSymlinksInPath().pathComponents) }
}
