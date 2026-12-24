import StudioArt
import StudioCore
import SwiftUI

/// The planner's side of the review: each part it plays back, then the exact file it would write.
struct PlanScreen: View {
    let studio: Studio
    /// Where the sheet is in the window, whenever that changes.
    let onSheet: (CGRect) -> Void
    @Environment(\.layout) private var layout
    private var idea: Idea { studio.idea }

    var body: some View {
        switch idea.standing {
        case .reviewing(let chunk):
            sheet(text: chunk.text, note: "Say what’s wrong or missing, or pass it. Nothing is written yet.") {
                label("Draft plan", "doc.text", trailing: "Not written yet", "pencil.line", .lilac)
            } buttons: {
                back
                Act("Correct", icon: "mic.fill") { reply() }
                Act("Looks right", icon: "checkmark", isMain: true) { idea.passChunk() }
            }
        case .research(let message):
            sheet(text: message, note: "A search uses your frontier model and takes a few minutes.") {
                label("What it would look into", "globe")
            } buttons: {
                Act("Correct", icon: "mic.fill") { reply() }
                Act("Skip the search", icon: "forward.fill") { idea.skipResearch() }
                Act("Search the web", icon: "magnifyingglass", isMain: true) { idea.searchWeb() }
            }
        case .proofing(let preview): proof(preview)
        case .tooSmall(let message):
            sheet(text: message, isPlain: true, note: "Nothing was written. Your answers are kept in the project’s session.") {
                label("What the planner said", "text.bubble")
            } buttons: {
                back
                Act("Copy my answers", icon: "doc.on.doc", isMain: true) { studio.copyAnswers() }
            }
        case .interrupted:
            let missing = idea.missingSettings()
            sheet(
                text: "The planner has your answers and hasn’t finished with them. Going on picks up from the last thing it finished, and asks your models again."
                    + (missing.isEmpty ? "" : "\n\nStill needed: \(missing.formatted(.list(type: .and)))."),
                isPlain: true, note: "Nothing you said has been lost."
            ) {
                label("Where it is", "pause.circle")
            } buttons: {
                back
                if !missing.isEmpty { Act("Model settings", icon: "slider.horizontal.3") { studio.openSettings() } }
                Act("Go on", icon: "arrow.right", isMain: true) { idea.continueWork() }.disabled(!missing.isEmpty)
            }
        case .asking, .written: EmptyView()
        }
    }

    private var back: some View { Act("Back to scenes", icon: "arrow.left") { idea.previous() } }

    /// Opens the composer listening. The demo has something to say there, and a person has the microphone.
    private func reply() {
        idea.startRemark()
        idea.toggleRemarkDictation()
    }

    private func label(_ title: String, _ icon: String, trailing: String? = nil, _ trailingIcon: String = "", _ color: Color = .aqua) -> some View {
        CardHeader(title: title, icon: icon) {
            if let trailing { Label(trailing, systemImage: trailingIcon).foregroundStyle(color) }
        }
    }

    // MARK: The final file

    private func proof(_ preview: StudioCore.Preview) -> some View {
        let file = URL(filePath: preview.path), folder = file.deletingLastPathComponent().lastPathComponent
        return sheet(text: preview.text, extra: findings(preview), note: note(preview)) {
            CardHeader(title: "\(folder) / \(file.lastPathComponent)", icon: "doc.text", full: preview.path) {
                switch preview.check.verdict {
                case .passed where preview.exists: Label("Already there", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Color.apricot)
                case .passed: Label("Checks passed", systemImage: "checkmark.circle.fill").foregroundStyle(Color.aqua)
                case .failed: Label("Checks failed", systemImage: "xmark.octagon.fill").foregroundStyle(Color.apricot)
                case .unavailable: Label("Couldn’t be checked", systemImage: "questionmark.circle.fill").foregroundStyle(Color.apricot)
                }
            }
        } buttons: {
            back
            Act("Correct", icon: "mic.fill") { reply() }
            if preview.canBeWritten {
                // No Return key for this one. It takes a deliberate press.
                Act("Write \(file.lastPathComponent)", icon: "arrow.down.doc.fill", isMain: true) { idea.write() }
            } else {
                Act("Check again", icon: "arrow.clockwise", isMain: true) { idea.lookAgain() }
            }
        }
    }

    private func note(_ preview: StudioCore.Preview) -> String {
        if preview.canBeWritten { return "The session keeps the answers you sent." }
        if preview.check.verdict != .passed { return "Nothing can be written until the checks pass." }
        return "Storyboard never writes over a file. Move \(URL(filePath: preview.path).lastPathComponent) out of the way, then check again."
    }

    private func findings(_ preview: StudioCore.Preview) -> [String] {
        let found = preview.check.findings.map { "Line \($0.line): \($0.message)" }
        return preview.check.verdict == .passed ? [] : [preview.check.problem].compactMap(\.self) + found
    }

    // MARK: The sheet

    private func sheet(
        text: String, isPlain: Bool = false, extra: [String] = [], note: String, @ViewBuilder header: @escaping () -> some View, @ViewBuilder buttons: @escaping () -> some View
    ) -> some View {
        let title = idea.standing.title
        return Desk(eyebrow: "\(title.over)    /    \(idea.name)", heading: title.line) { room in
            VStack(alignment: .leading, spacing: 18 * layout.unit) {
                header()
                Divider().overlay(.white.opacity(0.25))
                if !extra.isEmpty {
                    Fading(maxHeight: 84 * layout.unit) {
                        VStack(alignment: .leading, spacing: 6 * layout.unit) { ForEach(extra, id: \.self) { Text($0) } }.font(layout.words(14, .medium)).foregroundStyle(Color.apricot).textSelection(.enabled)
                    }
                    Divider().overlay(.white.opacity(0.25))
                }
                let used = (54 + 20 + 18 + 1 + 18 + (extra.isEmpty ? 0 : min(Double(extra.count) * 23, 84) + 37)) * layout.unit
                Quote(
                    text: isPlain ? Styled.text(text, highlights: [], look: .init(size: 17 * layout.wordUnit, lineSpacing: 5 * layout.wordUnit, alignment: .left)) : Styled.document(text, size: 16 * layout.wordUnit),
                    width: layout.cardText, maxHeight: max(room - used, 60 * layout.unit), label: title.line
                )
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Layout.window)) } action: { onSheet($0.insetBy(dx: -27 * layout.unit, dy: -27 * layout.unit)) }
        } foot: {
            if idea.remark != nil, idea.replyID != nil {
                RemarkComposer(studio: studio).transition(.opacity)
            } else {
                DeskFoot(studio: studio, note: note, buttons: buttons).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: idea.remark == nil)
        .animation(.easeOut(duration: 0.18), value: idea.work == nil)
    }
}

/// A reply to what's under review. It's spoken or typed, and it's editable text either way before it goes.
private struct RemarkComposer: View {
    let studio: Studio
    @Environment(\.layout) private var layout
    private var idea: Idea { studio.idea }
    private var text: String { idea.remark?.text ?? "" }

    var body: some View {
        VStack(spacing: 11 * layout.unit) {
            if let problem = idea.problem { ProblemBar(problem: problem, studio: studio) }
            HStack(spacing: 10 * layout.unit) {
                Image(systemName: idea.isListening ? "mic.fill" : "keyboard").foregroundStyle(Color.apricot).accessibilityHidden(true)
                Eyebrow("Your correction  ·  \(state)")
                Spacer()
                Text("The planner redrafts from it.").font(layout.body(12)).foregroundStyle(.white.opacity(0.7))
            }
            Group {
                if idea.listening?.target == .reply {
                    // Pressing it goes over to typing, and what was heard stays.
                    Button { idea.stopListening() } label: {
                        ScrollView {
                            Text(text.isEmpty ? "Go ahead, I’m listening…" : text).foregroundStyle(.white.opacity(text.isEmpty ? 0.66 : 1)).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .defaultScrollAnchor(.bottom)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Your correction").accessibilityValue(text)
                } else {
                    Editor(
                        text: text, placeholder: "What should change?", look: Styled.Look(size: 17 * layout.wordUnit, lineSpacing: 4 * layout.wordUnit, alignment: .left), label: "Your correction",
                        isLive: { idea.isReplying }, onChange: { idea.typedRemark($0) }, onLeave: { idea.cancelRemark() }
                    )
                    .disabled(idea.work != nil)
                }
            }
            .font(layout.words(17)).padding(.horizontal, 14 * layout.unit).padding(.vertical, 9 * layout.unit).frame(height: 88 * layout.unit)
            .background(Color(0x0B1929).opacity(0.9), in: RoundedRectangle(cornerRadius: 14 * layout.unit))
            .overlay(RoundedRectangle(cornerRadius: 14 * layout.unit).strokeBorder(.white.opacity(0.3)))
            if let work = idea.work {
                WorkLine(work: work) { idea.stopWork() }
            } else {
                HStack(spacing: 14 * layout.unit) {
                    Act("Cancel", icon: "xmark") { idea.cancelRemark() }
                    Act(idea.isListening ? "Stop" : "Dictate", icon: idea.isListening ? "stop.fill" : "mic.fill") { idea.toggleRemarkDictation() }
                    Act("Send correction", icon: "paperplane.fill", isMain: true) { idea.sendRemark() }.disabled(!idea.canSendRemark)
                }
            }
        }
        .foregroundStyle(.white).frame(width: layout.cardWidth).padding(.bottom, 24 * layout.unit)
    }

    private var state: String {
        guard let listening = idea.listening, listening.target == .reply else { return "Mic off" }
        return switch listening.phase {
        case .starting: "Starting"
        case .preparing: "Getting this Mac’s speech model"
        case .hearing: idea.isDemo ? "Playing" : "Listening"
        case .finishing: "Finishing"
        }
    }
}

/// The plan is on disk. Only the planner's own word for it brings this up.
struct FinishScreen: View {
    let studio: Studio
    let path: String
    let snippet: String
    @Environment(\.layout) private var layout
    @State private var hasCopied = false
    private var idea: Idea { studio.idea }

    var body: some View {
        let file = URL(filePath: path)
        ZStack {
            VStack(spacing: 12 * layout.unit) {
                HStack(spacing: 7 * layout.unit) {
                    Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
                    Eyebrow("Plan written")
                }
                .foregroundStyle(Color(0x185E55))
                Heading("\(idea.name.capitalizedFirst) is ready.").foregroundStyle(Color.ink)
            }
            .position(x: layout.middle, y: layout.top(148)).accessibilitySortPriority(Reading.title)
            VStack(spacing: 20 * layout.unit) {
                Label { Text("\(file.deletingLastPathComponent().lastPathComponent) / \(file.lastPathComponent)").lineLimit(1).truncationMode(.middle) } icon: { Image(systemName: "doc.text.fill") }
                    .font(layout.mono(23, .medium)).help(path).accessibilityLabel("Written to \(path)").frame(maxWidth: layout.textWidth)
                Text("To give your agents the plan, paste the snippet into AGENTS.md.").font(layout.body(18)).foregroundStyle(.white.opacity(0.84)).multilineTextAlignment(.center)
                HStack(spacing: 14 * layout.unit) {
                    Act("Reveal in Finder", icon: "folder") { studio.reveal(path) }
                    Act(studio.isCheckingPlan ? "Checking the plan…" : "Export for Runciter…", icon: "square.and.arrow.up") { studio.openExport() }
                    Act(hasCopied ? "Copied" : "Copy agent snippet", icon: hasCopied ? "checkmark" : "doc.on.doc", isMain: true) {
                        studio.copy(snippet)
                        hasCopied = true
                        idea.announce("Copied. Paste it into AGENTS.md at the top of the project.")
                    }
                    .help(snippet)
                }
                .padding(.top, 14 * layout.unit)
            }
            .foregroundStyle(.white).position(x: layout.middle, y: layout.bottom(644)).accessibilitySortPriority(Reading.words)
        }
        .task(id: hasCopied) {
            guard hasCopied else { return }
            try? await Task.sleep(for: .seconds(2.5))
            hasCopied = false
        }
    }
}
