import StudioArt
import StudioCore
import SwiftUI

extension String {
    /// The same words with the apostrophes and quotation marks a printed page would have. Only for show: what's sent keeps its own.
    var typeset: String {
        var set = "", last: Character?
        for character in self {
            let opens = last.map { $0.isWhitespace || "([{“‘—–".contains($0) } ?? true
            set.append(character == "'" ? (opens ? "‘" : "’") : character == "\"" ? (opens ? "“" : "”") : character)
            last = character
        }
        return set
    }
}

/// Small capitals over a title.
struct Eyebrow: View {
    let text: String
    var size = 12.0
    var tracking = 2.1
    @Environment(\.layout) private var layout

    init(_ text: String, size: Double = 12, tracking: Double = 2.1) {
        self.text = text
        self.size = size
        self.tracking = tracking
    }

    var body: some View {
        Text(text.uppercased()).tracking(tracking * layout.unit).font(layout.body(size, .bold)).accessibilityLabel(Self.said(text))
    }

    /// Read as words with a pause between them, not as letters spelled out and slashes.
    static func said(_ text: String) -> String {
        text.components(separatedBy: CharacterSet(charactersIn: "/·")).map { $0.split(separator: " ").joined(separator: " ") }.joined(separator: ", ")
    }
}

/// A screen's one big line, in the serif.
struct Heading: View {
    let text: String
    var size: Double
    @Environment(\.layout) private var layout

    /// A long line, such as a whole question, is set smaller so it still reads as a title.
    init(_ text: String, size: Double = 54) {
        self.text = text
        self.size = text.count > 74 ? size * 0.56 : text.count > 36 ? size * 0.74 : size
    }

    var body: some View {
        Text(text).font(layout.title(size)).tracking(-1.6 * layout.titleUnit * min(size / 54, 1)).lineSpacing(-2 * layout.titleUnit)
            .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.6)
            .frame(maxWidth: min(960 * layout.unit, layout.size.width - 64)).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A pin's symbol. What's forbidden is struck out, as it is in the last scene.
struct PinSymbol: View {
    let phrase: Phrase

    var body: some View {
        let symbol = Image(systemName: phrase.symbol)
        if phrase.kind == .limit, Vocabulary.needsStroke(phrase.symbol) {
            // A gap on each side of the stroke, as in the symbols that come with one.
            symbol.overlay { Slash(width: 0.24).blendMode(.destinationOut) }.compositingGroup().overlay { Slash(width: 0.085) }
        } else {
            symbol
        }
    }
}

/// A stroke from the top left to the bottom right, as wide as `width` of what it crosses.
private struct Slash: Shape {
    let width: Double

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height), reach = side * 0.43
        let line = Path { path in
            path.move(to: CGPoint(x: rect.midX - reach, y: rect.midY - reach))
            path.addLine(to: CGPoint(x: rect.midX + reach, y: rect.midY + reach))
        }
        return line.strokedPath(StrokeStyle(lineWidth: side * width, lineCap: .round))
    }
}

/// Keeps a title readable where there's more than sky behind it. At the drawn size there never is.
struct Legible: ViewModifier {
    let isOnDark: Bool
    @Environment(\.layout) private var layout

    func body(content: Content) -> some View {
        let halo = isOnDark ? Color.deep : Color.paper
        return content.shadow(color: halo.opacity(layout.isCrowded ? 0.75 : 0), radius: 9 * layout.unit).shadow(color: halo.opacity(layout.isCrowded ? 0.6 : 0), radius: 3 * layout.unit)
    }
}

/// An action: apricot for the one that goes on, and quiet for the rest.
struct Act: View {
    let title: String
    let icon: String
    var isMain = false
    let action: () -> Void

    init(_ title: String, icon: String, isMain: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.isMain = isMain
        self.action = action
    }

    var body: some View {
        Button(action: action) { ActLabel(title: title, icon: icon, isMain: isMain) }.buttonStyle(Capped(isMain: isMain))
    }
}

struct ActLabel: View {
    let title: String
    let icon: String
    let isMain: Bool
    @Environment(\.layout) private var layout

    var body: some View {
        HStack(spacing: 10 * layout.unit) {
            if !isMain { Image(systemName: icon).accessibilityHidden(true) }
            Text(title).lineLimit(1)
            if isMain { Image(systemName: icon).accessibilityHidden(true) }
        }
        .font(layout.body(15, .semibold)).padding(.horizontal, 21 * layout.unit).frame(height: 46 * layout.unit)
        .foregroundStyle(isMain ? Color.ink : .white)
    }
}

/// A capsule that lifts under the pointer and gives under a press.
struct Capped: ButtonStyle {
    let isMain: Bool

    func makeBody(configuration: Configuration) -> some View {
        Pressable(isPressed: configuration.isPressed) { isHovered in
            configuration.label.background {
                Capsule().fill(isMain ? Color.apricot : .white.opacity(isHovered ? 0.18 : 0.11)).brightness(isMain && isHovered ? 0.04 : 0)
            }
        }
        .contentShape(Capsule()).contentShape(.focusEffect, Capsule())
    }
}

/// Anything else that can be pressed, without a shape of its own.
struct Plain: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Pressable(isPressed: configuration.isPressed) { isHovered in configuration.label.brightness(isHovered ? 0.05 : 0) }
    }
}

struct Pressable<Content: View>: View {
    let isPressed: Bool
    @ViewBuilder let content: (Bool) -> Content
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isHeld) private var isHeld
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        content(isHovered && isEnabled)
            .scaleEffect(isPressed && !reducesMotion ? 0.965 : 1).opacity(isEnabled ? (isPressed ? 0.85 : 1) : 0.42)
            .animation(.spring(duration: 0.18, bounce: 0.3), value: isPressed).animation(.easeOut(duration: 0.12), value: isHovered)
            .onHover { isHovered = $0 && !isHeld }
    }
}

/// A dark reading surface over a scene.
struct Sheet<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.layout) private var layout

    var body: some View {
        content.foregroundStyle(.white)
            .background(Color(0x0B1929).opacity(0.95), in: RoundedRectangle(cornerRadius: 20 * layout.unit))
            .overlay(RoundedRectangle(cornerRadius: 20 * layout.unit).strokeBorder(.white.opacity(0.22)))
            .shadow(color: .black.opacity(0.25), radius: 22 * layout.unit, y: 9 * layout.unit)
    }
}

/// What the planner is doing, for how long, and a way to stop it. It claims no more than the planner has said.
struct WorkLine: View {
    let work: Idea.Work
    let stop: () -> Void
    @Environment(\.layout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var isShowingSteps = false

    /// The planner's own words. A longer note, such as its working brief, is kept for the list.
    private var now: String { work.steps.last { !$0.contains("\n") && $0.count < 90 } ?? work.steps.first ?? "Working…" }

    var body: some View {
        HStack(spacing: 14 * layout.unit) {
            Button { isShowingSteps.toggle() } label: {
                HStack(spacing: 12 * layout.unit) {
                    Turning(isStill: reducesMotion).frame(width: 18 * layout.unit, height: 18 * layout.unit)
                    Text(now).font(layout.body(15, .semibold)).contentTransition(.opacity).lineLimit(1)
                    TimelineView(.periodic(from: work.began, by: 1)) { tick in
                        let took = Duration.seconds(max(0, tick.date.timeIntervalSince(work.began)).rounded(.down))
                        Text(took.formatted(.time(pattern: .minuteSecond))).font(layout.mono(13)).foregroundStyle(.white.opacity(0.7))
                            .accessibilityLabel("\(took.formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))) so far")
                    }
                }
                .padding(.horizontal, 18 * layout.unit).frame(height: 46 * layout.unit).background(.white.opacity(0.09), in: Capsule())
            }
            .buttonStyle(Plain()).help("What the planner has said so far")
            .popover(isPresented: $isShowingSteps, arrowEdge: .top) { WorkSteps(steps: work.steps) }
            Act("Stop", icon: "stop.fill", action: stop)
        }
        .foregroundStyle(.white).animation(.easeOut(duration: 0.2), value: now)
    }
}

private struct WorkSteps: View {
    let steps: [String]
    @Environment(\.layout) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(steps.indices, id: \.self) { index in
                    Text(steps[index]).font(.system(size: 12 * layout.wordUnit, design: steps[index].contains("\n") ? .monospaced : .default)).textSelection(.enabled)
                        .foregroundStyle(index == steps.count - 1 ? .primary : .secondary)
                }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 420 * layout.unit, height: 260 * layout.unit)
    }
}

/// A turning arc, for work whose length nobody knows.
struct Turning: View {
    let isStill: Bool
    @State private var isTurning = false

    var body: some View {
        Circle().trim(from: 0, to: 0.72).stroke(Color.apricot, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            .rotationEffect(.degrees(isTurning ? 360 : 0))
            .animation(isStill ? nil : .linear(duration: 1.1).repeatForever(autoreverses: false), value: isTurning)
            .onAppear { isTurning = true }.accessibilityHidden(true)
    }
}

/// What went wrong and what can be done about it.
struct ProblemBar: View {
    let problem: Idea.Problem
    let studio: Studio
    @Environment(\.layout) private var layout

    var body: some View {
        HStack(alignment: .center, spacing: 12 * layout.unit) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.apricot).accessibilityHidden(true)
            ScrollView { Text(problem.text).font(layout.words(14)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                .scrollBounceBehavior(.basedOnSize).frame(maxHeight: 66 * layout.unit).fixedSize(horizontal: false, vertical: true)
            switch problem.remedy {
            case .none: EmptyView()
            case .microphone: small("Open System Settings") { studio.openMicrophoneSettings() }
            case .models: small("Model settings") { studio.openSettings() }
            case .copyUnsent: small("Copy what wasn’t sent") { studio.copyUnsent() }
            }
            Button { studio.idea.dismissProblem() } label: { Image(systemName: "xmark").font(layout.body(12, .bold)).frame(width: 24 * layout.unit, height: 24 * layout.unit) }
                .buttonStyle(Plain()).accessibilityLabel("Dismiss")
        }
        .foregroundStyle(.white).padding(.horizontal, 16 * layout.unit).padding(.vertical, 10 * layout.unit)
        .frame(maxWidth: min(720 * layout.unit, layout.size.width - 48))
        .background(Color(0x1B2B3B).opacity(0.97), in: RoundedRectangle(cornerRadius: 14 * layout.unit))
        .overlay(RoundedRectangle(cornerRadius: 14 * layout.unit).strokeBorder(Color.apricot.opacity(0.45)))
        .accessibilityElement(children: .contain)
    }

    private func small(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).font(layout.body(13, .semibold)).padding(.horizontal, 12 * layout.unit).frame(height: 30 * layout.unit).fixedSize() }.buttonStyle(Capped(isMain: false))
    }
}
