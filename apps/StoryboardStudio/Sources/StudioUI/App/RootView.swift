import StudioArt
import StudioCore
import StudioVoice
import SwiftUI

/// The window: one land behind everything, what happens in it, and the screen in front.
struct RootView: View {
    let studio: Studio
    /// Where the window's own buttons end, so nothing goes under them.
    var inset = 0.0
    /// Set for screenshots.
    var still: Still?
    /// Where the plan was last read, for the finish to fold.
    @State private var sheet: CGRect?
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion

    /// Everything a screenshot holds in place of the clock.
    struct Still: Equatable {
        var time = 3.7
        var wind = Wind.still
    }

    private var idea: Idea { studio.idea }
    private var reducesMotion: Bool { systemReducesMotion || studio.reducesMotion }

    var body: some View {
        GeometryReader { window in
            let layout = Layout(window.size, textScale: studio.textScale)
            ZStack {
                WorldView(scenery(layout), log: studio.frames) { [idea] in (idea.loudness.level, idea.loudness.arrived) }
                props(layout)
                screen
                VStack(spacing: 0) {
                    Header(studio: studio, isDark: pose.isDark, inset: inset)
                    Spacer()
                }
                floating(layout)
            }
            .frame(width: window.size.width, height: window.size.height)
            .environment(\.layout, layout).environment(\.isHeld, still != nil)
        }
        .coordinateSpace(.named(Layout.window))
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .transaction { if reducesMotion { $0.animation = $0.animation == nil ? nil : .easeOut(duration: 0.12) } }
    }

    // MARK: The land

    private var pose: Pose {
        switch idea.place {
        case .capture: .capture
        case .map: .map
        case .scene(let role): Pose(role)
        case .handoff: .boundaries
        case .plan: isWritten ? .capture : .success
        }
    }

    private var isWritten: Bool { if case .written = idea.standing { idea.place == .plan } else { false } }

    private func scenery(_ layout: Layout) -> Scenery {
        var scenery = Scenery(
            pose: pose, setting: idea.stories[0].setting, islands: idea.brief.answers.map { $0.isAnswered ? .answered : $0.skipped ? .skipped : .waiting },
            horizons: layout.horizons, reducesMotion: reducesMotion, heldTime: still?.time
        )
        if case .capture(let index) = idea.place, idea.round == nil {
            scenery.posts = idea.brief.answers[index].phrases.compactMap { phrase in
                let place = layout.pin(phrase.slot, under: studio.questionEnd)
                return place.hasPost ? Post(slot: phrase.slot, tint: phrase.tint, x: place.x, top: place.top, foot: place.foot) : nil
            }
        }
        if case .capture = idea.place, idea.typing == nil, idea.problem == nil {
            scenery.trace = Bars(layout.trace)
        } else if idea.correcting != nil, let rect = studio.correctionTrace {
            scenery.trace = Bars(rect, kept: idea.isListening ? nil : 0.51)
        }
        scenery.isStirring = isStirring
        scenery.wind = still?.wind ?? (isWritten ? .steady(0.48) : idea.isListening ? .voice : .still)
        return scenery
    }

    /// The small things drift while a scene is being read, and otherwise it's still.
    private var isStirring: Bool { idea.isReading }

    // MARK: What happens in it

    @ViewBuilder private func props(_ layout: Layout) -> some View {
        let isInstant = reducesMotion || still != nil
        if let story = shown {
            SceneProps(story, size: layout.size, horizon: layout.horizons[Pose(story.role).rawValue], origin: origin(layout), isStill: isInstant, isSpeaking: idea.isReading)
                .transition(.opacity.animation(isInstant ? nil : .easeOut(duration: 0.18)))
        }
        if isWritten { PaperPlane(layout.fit(.capture), from: sheet, isInstant: isInstant) }
    }

    /// Whose scene the props belong to. The planner's review happens over the evening valley, which stays.
    private var shown: Story? {
        switch idea.place {
        case .scene(let role): idea.stories[role.rawValue]
        case .plan where !isWritten: idea.stories[Role.success.rawValue]
        default: nil
        }
    }

    /// The first pin, which leaves the transcript for the first scene.
    private func origin(_ layout: Layout) -> CGPoint? {
        guard case .capture = idea.cameFrom, let slot = idea.brief.answers[0].phrases.first?.slot else { return nil }
        let place = layout.pin(slot, under: 0)
        return CGPoint(x: place.x, y: place.foot)
    }

    // MARK: Screens

    @ViewBuilder private var screen: some View {
        Group {
            switch idea.place {
            case .capture(let index): CaptureScreen(studio: studio, index: min(index, idea.asked.questions.count - 1)).transition(.opacity)
            case .map: MapScreen(studio: studio).transition(.opacity)
            case .scene(let role): SceneScreen(studio: studio, role: role).transition(.opacity)
            case .handoff: HandoffScreen(studio: studio).transition(.opacity)
            case .plan:
                if case .written(let path, let snippet) = idea.standing {
                    FinishScreen(studio: studio, path: path, snippet: snippet).transition(.opacity)
                } else {
                    PlanScreen(studio: studio) { sheet = $0 }.transition(.opacity)
                }
            }
        }
        .animation(.easeOut(duration: 0.24), value: idea.place)
        .animation(.easeOut(duration: 0.24), value: isWritten)
        .id(ObjectIdentifier(idea))
        .onChange(of: ObjectIdentifier(idea)) { sheet = nil }
    }

    // MARK: Over it all

    @ViewBuilder private func floating(_ layout: Layout) -> some View {
        ZStack {
            if let notice = idea.notice, still == nil {
                NoticeBar(notice: notice, idea: idea).id(notice.id).position(x: layout.middle, y: layout.top(92)).transition(.opacity)
            }
            if let problem = idea.problem, showsProblemOnTop {
                ProblemBar(problem: problem, studio: studio).position(x: layout.middle, y: layout.top(112)).transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: idea.notice).animation(.easeOut(duration: 0.18), value: idea.problem)
    }

    /// The other screens have a place of their own for it.
    private var showsProblemOnTop: Bool {
        switch idea.place {
        case .map: true
        case .scene: idea.correcting == nil
        default: isWritten
        }
    }
}

/// What just happened, for a while, with a way to take it back.
private struct NoticeBar: View {
    let notice: Idea.Notice
    let idea: Idea
    @Environment(\.layout) private var layout
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 14 * layout.unit) {
            Text(notice.text).font(layout.body(14, .medium)).lineLimit(1).truncationMode(.middle)
            if notice.canUndo, idea.canUndo {
                Button { idea.undo() } label: { Text("Undo").font(layout.body(14, .bold)).foregroundStyle(Color.apricot).padding(.horizontal, 6 * layout.unit).frame(height: 34 * layout.unit).contentShape(Rectangle()) }
                    .buttonStyle(Plain()).help("Undo (⌘Z)")
            }
        }
        .foregroundStyle(.white).padding(.horizontal, 18 * layout.unit).frame(minHeight: 36 * layout.unit).frame(maxWidth: 620 * layout.unit).fixedSize(horizontal: true, vertical: true)
        .background(Color(0x14263A).opacity(0.96), in: Capsule()).overlay(Capsule().strokeBorder(.white.opacity(0.2)))
        .shadow(color: .black.opacity(0.22), radius: 12 * layout.unit, y: 5 * layout.unit)
        .onHover { isHovered = $0 }
        // It waits while someone is reading it.
        .task(id: isHovered) {
            guard !isHovered else { return }
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { idea.dismissNotice(notice.id) }
        }
    }
}
