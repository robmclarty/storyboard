import StudioArt
import StudioCore
import StudioVoice
import SwiftUI

extension Layout {
    /// Where a pinned phrase stands over the hills: the bottom of its label, where its post starts, and where that meets the ground.
    struct PinPlace: Equatable {
        let x: Double, top: Double, foot: Double
        /// Whether there's room for a post under the label. Where there isn't, the label is enough.
        var hasPost: Bool { foot - top > 8 }
    }

    /// A pin stands as tall as it was drawn, and shorter where that would cover the question, which ends at `question`.
    func pin(_ slot: Int, under question: Double) -> PinPlace {
        let fit = fit(.capture), across = [0.216, 0.49, 0.746][slot % 3]
        let foot = fit.point(0, [402.03, 370.46, 431.96][slot % 3]).y, drawn = foot - [71.42, 91.92, 64.04][slot % 3] * fit.scale
        return PinPlace(x: size.width * across, top: max(drawn, question + 48 * unit), foot: foot)
    }

    /// Where the voice's bars go while an answer is spoken.
    var trace: CGRect { CGRect(x: middle - 156.3 * unit, y: bottom(652.9), width: 312.6 * unit, height: 47.15 * unit) }
}

/// One question in an open sky, the voice under it, and the person's words as they're said.
struct CaptureScreen: View {
    let studio: Studio
    let index: Int
    @Environment(\.layout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private var idea: Idea { studio.idea }
    private var question: Question { idea.asked.questions[index] }
    private var answer: Answer { idea.asked.answers[index] }
    private var isTyping: Bool { idea.typing?.question == index }
    private var isBusy: Bool { idea.listening?.target == .answer(index) }

    var body: some View {
        ZStack {
            ask.onGeometryChange(for: Double.self) { $0.frame(in: .named(Layout.window)).maxY } action: { studio.questionEnd = $0 }
                .position(x: layout.middle, y: layout.top(question.text.count > 36 ? 164 : 168.9)).accessibilitySortPriority(Reading.title)
            if idea.round == nil { pins } else if !question.options.isEmpty { options.accessibilitySortPriority(Reading.words + 0.5) }
            Group { if isTyping { editor } else { transcript } }.accessibilitySortPriority(Reading.words)
            if let problem = idea.problem { ProblemBar(problem: problem, studio: studio).position(x: layout.middle, y: layout.bottom(isTyping ? 531 : 676.5)).accessibilitySortPriority(Reading.title - 0.5) }
            controls.position(x: layout.middle, y: layout.bottom(752.8)).accessibilitySortPriority(Reading.actions)
        }
        .animation(reducesMotion ? nil : .spring(duration: 0.22, bounce: 0.18), value: answer.phrases)
        .animation(.easeOut(duration: 0.18), value: isTyping)
    }

    // MARK: The question

    private var ask: some View {
        VStack(spacing: 14.35 * layout.unit) {
            HStack(spacing: 10 * layout.unit) {
                HStack(spacing: 4 * layout.unit) {
                    ForEach(idea.asked.questions.indices, id: \.self) { step in
                        Capsule().fill(Color.ink.opacity(step <= index ? 0.86 : 0.2)).frame(width: 19 * layout.unit, height: 4 * layout.unit)
                    }
                }
                .accessibilityHidden(true)
                Eyebrow(question.role?.title ?? "Question \(index + 1) of \(idea.asked.questions.count)", tracking: 2)
            }
            .foregroundStyle(Color.ink.opacity(0.74))
            Heading(question.text.typeset, size: 58.4).foregroundStyle(Color.ink)
        }
        .modifier(Legible(isOnDark: false)).id(index).transition(.opacity)
    }

    // MARK: Pins

    private var pins: some View {
        ForEach(answer.phrases) { phrase in
            let place = layout.pin(phrase.slot, under: studio.questionEnd)
            Button { idea.show(phrase, in: index) } label: {
                HStack(spacing: 8 * layout.unit) {
                    PinSymbol(phrase: phrase).font(layout.body(15, .semibold)).foregroundStyle(Accent.dark[phrase.tint % 3]).accessibilityHidden(true)
                    Text(phrase.label.capitalizedFirst).font(layout.body(15, .semibold)).foregroundStyle(Color.ink).lineLimit(2).minimumScaleFactor(0.78)
                }
                .padding(.horizontal, 15 * layout.unit).padding(.vertical, 6 * layout.unit).frame(minHeight: 39 * layout.unit)
                .background(Color(0xFFFCF5).opacity(0.97), in: RoundedRectangle(cornerRadius: 19.5 * layout.unit))
                .overlay(RoundedRectangle(cornerRadius: 19.5 * layout.unit).strokeBorder(.white.opacity(0.92)))
                .shadow(color: Color.ink.opacity(0.14), radius: 8 * layout.unit, y: 4 * layout.unit)
            }
            .buttonStyle(Plain()).contentShape(.focusEffect, Capsule())
            // It stands on its post, however many lines it takes.
            .frame(width: layout.size.width * 0.25, height: 90 * layout.unit, alignment: .bottom)
            .position(x: place.x, y: place.top - 45 * layout.unit)
            .transition(reducesMotion ? .opacity : .scale(scale: 0.6, anchor: UnitPoint(x: place.x / layout.size.width, y: place.foot / layout.size.height)).combined(with: .opacity))
            .accessibilityLabel(phrase.label).accessibilityHint("Shows where you said it").accessibilitySortPriority(Reading.extras - Double(phrase.slot) / 10)
        }
    }

    /// A menu's answers. Any other words will do too.
    private var options: some View {
        VStack(spacing: 9 * layout.unit) {
            ForEach(Array(question.options.enumerated()), id: \.element) { number, option in
                let isChosen = answer.text == option
                Button { idea.choose(option, for: index) } label: {
                    HStack(spacing: 10 * layout.unit) {
                        Image(systemName: isChosen ? "checkmark.circle.fill" : "\(number + 1).circle").foregroundStyle(isChosen ? Accent.dark[0] : Color.ink.opacity(0.5)).accessibilityHidden(true)
                        Text(option).font(layout.body(15, .semibold)).multilineTextAlignment(.leading)
                        if option == question.recommended { Text("Recommended").font(layout.body(11, .bold)).foregroundStyle(Accent.dark[1]) }
                    }
                    .foregroundStyle(Color.ink).padding(.horizontal, 16 * layout.unit).padding(.vertical, 9 * layout.unit)
                    .background(Color(0xFFFCF5).opacity(0.97), in: RoundedRectangle(cornerRadius: 19 * layout.unit))
                    .shadow(color: Color.ink.opacity(0.14), radius: 8 * layout.unit, y: 4 * layout.unit)
                }
                .buttonStyle(Plain()).accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .frame(maxWidth: 640 * layout.unit).disabled(!idea.canAnswer)
        .position(x: layout.middle, y: layout.fit(.capture).point(0, 350).y)
    }

    // MARK: Words

    private var status: (text: String, color: Color) {
        let quiet = Color(0x84CDC5), warm = Color(0xFF986F)
        if let listening = idea.listening, listening.target == .answer(index) {
            return switch listening.phase {
            case .starting: ("Starting", warm)
            case .preparing(let share): ("Getting this Mac’s speech model" + (share.map { "  ·  \(Int($0 * 100))%" } ?? ""), warm)
            case .hearing: (idea.isDemo ? "Demo  ·  Playing" : "Listening on this Mac", warm)
            case .finishing: ("Finishing your last words", quiet)
            }
        }
        if answer.skipped { return ("Skipped", quiet) }
        if !idea.canAnswer { return (idea.isSent ? "Sent" : "Mic off", quiet) }
        if answer.endingUnsure { return ("Mic off  ·  Check the ending", .apricot) }
        return (idea.isDemo ? "Demo  ·  Mic off" : "Mic off", quiet)
    }

    private var line: some View {
        HStack(spacing: 8 * layout.unit) {
            Circle().fill(status.color).frame(width: 7 * layout.unit, height: 7 * layout.unit).accessibilityHidden(true)
            Eyebrow(status.text, size: 11, tracking: 1.7)
        }
        .foregroundStyle(.white.opacity(0.75))
    }

    private var hint: String {
        if isBusy { return idea.isDemo ? "…" : idea.isListening ? "Go ahead, I’m listening…" : "…" }
        if answer.skipped { return "This question is left out. Answer it any time before you send." }
        if !idea.canAnswer { return "Nothing was sent for this question." }
        return idea.isDemo ? "Press play to hear the example." : "Press Space to talk, or type your answer."
    }

    private var transcript: some View {
        let (tail, dropped) = Styled.tail(of: answer.text, atMost: 166)
        let words = answer.text.isEmpty ? AttributedString(hint) : AttributedString(dropped > 0 ? "…" : "")
            + Styled.words(tail, highlights: answer.phrases.highlights, font: layout.body(24.6), quiet: isBusy ? idea.unsettled : nil, dropped: dropped)
        return Button { idea.type(index) } label: {
            VStack(spacing: 13.3 * layout.unit) {
                line
                Text(words).font(layout.body(24.6)).lineSpacing(6.15 * layout.unit).multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.8)
                    .foregroundStyle(.white.opacity(answer.text.isEmpty ? 0.72 : 1)).frame(width: min(layout.size.width * 0.77, 871 * layout.unit))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!idea.canAnswer)
        .position(x: layout.middle, y: layout.bottom(586.3))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your answer").accessibilityValue("\(Eyebrow.said(status.text)). \(answer.text.isEmpty ? hint : answer.text)").accessibilityHint("Opens it for typing")
        .accessibilityAddTraits(.isButton)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10 * layout.unit) {
            HStack {
                line
                Spacer()
                Text(idea.isDemo ? "Changes stay in the demo" : "Return adds a line").font(layout.body(12)).foregroundStyle(.white.opacity(0.62))
            }
            Editor(
                text: answer.text, selecting: idea.typing?.selecting, looks: idea.typing?.looks ?? 0, placeholder: "Type your answer.",
                look: Styled.Look(size: 20 * layout.wordUnit, lineSpacing: 5 * layout.wordUnit, alignment: .left), label: question.text,
                isLive: { idea.typing?.question == index }, onChange: { idea.typed($0) }, onLeave: { idea.endTyping() }
            )
            .id(index)
            .padding(.horizontal, 16 * layout.unit).padding(.vertical, 10 * layout.unit)
            .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 14 * layout.unit))
            .overlay(RoundedRectangle(cornerRadius: 14 * layout.unit).strokeBorder(.white.opacity(0.24)))
        }
        .frame(width: min(layout.size.width * 0.8, 871 * layout.unit), height: 158 * layout.unit)
        .position(x: layout.middle, y: layout.bottom(627))
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 14 * layout.unit) {
            Group {
                if isTyping { side("Done", icon: "checkmark", isIconFirst: true) { idea.endTyping() } } else {
                    side(idea.isDemo ? "Transcript" : answer.text.isEmpty ? "Type" : "Edit", icon: idea.isDemo ? "text.alignleft" : "keyboard", isIconFirst: true) { idea.type(index) }
                        .disabled(!idea.canAnswer)
                }
            }
            main
            side(isLast ? (idea.round == nil ? "See it" : "Review") : "Next", icon: "arrow.right", isIconFirst: false) { idea.next() }
        }
        .overlay(alignment: .leading) {
            if index > 0 {
                Button { idea.previous() } label: {
                    Image(systemName: "arrow.left").frame(width: 46 * layout.unit, height: 46 * layout.unit).background(.white.opacity(0.1), in: Circle())
                }
                .buttonStyle(Plain()).accessibilityLabel("Previous question").offset(x: -60 * layout.unit)
            }
        }
        .overlay(alignment: .trailing) {
            // Only for a question with nothing in it, and never because of a silence.
            if idea.canAnswer, !answer.isAnswered, !answer.skipped, !isBusy, !idea.isDemo {
                Button { idea.skip() } label: { Text("Skip").padding(.horizontal, 14 * layout.unit).frame(height: 46 * layout.unit).contentShape(Capsule()) }
                    .buttonStyle(Plain()).foregroundStyle(.white.opacity(0.78)).help("Leave this question out of what’s sent").offset(x: 66 * layout.unit)
            }
        }
        .foregroundStyle(.white).font(layout.body(14, .semibold))
    }

    private var isLast: Bool { index + 1 >= idea.asked.questions.count }

    private func side(_ title: String, icon: String, isIconFirst: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9 * layout.unit) {
                if isIconFirst { Image(systemName: icon).accessibilityHidden(true) }
                Text(title)
                if !isIconFirst { Image(systemName: icon).accessibilityHidden(true) }
            }
            .padding(.horizontal, 11 * layout.unit).frame(minWidth: 119 * layout.unit, minHeight: 46 * layout.unit)
        }
        .buttonStyle(Capped(isMain: false))
    }

    /// The one that listens, or plays the demo.
    private var main: some View {
        let isOn = idea.isListening
        let (icon, name) = idea.isDemo
            ? (isOn ? ("pause.fill", "Pause the demo") : idea.isDemoLineDone ? ("arrow.counterclockwise", "Play this answer again") : ("play.fill", "Play the demo"))
            : (isOn ? ("stop.fill", "Stop listening") : ("mic.fill", "Dictate"))
        return Button { idea.toggleDictation() } label: {
            Image(systemName: icon).font(layout.body(24, .semibold)).foregroundStyle(Color.ink).contentTransition(.symbolEffect(.replace.offUp))
                .frame(width: 64 * layout.unit, height: 64 * layout.unit).background(Color(0xFFB184), in: Circle())
                .overlay(Circle().stroke(Color(0xFFB184).opacity(0.24), lineWidth: 6 * layout.unit))
                .shadow(color: Color(0xFF985E).opacity(0.19), radius: 14 * layout.unit)
        }
        .buttonStyle(Plain()).contentShape(.focusEffect, Circle()).padding(.horizontal, 9 * layout.unit).disabled(!idea.canAnswer)
        .accessibilityLabel(name).help(idea.isDemo ? name : isOn ? "Stop listening (Space)" : "Dictate on this Mac (Space)")
    }
}
