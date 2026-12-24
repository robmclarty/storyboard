import StudioArt
import StudioCore
import SwiftUI

/// What would be sent, where, and who would read it. Nothing has gone anywhere until Send answers.
struct HandoffScreen: View {
    let studio: Studio
    @Environment(\.layout) private var layout
    private var idea: Idea { studio.idea }

    /// The round that's waiting: the three answers, or a further round's.
    private var round: Interview { idea.asked }

    var body: some View {
        Desk(eyebrow: "Handoff    /    \(idea.name)", heading: "Send these answers?") { room in
            VStack(alignment: .leading, spacing: 18 * layout.unit) {
                CardHeader(title: idea.project?.lastPathComponent ?? "No project folder yet", icon: "folder", full: idea.project?.path) {
                    HStack(spacing: 12 * layout.unit) {
                        if idea.isDemo {
                            Label("Scripted demo", systemImage: "theatermasks.fill").foregroundStyle(Color.aqua)
                        } else {
                            Label("Quick interview", systemImage: "bolt.fill").foregroundStyle(Color.aqua)
                            if !idea.isSent, idea.project != nil { Small("Change…") { studio.chooseProject() } }
                        }
                    }
                }
                Divider().overlay(.white.opacity(0.25))
                Fading(maxHeight: max(room - 111 * layout.unit, 90 * layout.unit)) {
                    VStack(alignment: .leading, spacing: 17 * layout.unit) {
                        ForEach(round.questions.indices, id: \.self) { row($0) }
                        Divider().overlay(.white.opacity(0.25))
                        readers
                    }
                }
            }
        } foot: {
            DeskFoot(studio: studio, note: note) {
                Act("Back to scenes", icon: "arrow.left") { idea.previous() }
                if idea.project == nil, !idea.isDemo {
                    Act("Choose folder", icon: "folder", isMain: true) { studio.chooseProject() }
                } else if !idea.missingSettings().isEmpty {
                    Act("Choose models", icon: "cpu", isMain: true) { studio.openSettings() }
                } else {
                    Act("Send answers", icon: "paperplane.fill", isMain: true) { idea.sendAnswers() }.disabled(!idea.canSend)
                }
            }
        }
    }

    private func row(_ index: Int) -> some View {
        let question = round.questions[index], answer = round.answers[index]
        return HStack(alignment: .firstTextBaseline, spacing: 14 * layout.unit) {
            Text("0\(index + 1)").font(layout.mono(13, .bold)).foregroundStyle(Accent.light[index % 3])
            VStack(alignment: .leading, spacing: 5 * layout.unit) {
                Text(question.text.typeset).font(layout.words(13)).foregroundStyle(.white.opacity(0.72))
                if answer.isAnswered {
                    Text(answer.text.trimmed).font(layout.words(17)).lineSpacing(4 * layout.wordUnit).textSelection(.enabled)
                } else {
                    HStack(spacing: 10 * layout.unit) {
                        Text(answer.skipped ? "Skipped, so it’s left out." : "Not answered yet.").font(layout.words(17)).foregroundStyle(answer.skipped ? .white.opacity(0.74) : Color.apricot)
                        if idea.canAnswer { Small("Answer") { idea.go(to: .capture(index)) } }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var readers: some View {
        HStack(spacing: 12 * layout.unit) {
            Image(systemName: "cpu").foregroundStyle(Color.lilac).accessibilityHidden(true)
            if idea.isDemo {
                Text("This follows a script. No model reads it, and its plan goes in a temporary folder.")
            } else {
                let missing = idea.missingSettings()
                if missing.isEmpty { Text("Read by \(studio.models.readers).") } else { Text("Still needed: \(missing.formatted(.list(type: .and))).").foregroundStyle(Color.apricot) }
                Spacer(minLength: 0)
                if missing.isEmpty || idea.project == nil { Small("Model settings") { studio.openSettings() } }
            }
        }
        .font(layout.body(14)).fixedSize(horizontal: false, vertical: true)
    }

    private var note: String {
        switch round.outgoing {
        case .waiting: "Answer or skip every question first."
        case .nothingSaid: "Every question was skipped. The planner needs at least one answer."
        case .ready where !idea.isDemo && idea.project != nil && !idea.missingSettings().isEmpty: "Nothing has been sent. The planner needs to know which models to ask first."
        case .ready: idea.work == nil ? "Nothing has been sent yet. This sends these words once, together." : "You can go on looking at the scenes meanwhile."
        }
    }
}
