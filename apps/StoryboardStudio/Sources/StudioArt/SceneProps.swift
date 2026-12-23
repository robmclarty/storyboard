import StudioCore
import SwiftUI

/// What happens in a scene, over the land: who's there, the way they go, and what they leave behind.
///
/// Each part draws itself in once and then holds still.
public struct SceneProps: View {
    let story: Story
    let size: CGSize
    let horizon: Double
    /// Where the first pin was on the capture screen. The marker flies in from there.
    let origin: CGPoint?
    let isStill: Bool
    /// Whether the scene is being read aloud, which the marker shows.
    let isSpeaking: Bool

    @State private var hasArrived = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    public init(_ story: Story, size: CGSize, horizon: Double, origin: CGPoint? = nil, isStill: Bool = false, isSpeaking: Bool = false) {
        self.story = story
        self.size = size
        self.horizon = horizon
        self.origin = origin
        self.isStill = isStill
        self.isSpeaking = isSpeaking
    }

    private var isInstant: Bool { isStill || reducesMotion }

    public var body: some View {
        let fit = Fit(Pose(story.role), in: size, horizon: horizon)
        ZStack {
            Group {
                switch story.role {
                case .idea: Trail(figure: story.figure.drawn, fit: fit, isInstant: isInstant)
                case .success where story.setting == .trail: Route(figure: story.figure.drawn, fit: fit, isInstant: isInstant)
                case .success: Change(figure: story.figure.drawn, symbol: symbol, fit: fit, isInstant: isInstant)
                case .boundaries: Color.clear
                }
            }
            .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(isInstant ? nil : .easeOut(duration: 0.16))))
            beacon(fit)
            if story.role == .boundaries {
                Shield(barriers: story.barriers, isAnswered: story.isAnswered, scale: fit.scale, isInstant: isInstant)
                    .position(fit.point(600, 340))
                    .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(isInstant ? nil : .easeOut(duration: 0.16))))
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !isInstant else { return hasArrived = true }
            withAnimation(.spring(duration: 0.55, bounce: 0.12)) { hasArrived = true }
        }
    }

    /// What the marker holds. An idea that names nothing there's a picture for is still their words.
    private var symbol: String { story.object?.symbol ?? "quote.opening" }

    /// The marker is one thing all the way through: it lands in the first scene, waits across the valley in the second,
    /// and goes dark in the third. At the end of a trail it's too far off to see into.
    private func beacon(_ fit: Fit) -> some View {
        let isDistant = story.setting == .trail
        let places: [(x: Double, y: Double, radius: Double, icon: Double, strength: Double)] = [(741, 306, 25, 1, 1), (Change.after.x, Change.after.y, isDistant ? 14 : 25, isDistant ? 0 : 1, 1), (807, 330, 9, 0, 0)]
        let place = places[story.role.rawValue], away = !hasArrived && !isInstant
        let at = away ? (origin ?? fit.point(place.x, place.y + 26)) : fit.point(place.x, place.y)
        return Beacon(
            x: at.x, y: at.y, radius: (away ? 9 : place.radius) * fit.scale, icon: away ? 0 : place.icon, strength: away ? (origin == nil ? 0 : 1) : place.strength,
            dusk: story.role == .idea ? 0 : 1, symbol: symbol, isSpeaking: isSpeaking && !isInstant && story.role != .boundaries
        )
        .animation(isInstant ? nil : .spring(duration: 0.45, bounce: 0.08), value: story.role)
    }
}

extension Story.Figure {
    var drawn: GraphicsContext.Figure? {
        switch self {
        case .hiker: .hiker
        case .person: .person
        case .none: nil
        }
    }
}

/// The glowing point the idea is about, with its object inside when that has room.
private struct Beacon: View, Animatable {
    var x: Double, y: Double, radius: Double, icon: Double, strength: Double, dusk: Double
    let symbol: String
    let isSpeaking: Bool

    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>>> {
        get { .init(.init(x, y), .init(.init(radius, icon), .init(strength, dusk))) }
        set {
            (x, y) = (newValue.first.first, newValue.first.second)
            (radius, icon) = (newValue.second.first.first, newValue.second.first.second)
            (strength, dusk) = (newValue.second.second.first, newValue.second.second.second)
        }
    }

    var body: some View {
        let reach = radius * 2.75 + 2
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            context.ripple(at: center, radius: radius, color: Color(0xFFF7D9).mix(with: Color(0xFFE9BA), by: dusk, in: .device))
        }
        .frame(width: reach * 2, height: reach * 2)
        .overlay {
            if isSpeaking { Pulse(radius: radius) }
        }
        .overlay {
            Image(systemName: symbol).font(.system(size: radius * 0.76, weight: .bold)).foregroundStyle(Color.ink).opacity(icon)
        }
        .position(x: x, y: y)
        .opacity(strength)
    }
}

/// Rings that keep leaving the marker while its scene is read aloud.
private struct Pulse: View {
    let radius: Double
    @State private var isOut = false

    var body: some View {
        ZStack {
            ForEach(0..<2, id: \.self) { ring in
                Circle().stroke(Color.paper, lineWidth: 1.5)
                    .frame(width: radius * 2, height: radius * 2)
                    .scaleEffect(isOut ? 3.4 : 1).opacity(isOut ? 0 : 0.8)
                    .animation(.easeOut(duration: 1.9).repeatForever(autoreverses: false).delay(Double(ring) * 0.95), value: isOut)
            }
        }
        .onAppear { isOut = true }
    }
}

/// Runs a drawing from nothing to done once, when it appears.
private struct Drawn<Content: View>: View, Animatable {
    var progress: Double
    @ViewBuilder let content: (Double) -> Content

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View { content(progress) }
}

private struct DrawIn<Content: View>: View {
    let isInstant: Bool
    let duration: Double
    var delay = 0.0
    @ViewBuilder let content: (Double) -> Content
    @State private var isDone = false

    var body: some View {
        Drawn(progress: isDone || isInstant ? 1 : 0, content: content)
            .onAppear { withAnimation(isInstant ? nil : .easeInOut(duration: duration).delay(delay)) { isDone = true } }
    }
}

/// The first scene: someone on the ledge, and a dotted line to what they leave across the valley.
private struct Trail: View {
    let figure: GraphicsContext.Figure?
    let fit: Fit
    let isInstant: Bool

    var body: some View {
        DrawIn(isInstant: isInstant, duration: 0.85, delay: 0.2) { progress in
            Canvas { context, _ in
                let foot = fit.left(318, WorldGeometry.ledge(at: 318) + 4)
                // Without anyone there, the line starts at the ledge itself.
                let hand = switch figure {
                case .hiker: fit.left(358, 358)
                case .person: fit.left(366, 326)
                case nil: fit.left(376, WorldGeometry.ledge(at: 376) - 8)
                }
                var line = Path()
                line.move(to: hand)
                line.addCurve(to: fit.point(737, 307), control1: fit.point(488, 236), control2: fit.point(568, 449))
                context.stroke(line.trimmedPath(from: 0, to: progress), with: .color(.white.opacity(0.88)), style: StrokeStyle(lineWidth: 2.4 * fit.scale, lineCap: .round, dash: [1 * fit.scale, 8 * fit.scale]))
                if let figure {
                    context.opacity = min(progress * 5, 1)
                    context.figure(figure, foot: foot, scale: 1.28 * fit.scale)
                }
            }
        }
    }
}

/// The second scene: one line back to the marker, past the points on the way.
private struct Route: View {
    let figure: GraphicsContext.Figure?
    let fit: Fit
    let isInstant: Bool

    var body: some View {
        DrawIn(isInstant: isInstant, duration: 1.15, delay: 0.12) { progress in
            Canvas { context, size in
                context.translateBy(x: fit.origin.x, y: fit.origin.y)
                context.scaleBy(x: fit.scale, y: fit.scale)
                var route = Path()
                route.move(to: CGPoint(x: 520, y: 563))
                route.addCurve(to: CGPoint(x: 688, y: 436), control1: CGPoint(x: 396, y: 456), control2: CGPoint(x: 891, y: 512))
                route.addCurve(to: CGPoint(x: 516, y: 351), control1: CGPoint(x: 569, y: 408), control2: CGPoint(x: 374, y: 395))
                route.addCurve(to: CGPoint(x: 807, y: 288), control1: CGPoint(x: 590, y: 319), control2: CGPoint(x: 794, y: 373))
                let walked = route.trimmedPath(from: 0, to: progress)
                for width in [34.0, 16, 7, 3] {
                    context.stroke(walked, with: .color(Color(0xFFDF99).opacity(width == 3 ? 1 : 1 / width)), style: StrokeStyle(lineWidth: width, lineCap: .round))
                }
                for (x, y, radius, passed) in [(516.0, 351.0, 10.0, 0.66), (688, 436, 8, 0.36)] {
                    let shown = min(max((progress - passed) * 8, 0), 1)
                    if shown > 0 { context.ripple(at: CGPoint(x: x, y: y), radius: radius * shown, color: Color(0xFFE9BA)) }
                }
                if let figure {
                    var walker = context
                    walker.opacity = min(progress * 5, 1)
                    walker.figure(figure, foot: CGPoint(x: 578, y: 500), scale: 0.56)
                }
                // The way starts in the ink, so it's drawn into it too.
                context.blendMode = .sourceAtop
                context.fill(
                    Path(CGRect(x: -2000, y: 459, width: 6000, height: 500)),
                    with: .linearGradient(Gradient(colors: [Color.deep.opacity(0), .deep]), startPoint: CGPoint(x: 0, y: 459), endPoint: CGPoint(x: 0, y: 552))
                )
            }
        }
    }
}

/// The second scene when there's no trail to walk: the same thing as it is now, and lit up across the valley once it works.
private struct Change: View {
    let figure: GraphicsContext.Figure?
    let symbol: String
    let fit: Fit
    let isInstant: Bool

    static let before = CGPoint(x: 521, y: 333), after = CGPoint(x: 807, y: 288)
    private static let radius = 19.0

    var body: some View {
        DrawIn(isInstant: isInstant, duration: 1.05, delay: 0.12) { progress in
            ZStack {
                Canvas { context, _ in
                    context.translateBy(x: fit.origin.x, y: fit.origin.y)
                    context.scaleBy(x: fit.scale, y: fit.scale)
                    let shown = min(progress * 5, 1)
                    if let figure {
                        var standing = context
                        standing.opacity = shown
                        standing.figure(figure, foot: CGPoint(x: 462, y: 412), scale: 0.86)
                    }
                    // Not lit yet, and it says so in outline.
                    context.fill(Path(circle: Self.before, Self.radius), with: .color(Color.deep.opacity(0.42 * shown)))
                    context.stroke(Path(circle: Self.before, Self.radius), with: .color(Color.paper.opacity(0.86 * shown)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [1, 5]))
                    var arc = Path()
                    arc.move(to: CGPoint(x: Self.before.x + Self.radius + 9, y: Self.before.y - 9))
                    arc.addCurve(to: CGPoint(x: Self.after.x - 40, y: Self.after.y - 4), control1: CGPoint(x: 604, y: 268), control2: CGPoint(x: 704, y: 258))
                    let way = arc.trimmedPath(from: 0, to: progress)
                    for width in [13.0, 6] { context.stroke(way, with: .color(Color(0xFFDF99).opacity(0.9 / width)), style: StrokeStyle(lineWidth: width, lineCap: .round)) }
                    context.stroke(way, with: .color(.white.opacity(0.92)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, dash: [1, 8]))
                }
                Image(systemName: symbol).font(.system(size: 14.5 * fit.scale, weight: .bold)).foregroundStyle(Color.paper.opacity(0.86 * min(progress * 5, 1)))
                    .position(fit.point(Self.before.x, Self.before.y))
                // The answer to the last scene's lock.
                Image(systemName: "checkmark").font(.system(size: 11.5 * fit.scale, weight: .heavy)).foregroundStyle(Color.ink)
                    .frame(width: 23 * fit.scale, height: 23 * fit.scale).background(Color.aqua, in: Circle())
                    .scaleEffect(min(max(progress * 6 - 5, 0), 1)).position(fit.point(Self.after.x + 24, Self.after.y - 21))
            }
        }
    }
}

/// The third scene: what mustn't happen, struck out and held behind a line.
private struct Shield: View {
    let barriers: [Vocabulary.Barrier]
    let isAnswered: Bool
    let scale: Double
    let isInstant: Bool

    var body: some View {
        DrawIn(isInstant: isInstant, duration: 0.5, delay: 0.1) { progress in
            ZStack {
                ForEach(0..<3, id: \.self) { ring in
                    let grown = min(max(progress * 1.6 - Double(ring) * 0.3, 0), 1)
                    Circle().stroke(Color.aqua.opacity((0.55 - Double(ring) * 0.14) * grown), style: StrokeStyle(lineWidth: 1.4, dash: ring == 2 ? [2, 6] : []))
                        .frame(width: 146 + 32 * Double(ring)).scaleEffect(0.86 + 0.14 * grown)
                }
                Circle().fill(Color.deep.opacity(0.78)).frame(width: 132)
                symbols
                badge.offset(x: 72, y: -49).scaleEffect(min(max(progress * 2 - 1, 0), 1), anchor: UnitPoint(x: 0.5 + 72 / 210, y: 0.5 - 49 / 210))
            }
            .opacity(min(progress * 3, 1))
        }
        .frame(width: 212, height: 212)
        .scaleEffect(scale)
    }

    @ViewBuilder private var symbols: some View {
        if barriers.count > 1 {
            HStack(spacing: 10) {
                ForEach(barriers.indices, id: \.self) { Struck(barrier: barriers[$0], size: 29) }
            }
        } else if let barrier = barriers.first {
            Struck(barrier: barrier, size: 45)
        } else {
            // Nothing's off limits, or nobody has said what is.
            Image(systemName: isAnswered ? "lock.open.fill" : "questionmark").font(.system(size: isAnswered ? 38 : 42, weight: .medium)).foregroundStyle(Color.aqua.opacity(isAnswered ? 1 : 0.7))
        }
    }

    @ViewBuilder private var badge: some View {
        if !barriers.isEmpty {
            Image(systemName: "lock.fill").font(.system(size: 17)).foregroundStyle(Color.ink).frame(width: 37, height: 37).background(Color.aqua, in: Circle())
        }
    }
}

/// A symbol with a stroke through it, drawn here when the symbol doesn't come with one.
public struct Struck: View {
    let barrier: Vocabulary.Barrier
    let size: Double

    public init(barrier: Vocabulary.Barrier, size: Double) {
        self.barrier = barrier
        self.size = size
    }

    public var body: some View {
        Image(systemName: barrier.symbol).font(.system(size: size)).foregroundStyle(Color.aqua)
            .overlay {
                if barrier.needsStroke {
                    ZStack {
                        Capsule().fill(Color(0x0F2536)).frame(width: size * 1.45, height: size * 0.2)
                        Capsule().fill(Color.aqua).frame(width: size * 1.45, height: size * 0.09)
                    }
                    .rotationEffect(.degrees(45))
                }
            }
    }
}
