import AppKit
import StoryboardExport
import StudioCore
import SwiftUI

extension NSWindow {
    /// Puts an export over the window to read and correct, until it's written or cancelled. `onCancel` is Cancel and
    /// Escape, which may ask first.
    func showExport(of idea: Idea, onExport: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        guard let exporting = idea.exporting else { return }
        let sheet = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        sheet.title = "Export for Runciter"
        sheet.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: ExportSheet(idea: idea, exporting, onExport: onExport, onCancel: onCancel) { [weak self, weak sheet] in
            guard let sheet else { return }
            // A folder may still be being chosen.
            sheet.attachedSheet.map(sheet.endSheet)
            self?.endSheet(sheet)
        })
        sheet.contentView = view
        sheet.setContentSize(view.fittingSize)
        // Without this the goal would open selected, and the next key would replace it.
        sheet.initialFirstResponder = view
        beginSheet(sheet)
        // It's a page of text, so it's as light or as dark as the Mac is, whatever the window is.
        sheet.appearanceSource = NSApp
    }
}

/// The two files Runciter would get, to read and correct before they're written anywhere. Nothing in it moves.
struct ExportSheet: View {
    let idea: Idea
    /// Asks for a folder, then writes what the fingerprint names.
    let onExport: (String) -> Void
    /// Cancel and Escape. Corrections are asked about before they go.
    let onCancel: () -> Void
    let onDone: () -> Void
    /// What stays on screen while the sheet closes.
    @State private var last: Idea.Exporting

    init(idea: Idea, _ exporting: Idea.Exporting, onExport: @escaping (String) -> Void, onCancel: @escaping () -> Void, onDone: @escaping () -> Void) {
        self.idea = idea
        self.onExport = onExport
        self.onCancel = onCancel
        self.onDone = onDone
        _last = State(initialValue: exporting)
    }

    var body: some View {
        let exporting = idea.exporting ?? last, report = exporting.report, frames = exporting.review.frames
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Export for Runciter").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text("Runciter builds from a plan one milestone at a time, and stops at each one for a person. This is how it would read yours. Correct anything that’s off.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            Divider()
            Form {
                Section("From your plan") {
                    if let hidden = report.notes.first(where: { $0.code == "hiddenInPlan" }) { Caution(hidden.message.typeset) }
                    LabeledContent("Project", value: exporting.review.project.title)
                    line("Goal", \.project.goal, note: report.notes.first { $0.code == "goal" })
                    line("Budget", \.project.budget, 80, note: report.notes.first { $0.code == "budget" })
                    Words("Intent", report.intent ?? "")
                    ForEach(exporting.review.constraints, id: \.id) { Words("Constraint \($0.id)", $0.text) }
                }
                ForEach(frames.indices, id: \.self) { index in
                    milestone(index, of: frames.count, cites: frames[index].refs)
                    if exporting.review.gaps.indices.contains(index) { gap(index, steps: exporting.review.gaps[index].steps.count) }
                }
                Section("What will be written") {
                    LabeledContent("New folder", value: exporting.review.project.id)
                    Contents(name: "keyframes.md", what: "Your plan, exactly as it is", data: exporting.plan, fingerprint: report.planSHA256)
                    Contents(name: "storyboard.json", what: "Everything above", data: exporting.companion, fingerprint: report.reviewSHA256)
                }
            }
            .formStyle(.grouped)
            Divider()
            foot(exporting, report)
        }
        .frame(width: 640, height: 580)
        .onChange(of: idea.exporting) { _, now in if let now { last = now } else { onDone() } }
    }

    // MARK: What can be corrected

    private func milestone(_ index: Int, of count: Int, cites: [String]) -> some View {
        Section("Milestone \(index + 1) of \(count)") {
            let place = "Milestone \(index + 1)"
            line("Title", \.frames[index].title, 80, in: place)
            line("Decision", \.frames[index].decision, in: place)
            line("Proof", \.frames[index].proof, in: place)
            LabeledContent("From the plan", value: cites.formatted(.list(type: .and)))
        }
    }

    private func gap(_ index: Int, steps: Int) -> some View {
        Section("Between \(index + 1) and \(index + 2)") {
            let place = "Between milestones \(index + 1) and \(index + 2)"
            ForEach(0..<steps, id: \.self) { step in line("Step \(step + 1)", \.gaps[index].steps[step].title, 80, in: place) }
            line("Agent decides", \.gaps[index].delegate, in: place)
            line("Limits", \.gaps[index].limits, in: place)
        }
    }

    private func line(_ name: String, _ path: WritableKeyPath<Review, String> & Sendable, _ limit: Int = 360, in place: String? = nil, note: StoryboardExport.Problem? = nil) -> some View {
        let text = Binding { (idea.exporting ?? last).review[keyPath: path] } set: { idea.correctExport(path, to: $0) }
        return Line(name: name, place: place, text: text, limit: limit, note: note?.message.typeset)
    }

    // MARK: Going on

    private func foot(_ exporting: Idea.Exporting, _ report: Report) -> some View {
        HStack(spacing: 12) {
            if let problem = exporting.problem {
                Caution(problem)
            } else if let refusal = exporting.refusal {
                Caution(refusal)
            } else {
                Text("You choose the folder next. Nothing is sent to Runciter.").foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button("Cancel") { onCancel() }.keyboardShortcut(.cancelAction)
            // No Return key for this one. It takes a deliberate press.
            Button("Export These Files…") { onExport(report.reviewSHA256) }.keyboardShortcut("e", modifiers: [.command, .shift]).buttonStyle(.borderedProminent)
                .disabled(report.status != "done")
                // A new one for each change. Otherwise its keys go on confirming what it first showed.
                .id(report.reviewSHA256)
        }
        .padding(16)
    }
}

/// One line that can be corrected, with whatever needs a look under it.
private struct Line: View {
    let name: String
    /// Where it is, for VoiceOver, since every milestone has a title.
    let place: String?
    @Binding var text: String
    let limit: Int
    let note: String?

    private var caution: String? {
        let count = text.unicodeScalars.count
        if count > limit { return "\(count) characters. The most is \(limit)." }
        if text.allSatisfy(\.isWhitespace) { return note ?? "This can’t be empty." }
        return hasHiddenText(text) ? "Part of this doesn’t show. An agent would still read it." : note
    }

    var body: some View {
        LabeledContent(name) {
            VStack(alignment: .leading, spacing: 5) {
                TextField([place, name].compactMap(\.self).joined(separator: ", "), text: $text, axis: .vertical).labelsHidden().textFieldStyle(.roundedBorder).accessibilityHint(caution ?? "")
                if let caution { Caution(caution).font(.callout) }
            }
            .multilineTextAlignment(.leading).frame(width: 430, alignment: .leading)
        }
    }
}

/// Something from the plan that's only here to read.
private struct Words: View {
    let name: String, text: String

    init(_ name: String, _ text: String) { (self.name, self.text) = (name, text) }

    var body: some View {
        LabeledContent(name) { Text(text).textSelection(.enabled).multilineTextAlignment(.leading).frame(width: 430, alignment: .leading) }
    }
}

/// One of the two files: what it is, how to tell it apart, and all of it on request.
private struct Contents: View {
    let name: String, what: String, data: Data, fingerprint: String
    @State private var isOpen = false

    var body: some View {
        LabeledContent {
            HStack {
                Text("\(data.count.formatted()) bytes · \(fingerprint.prefix(8))…\(fingerprint.suffix(4))").help("SHA-256 \(fingerprint)")
                Button(isOpen ? "Hide" : "Show") { isOpen.toggle() }.accessibilityLabel("\(isOpen ? "Hide" : "Show") \(name)")
            }
        } label: {
            Text(name)
            Text(what)
        }
        if isOpen { Text(String(decoding: data, as: UTF8.self)).font(.callout.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
    }
}

/// Something to look at. The words keep the text's own colour, so they read on light and dark.
private struct Caution: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Label { Text(text).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
    }
}
