import StudioArt
import StudioCore
import SwiftUI

/// One thing about the project that the person can judge, over the words it was drawn from.
///
/// The words, the controls and the filmstrip stay where they are while the scene behind them changes.
struct SceneScreen: View {
    let studio: Studio
    let role: Role
    @Environment(\.layout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private var idea: Idea { studio.idea }
    private var answer: Answer { idea.brief.answers[role.rawValue] }
    private var story: Story { idea.stories[role.rawValue] }
    private var isDark: Bool { Pose(role).isDark }

    var body: some View {
        ZStack {
            title.position(x: layout.middle, y: layout.top(151)).accessibilitySortPriority(Reading.title)
            if let correcting = idea.correcting {
                CorrectionPanel(studio: studio, correcting: correcting).position(x: layout.middle, y: layout.bottom(645)).transition(.opacity).accessibilitySortPriority(Reading.words)
            } else {
                Group {
                    words.position(x: layout.middle, y: layout.bottom(569)).accessibilitySortPriority(Reading.words)
                    Group {
                        if let work = idea.work { WorkLine(work: work) { idea.stopWork() } } else { actions }
                    }
                    .position(x: layout.middle, y: layout.bottom(666)).accessibilitySortPriority(Reading.actions)
                    Filmstrip(studio: studio, role: role).position(x: layout.middle, y: layout.bottom(753)).accessibilitySortPriority(Reading.extras)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: reducesMotion ? 0.12 : 0.24), value: role)
        .animation(.easeOut(duration: 0.18), value: idea.correcting == nil)
        .animation(.easeOut(duration: 0.18), value: idea.work == nil)
    }

    private var title: some View {
        VStack(spacing: 12 * layout.unit) {
            Eyebrow("\(role.number)   /   03     \(role.title)").opacity(0.82).accessibilityLabel("Scene \(role.rawValue + 1) of 3, \(role.title)")
            Heading(story.heading.text.typeset)
        }
        .foregroundStyle(isDark ? Color.paper : Color.ink).modifier(Legible(isOnDark: isDark))
        .id(role).transition(.opacity)
    }

    // MARK: Words

    private var words: some View {
        VStack(spacing: 13 * layout.unit) {
            HStack(spacing: 9 * layout.unit) {
                Image(systemName: "quote.opening").foregroundStyle(Color.apricot).accessibilityHidden(true)
                Eyebrow(idea.isSent && !idea.isDemo ? "Your words  ·  Sent" : "Your words")
            }
            .foregroundStyle(.white.opacity(0.8))
            if answer.isAnswered {
                Quote(
                    text: Styled.text(answer.text, highlights: answer.phrases.highlights, look: look, spoken: idea.speaking),
                    phrases: answer.phrases.map(\.span), selection: idea.selection?.question == role.rawValue ? idea.selection?.span : nil,
                    width: layout.textWidth, maxHeight: 107 * layout.unit, label: "Your words, \(role.title)"
                ) { idea.select($0, in: role.rawValue) }
                .id(role).transition(.opacity)
            } else {
                VStack(spacing: 5 * layout.unit) {
                    Text(answer.skipped ? "Skipped" : "Not answered yet").font(layout.body(23, .semibold))
                    Text(answer.skipped ? "This question is left out of the plan’s answers." : idea.brief.questions[role.rawValue].text.typeset).font(layout.body(16)).foregroundStyle(.white.opacity(0.76))
                }
                .foregroundStyle(.white).multilineTextAlignment(.center).frame(maxWidth: layout.textWidth)
                .id(role).transition(.opacity)
            }
        }
    }

    private var look: Styled.Look {
        // A long answer is set a little smaller, and past that it scrolls.
        let size = answer.text.count > 260 ? 18.0 : answer.text.count > 180 ? 20 : 23
        return Styled.Look(size: size * layout.wordUnit, lineSpacing: 6 * layout.wordUnit)
    }

    // MARK: Actions

    private var actions: some View {
        HStack(spacing: 13 * layout.unit) {
            if answer.isAnswered {
                Act(idea.isReading ? "Stop reading" : "Read aloud", icon: idea.isReading ? "stop.fill" : "speaker.wave.2.fill") { idea.toggleReading() }
                    .help(idea.isReading ? "Stop reading (Space)" : "Read your words with this Mac’s own voice (Space)")
                if idea.canCorrect {
                    Act("Correct", icon: "mic.fill") { idea.correct() }
                        .help(idea.selection?.question == role.rawValue ? "Change what’s selected (⌘K)" : "Select a passage to change it, or change the whole answer (⌘K)")
                }
            } else if idea.canCorrect {
                Act("Answer", icon: "pencil") { idea.go(to: .capture(role.rawValue)) }
            }
            let onward = role != .boundaries ? "Next scene" : idea.isSent ? "See the plan" : "Draft plan"
            Act(onward, icon: "arrow.right", isMain: true) { idea.next() }
        }
    }
}

/// The three scenes in small, or which of them this is when there's no room for that.
private struct Filmstrip: View {
    let studio: Studio
    let role: Role
    @Environment(\.layout) private var layout
    private var idea: Idea { studio.idea }

    var body: some View {
        if layout.isNarrow { position } else { frames }
    }

    private var frames: some View {
        HStack(spacing: 16 * layout.unit) {
            ForEach(Role.allCases, id: \.self) { item in
                let isHere = item == role
                Button { idea.go(to: .scene(item)) } label: {
                    HStack(spacing: 11 * layout.unit) {
                        frame(item)
                        VStack(alignment: .leading, spacing: 4 * layout.unit) {
                            Text(item.number).font(layout.mono(11, .bold)).foregroundStyle(isHere ? Color.apricot : .white.opacity(0.72))
                            Text(item.title).font(layout.body(14, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(8 * layout.unit).frame(width: 218 * layout.unit)
                    .background(.white.opacity(isHere ? 0.14 : 0.055), in: RoundedRectangle(cornerRadius: 13 * layout.unit))
                    .overlay(RoundedRectangle(cornerRadius: 13 * layout.unit).stroke(isHere ? Color.apricot : .white.opacity(0.15), lineWidth: isHere ? 2 * layout.unit : 1))
                    .contentShape(RoundedRectangle(cornerRadius: 13 * layout.unit))
                }
                .buttonStyle(Plain()).contentShape(.focusEffect, RoundedRectangle(cornerRadius: 13 * layout.unit))
                .accessibilityLabel("Scene \(item.rawValue + 1) of 3, \(item.title)").accessibilityAddTraits(isHere ? .isSelected : [])
            }
        }
        .foregroundStyle(.white)
    }

    /// The scene as it's drawn, cut to the strip of it that says the most.
    @ViewBuilder private func frame(_ item: Role) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7 * layout.unit)
        Group {
            if let picture = studio.thumbnails.image(of: idea.stories[item.rawValue]) {
                Image(decorative: picture, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fill).frame(width: 95.1 * layout.unit, height: 65 * layout.unit).offset(y: 8 * layout.unit)
            } else {
                Color.deep
            }
        }
        .frame(width: 86 * layout.unit, height: 46 * layout.unit).clipShape(shape)
        .overlay {
            if !idea.brief.answers[item.rawValue].isAnswered {
                // Nothing to picture yet, and the frame says so.
                ZStack {
                    shape.fill(Color.deep.opacity(0.72))
                    Image(systemName: idea.brief.answers[item.rawValue].skipped ? "arrow.turn.down.right" : "questionmark").font(layout.body(15, .bold)).foregroundStyle(Accent.light[item.rawValue])
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var position: some View {
        HStack(spacing: 18 * layout.unit) {
            step("chevron.left", "Previous scene", isPossible: role != .idea) { idea.previous() }
            VStack(spacing: 7 * layout.unit) {
                Text("Scene \(role.rawValue + 1) of 3  ·  \(role.title)").font(layout.body(14, .semibold))
                HStack(spacing: 6 * layout.unit) {
                    ForEach(Role.allCases, id: \.self) { Capsule().fill($0 == role ? Color.apricot : .white.opacity(0.3)).frame(width: 24 * layout.unit, height: 4 * layout.unit) }
                }
            }
            .frame(minWidth: 210 * layout.unit).accessibilityElement(children: .combine)
            step("chevron.right", "Next scene", isPossible: role != .boundaries) { idea.next() }
        }
        .foregroundStyle(.white)
    }

    private func step(_ icon: String, _ name: String, isPossible: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).font(layout.body(14, .bold)).frame(width: 38 * layout.unit, height: 38 * layout.unit) }
            .buttonStyle(Capped(isMain: false)).disabled(!isPossible).accessibilityLabel(name)
    }
}

/// A correction where it's being made: what was said, what it would say instead, and the sentence it leaves.
private struct CorrectionPanel: View {
    let studio: Studio
    let correcting: Idea.Correcting
    @Environment(\.layout) private var layout
    private var idea: Idea { studio.idea }
    private var correction: Correction { correcting.correction }

    var body: some View {
        VStack(spacing: 14 * layout.unit) {
            status
            if let problem = correcting.problem ?? idea.problem?.text {
                HStack(spacing: 9 * layout.unit) {
                    Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
                    Text(problem).lineLimit(3)
                }
                .font(layout.body(15, .medium)).foregroundStyle(Color.apricot).frame(maxWidth: layout.textWidth)
            }
            if !correcting.isStale {
                if correcting.phase == .typing { typing } else if correction.isWhole { whole } else { passage }
            }
            HStack(spacing: 8 * layout.unit) { buttons }.padding(.top, 10 * layout.unit)
        }
        .foregroundStyle(.white)
    }

    private var isOn: Bool { idea.isListening }

    private var status: some View {
        HStack(spacing: 14 * layout.unit) {
            Image(systemName: isOn ? "mic.fill" : correcting.phase == .typing ? "keyboard" : "mic.fill").foregroundStyle(Color.apricot).accessibilityHidden(true)
            Eyebrow(correction.isWhole ? "Whole answer  ·  \(state)" : "Correction  ·  \(state)")
            if correcting.phase != .typing, !correction.isWhole {
                // The bars are the world's own, drawn where this leaves room for them.
                Color.clear.frame(width: 146 * layout.unit, height: 35 * layout.unit)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Layout.window)) } action: { studio.correctionTrace = $0 }
                    .onDisappear { studio.correctionTrace = nil }
            }
        }
        .frame(minHeight: 35 * layout.unit)
    }

    private var state: String {
        guard let listening = idea.listening, listening.target == .correction(correction.question) else { return correcting.phase == .typing ? "Typing" : "Mic off" }
        return switch listening.phase {
        case .starting: "Starting"
        case .preparing: "Getting this Mac’s speech model"
        case .hearing: idea.isDemo ? "Playing" : "Listening"
        case .finishing: "Finishing"
        }
    }

    // MARK: One passage

    private var isWaiting: Bool { correcting.phase == .listening && correction.proposed == correction.original }

    private var passage: some View {
        VStack(spacing: 14 * layout.unit) {
            ViewThatFits(in: .horizontal) {
                pair(size: 33)
                pair(size: 24)
                VStack(spacing: 6 * layout.unit) { sides(size: 22) }.frame(maxWidth: layout.textWidth)
            }
            .frame(maxWidth: layout.textWidth)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isStaticText)
            .accessibilityLabel(isWaiting ? "Say what to use instead of “\(correction.original)”" : "“\(correction.original)” becomes “\(correction.proposed)”")
            result
        }
    }

    private func pair(size: Double) -> some View {
        HStack(spacing: 17 * layout.unit) { sides(size: size) }.lineLimit(1).fixedSize()
    }

    @ViewBuilder private func sides(size: Double) -> some View {
        Text(correction.original).strikethrough().foregroundStyle(.white.opacity(0.68)).font(layout.serif(size))
        Image(systemName: "arrow.right").font(layout.body(19)).foregroundStyle(Color.apricot)
        Text(isWaiting ? "say it now…" : correction.proposed).foregroundStyle(isWaiting ? Color.aqua.opacity(0.7) : Color.aqua).font(layout.serif(size))
    }

    /// The whole sentence as it would read, with the new words marked.
    private var result: some View {
        Fading(maxHeight: 48 * layout.unit) { Text(idea.brief.sentence(with: correction)).font(layout.words(18)).multilineTextAlignment(.center).frame(maxWidth: .infinity) }
            .frame(maxWidth: layout.textWidth)
            .accessibilityLabel("It would read: \(idea.brief.sentence(with: correction))")
    }

    // MARK: Typing

    private var typing: some View {
        VStack(spacing: 14 * layout.unit) {
            HStack(spacing: 17 * layout.unit) {
                if !correction.isWhole {
                    Text(correction.original).strikethrough().foregroundStyle(.white.opacity(0.68)).font(layout.serif(24)).lineLimit(2).frame(maxWidth: 330 * layout.unit).fixedSize(horizontal: true, vertical: false)
                    Image(systemName: "arrow.right").font(layout.body(19)).foregroundStyle(Color.apricot)
                }
                Editor(
                    text: correction.proposed, selecting: correction.isWhole ? nil : Span(0, correction.proposed.utf16.count), placeholder: "What it should say",
                    look: Styled.Look(size: correction.isWhole ? 19 * layout.wordUnit : 22 * layout.unit, isSerif: !correction.isWhole, lineSpacing: 4 * layout.unit, alignment: .left),
                    label: correction.isWhole ? "Your whole answer" : "What to use instead of “\(correction.original)”",
                    isLive: { idea.correcting?.phase == .typing }, onChange: { idea.typedCorrection($0) }, onLeave: { idea.cancelCorrection() }
                )
                .padding(.horizontal, 12 * layout.unit).padding(.vertical, 5 * layout.unit)
                .frame(height: (correction.isWhole ? 118 : 46) * layout.unit)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12 * layout.unit))
                .overlay(RoundedRectangle(cornerRadius: 12 * layout.unit).strokeBorder(.white.opacity(0.26)))
            }
            .frame(maxWidth: layout.textWidth)
            if !correction.isWhole { result }
        }
    }

    // MARK: A whole answer

    /// The answer as it would be, with what goes struck through where it was.
    private var whole: some View {
        Fading(maxHeight: 112 * layout.unit) { Text(comparison).font(layout.words(20)).lineSpacing(5 * layout.unit).multilineTextAlignment(.center).frame(maxWidth: .infinity) }
            .frame(maxWidth: layout.textWidth)
            .accessibilityLabel("Your answer would read: \(correction.proposed)")
    }

    private var comparison: AttributedString {
        let change = correction.change
        var gone = AttributedString(change.removed), new = AttributedString(change.added)
        gone.strikethroughStyle = .single
        gone.foregroundColor = .white.opacity(0.62)
        new.foregroundColor = Color.aqua
        new.underlineStyle = .single
        return AttributedString(change.before) + gone + AttributedString(!change.removed.isEmpty && !change.added.isEmpty ? " " : "") + new + AttributedString(change.after)
    }

    // MARK: Buttons

    @ViewBuilder private var buttons: some View {
        Act("Cancel", icon: "xmark") { idea.cancelCorrection() }
        if !correcting.isStale {
            if isOn {
                Act("Stop", icon: "stop.fill") { idea.stopListening() }
            } else if correcting.phase == .typing {
                if !correction.isWhole, !idea.isDemo { Act("Say it", icon: "mic.fill") { idea.speakCorrection() } }
            } else {
                if !correction.isWhole, !idea.isDemo { Act("Say it again", icon: "mic.fill") { idea.speakCorrection() } }
                Act("Edit text", icon: "keyboard") { idea.typeCorrection() }
            }
            if correction.isWhole, correcting.phase == .typing {
                Act("Preview", icon: "eye", isMain: true) { idea.reviewCorrection() }.disabled(!correction.changesSomething)
            } else {
                Act("Use correction", icon: "checkmark", isMain: true) { idea.useCorrection() }.disabled(!correcting.canBeUsed)
            }
        }
    }
}
