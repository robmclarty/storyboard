import StudioArt
import StudioCore
import SwiftUI

/// The land from overhead: an island for each answer, joined in the order they were asked.
struct MapScreen: View {
    let studio: Studio
    @Environment(\.layout) private var layout
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.isHeld) private var isHeld
    @State private var hovered: Marker?

    private var idea: Idea { studio.idea }
    private var fit: Fit { layout.fit(.map) }

    /// A pinned phrase on its island.
    private struct Marker: Equatable, Identifiable {
        let question: Int
        let phrase: Phrase
        let at: CGPoint
        var id: String { "\(question)-\(phrase.slot)" }
    }

    private var markers: [Marker] {
        idea.brief.answers.enumerated().flatMap { index, answer -> [Marker] in
            answer.phrases.compactMap { phrase in
                guard phrase != stoodFor(by: Role.allCases[index], answer) else { return nil }
                let place = MapPlaces.markers[index][index == Role.boundaries.rawValue ? phrase.slot % 3 : 2 - phrase.slot % 3]
                return Marker(question: index, phrase: phrase, at: fit.point(place.x, place.y))
            }
        }
    }

    /// The phrase an island's landmark stands for, so it needs no marker. The idea wears its first one's picture, a flag
    /// is what would be seen to happen, and a lock is every limit at once.
    private func stoodFor(by role: Role, _ answer: Answer) -> Phrase? {
        switch role {
        case .idea: answer.phrase(at: 0)
        case .success: answer.phrases.first { $0.kind == .outcome }
        case .boundaries: nil
        }
    }

    /// With big enough words the second island's label reaches up to where the title goes, and the islands matter more.
    private var hasTitle: Bool { studio.showsMapAsList || layout.top(123) + 30 * layout.titleUnit < fit.point(0, MapPlaces.landmarks[1].y).y - 99 * layout.unit }

    var body: some View {
        ZStack {
            MapRoute(fit, isInstant: reducesMotion || isHeld)
            Group {
                // It's always there to be heard.
                if hasTitle { Heading(idea.name, size: 46).foregroundStyle(Color.paper) } else { Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityLabel(idea.name).accessibilityAddTraits(.isHeader) }
            }
            .position(x: layout.middle, y: layout.top(123)).accessibilitySortPriority(Reading.title)
            if studio.showsMapAsList {
                MapList(studio: studio)
            } else {
                ForEach(Role.allCases, id: \.self) { landmark($0) }
                ForEach(markers) { dot($0) }
                if let marker = hovered ?? chosen { flag(marker) }
                words
            }
            listToggle.accessibilitySortPriority(Reading.extras - 1)
        }
        .animation(.spring(duration: 0.24, bounce: 0.15), value: idea.selection)
        .animation(.easeOut(duration: 0.2), value: studio.showsMapAsList)
    }

    private var chosen: Marker? { markers.first { $0.question == idea.selection?.question && $0.phrase.span == idea.selection?.span } }

    // MARK: Islands

    private func landmark(_ role: Role) -> some View {
        let answer = idea.brief.answers[role.rawValue], place = MapPlaces.landmarks[role.rawValue], at = fit.point(place.x, place.y)
        let isOpen = !answer.isAnswered
        return Button { isOpen ? idea.go(to: .capture(role.rawValue)) : idea.go(to: .scene(role)) } label: {
            ZStack {
                Circle().fill(Color.ink.opacity(0.35)).frame(width: 72 * layout.unit, height: 72 * layout.unit)
                Circle().fill(Color.ink).frame(width: 52 * layout.unit, height: 52 * layout.unit)
                    .overlay(Circle().stroke(Color.paper, style: StrokeStyle(lineWidth: 2.5 * layout.unit, dash: isOpen ? [4, 4] : [])))
                    .overlay {
                        Image(systemName: isOpen ? (answer.skipped ? "arrow.turn.down.right" : "questionmark") : icon(role, answer))
                            .font(layout.body(21, .bold)).foregroundStyle(Accent.light[role.rawValue])
                    }
            }
            // It stands on the landmark, however tall its words make it.
            .overlay {
                Color.clear.frame(width: 1, height: 1)
                    .overlay(alignment: .bottom) { label(role, answer).fixedSize().shadow(color: .black.opacity(0.23), radius: 5 * layout.unit, y: 3 * layout.unit) }
                    .offset(y: -24 * layout.unit)
            }
        }
        .buttonStyle(Plain()).contentShape(.focusEffect, Circle()).position(at)
        .accessibilityLabel("\(role.title). \(answer.skipped ? "Skipped" : isOpen ? "Not answered yet" : answer.text)")
        .accessibilityHint(isOpen ? "Opens the question" : "Opens its scene").accessibilitySortPriority(Reading.words + turn(of: role))
    }

    /// Island by island, each with its own phrases after it.
    private func turn(of role: Role, phrase slot: Int? = nil) -> Double { 0.9 - Double(role.rawValue) * 0.3 - (slot.map { Double($0 + 1) * 0.05 } ?? 0) }

    private func icon(_ role: Role, _ answer: Answer) -> String {
        switch role {
        case .idea: answer.phrase(at: 0)?.symbol ?? "lightbulb.fill"
        case .success: "flag.fill"
        case .boundaries: idea.stories[role.rawValue].barriers.isEmpty ? "lock.open.fill" : "lock.fill"
        }
    }

    private func label(_ role: Role, _ answer: Answer) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 9 * layout.unit) {
                Text(role.number).font(layout.mono(13, .bold)).foregroundStyle(Color.ink.opacity(0.68))
                if answer.isAnswered {
                    Text(role.title).font(layout.body(17, .semibold))
                } else {
                    // What it's waiting for, in the question's own words.
                    Text(idea.brief.questions[role.rawValue].text.typeset).font(layout.body(13, .medium)).multilineTextAlignment(.leading).lineLimit(3).frame(maxWidth: 206 * layout.unit, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(answer.skipped ? "Skipped" : "Answer").font(layout.body(13, .bold)).foregroundStyle(answer.skipped ? Color.ink.opacity(0.72) : Color.paper)
                        .padding(.horizontal, 10 * layout.unit).frame(height: 25 * layout.unit)
                        .background(answer.skipped ? Color.ink.opacity(0.1) : Color.ink, in: Capsule())
                }
            }
            .foregroundStyle(Color.ink).padding(.horizontal, (answer.isAnswered ? 18 : 14) * layout.unit).padding(.vertical, (answer.isAnswered ? 0 : 7) * layout.unit)
            .frame(minHeight: 41 * layout.unit).background(Color.paper, in: RoundedRectangle(cornerRadius: 20.5 * layout.unit))
            Rectangle().fill(.white).frame(width: 1.6 * layout.unit, height: 34 * layout.unit)
        }
    }

    // MARK: Markers

    private func dot(_ marker: Marker) -> some View {
        let isChosen = marker == chosen
        return Button { idea.select(marker.phrase.span, in: marker.question) } label: {
            Circle().fill(Color.ink).frame(width: 10 * layout.unit, height: 10 * layout.unit)
                .overlay(Circle().stroke(.white, lineWidth: 2 * layout.unit))
                .overlay { if isChosen { Circle().stroke(Color.apricot, lineWidth: 1.6 * layout.unit).frame(width: 20 * layout.unit, height: 20 * layout.unit) } }
                .scaleEffect(hovered == marker ? 1.35 : 1)
                // Big enough to hit.
                .frame(width: 34 * layout.unit, height: 34 * layout.unit).contentShape(Circle())
        }
        .buttonStyle(Plain()).contentShape(.focusEffect, Circle()).position(marker.at)
        .onHover { isOver in hovered = isOver && !isHeld ? marker : hovered == marker ? nil : hovered }
        .animation(.spring(duration: 0.2, bounce: 0.35), value: hovered)
        .accessibilityLabel("\(marker.phrase.label), from \(Role.allCases[marker.question].title)").accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityHint("Shows the sentence it came from").accessibilitySortPriority(Reading.words + turn(of: Role.allCases[marker.question], phrase: marker.phrase.slot))
    }

    /// The marker's words, on whichever side of it has room.
    private func flag(_ marker: Marker) -> some View {
        let isLeft = marker.at.x > layout.size.width - 230 * layout.unit
        return HStack(spacing: 8 * layout.unit) {
            PinSymbol(phrase: marker.phrase)
            Text(marker.phrase.label.capitalizedFirst).lineLimit(1)
        }
        .font(layout.body(14, .semibold)).foregroundStyle(.white).padding(.horizontal, 15 * layout.unit).frame(height: 35 * layout.unit)
        .background(Color.ink, in: Capsule()).overlay(Capsule().strokeBorder(Color.apricot, lineWidth: 1.5 * layout.unit)).fixedSize()
        .frame(width: 0, alignment: isLeft ? .trailing : .leading)
        .position(x: marker.at.x + (isLeft ? -19 : 19) * layout.unit, y: marker.at.y - 5 * layout.unit)
        .allowsHitTesting(false).accessibilityHidden(true).transition(.opacity)
    }

    // MARK: Words

    @ViewBuilder private var words: some View {
        let selected = hovered.map { ($0.question, $0.phrase.span) } ?? idea.selection.map { ($0.question, $0.span) }
        Group {
            if let (question, span) = selected {
                let answer = idea.brief.answers[question], sentence = Sentences.around(span, in: answer.text)
                VStack(spacing: 13 * layout.unit) {
                    Eyebrow("\(Role.allCases[question].title)    /    Your words").foregroundStyle(Color.apricot)
                    Text(quoted(sentence, answer, question)).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.5).foregroundStyle(.white)
                        .frame(maxWidth: layout.textWidth).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            } else {
                Text(idea.brief.hasContent ? "Select an island to open its scene." : "Your answers will turn up here as islands.")
                    .font(layout.serif(26)).foregroundStyle(.white.opacity(0.85))
            }
        }
        .position(x: layout.middle, y: layout.bottom(669)).accessibilitySortPriority(Reading.words)
        HStack(spacing: 14 * layout.unit) {
            Act(idea.canCorrect ? "Edit answer" : "Open scene", icon: idea.canCorrect ? "pencil" : "photo") {
                let (question, span) = selected ?? (0, Span(0, 0))
                if idea.canCorrect { idea.type(question, selecting: span.length > 0 ? span : nil) } else { idea.go(to: .scene(Role.allCases[question])) }
            }
            Act("Play brief", icon: "play.fill", isMain: true) { idea.go(to: .scene(.idea)) }
        }
        .position(x: layout.middle, y: layout.bottom(757)).accessibilitySortPriority(Reading.actions)
    }

    /// The sentence a phrase was said in, with the answer's phrases coloured as they are everywhere else.
    private func quoted(_ sentence: String, _ answer: Answer, _ question: Int) -> AttributedString {
        let size = sentence.count > 110 ? 22.0 : sentence.count > 58 ? 28 : 36
        guard let range = answer.text.range(of: sentence) else { return AttributedString("“\(sentence)”") }
        let start = answer.text.span(range).start
        let inside = answer.phrases.highlights.filter { $0.span.start >= start && $0.span.end <= start + sentence.utf16.count }
        var mark = AttributedString("“"), close = AttributedString("”")
        mark.font = layout.serif(size)
        close.font = layout.serif(size)
        return mark + Styled.words(sentence, highlights: inside, font: layout.serif(size), dropped: start) + close
    }

    private var listToggle: some View {
        Button { studio.showsMapAsList.toggle() } label: {
            Label(studio.showsMapAsList ? "Show map" : "Show as list", systemImage: studio.showsMapAsList ? "map" : "list.bullet").labelStyle(.iconOnly)
                .font(layout.body(14, .semibold)).foregroundStyle(.white).frame(width: 38 * layout.unit, height: 35 * layout.unit)
                .background(.white.opacity(0.08), in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.17)))
        }
        .buttonStyle(Plain()).contentShape(.focusEffect, Capsule()).help(studio.showsMapAsList ? "Show the map" : "Show the same answers as a list")
        .opacity(isHeld ? 0 : 1)
        .position(x: layout.size.width - 47 * layout.unit, y: layout.top(90))
    }
}

/// The map's answers in order, for anyone who'd rather read than look around. It does everything the map does.
struct MapList: View {
    let studio: Studio
    @Environment(\.layout) private var layout
    private var idea: Idea { studio.idea }

    var body: some View {
        let room = layout.bottom(720) - layout.top(165)
        Sheet {
            Fading(maxHeight: room) {
                VStack(alignment: .leading, spacing: 22 * layout.unit) {
                    ForEach(Role.allCases, id: \.self) { row($0) }
                }
                .padding(27 * layout.unit)
            }
        }
        .frame(width: layout.cardWidth, height: room)
        .position(x: layout.middle, y: (layout.bottom(720) + layout.top(165)) / 2).accessibilitySortPriority(Reading.words)
        HStack(spacing: 14 * layout.unit) {
            Act("Show map", icon: "map") { studio.showsMapAsList = false }
            Act("Play brief", icon: "play.fill", isMain: true) { idea.go(to: .scene(.idea)) }
        }
        .position(x: layout.middle, y: layout.bottom(769)).accessibilitySortPriority(Reading.actions)
    }

    private func row(_ role: Role) -> some View {
        let index = role.rawValue, answer = idea.brief.answers[index]
        return VStack(alignment: .leading, spacing: 9 * layout.unit) {
            Eyebrow("\(role.number)   \(role.title)").foregroundStyle(Accent.light[index])
            Text(idea.brief.questions[index].text.typeset).font(layout.words(14)).foregroundStyle(.white.opacity(0.74))
            Text(answer.isAnswered ? Styled.words(answer.text, highlights: answer.phrases.highlights, font: layout.words(18)) : AttributedString(answer.skipped ? "Skipped" : "Not answered yet"))
                .font(layout.words(18)).lineSpacing(4 * layout.wordUnit).textSelection(.enabled).foregroundStyle(.white.opacity(answer.isAnswered ? 1 : 0.74))
            HStack(spacing: 9 * layout.unit) {
                if answer.isAnswered { small("Open scene", icon: Image(systemName: "photo")) { idea.go(to: .scene(role)) } }
                if idea.canCorrect { small(answer.isAnswered ? "Edit answer" : "Answer", icon: Image(systemName: "pencil")) { answer.isAnswered ? idea.type(index) : idea.go(to: .capture(index)) } }
                ForEach(answer.phrases) { phrase in
                    small(phrase.label.capitalizedFirst, icon: PinSymbol(phrase: phrase)) {
                        idea.select(phrase.span, in: index)
                        if idea.canCorrect { idea.type(index, selecting: phrase.span) } else { idea.go(to: .scene(role)) }
                    }
                    .help("Show where you said it")
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(role.title)
    }

    private func small(_ title: String, icon: some View, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7 * layout.unit) {
                icon.accessibilityHidden(true)
                Text(title).lineLimit(1)
            }
            .font(layout.body(13, .semibold)).padding(.horizontal, 12 * layout.unit).frame(height: 31 * layout.unit)
        }
        .buttonStyle(Capped(isMain: false))
    }
}
