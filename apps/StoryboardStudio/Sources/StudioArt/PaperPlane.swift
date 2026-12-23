import SwiftUI

/// The finish: the reviewed sheet folds into a plane, flies along the voice's line once and stays.
public struct PaperPlane: View {
    let fit: Fit
    /// Where the sheet they reviewed was, in the window. Without one the plane is already folded.
    let sheet: CGRect?
    let isInstant: Bool
    @State private var isFolded = false
    @State private var hasLanded = false

    public init(_ fit: Fit, from sheet: CGRect? = nil, isInstant: Bool) {
        self.fit = fit
        self.sheet = sheet
        self.isInstant = isInstant
    }

    /// How long each part takes.
    public static let folding = 1.15, flight = 2.1

    public var body: some View {
        Flight(folded: sheet == nil || isFolded || isInstant ? 1 : 0, progress: hasLanded || isInstant ? 1 : sheet == nil ? 0 : Flight.start, sheet: sheet, fit: fit)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(isInstant ? nil : .linear(duration: Self.folding)) { isFolded = true }
                withAnimation(isInstant ? nil : .timingCurve(0.35, 0.05, 0.25, 1, duration: Self.flight).delay(sheet == nil ? 0.25 : Self.folding)) { hasLanded = true }
            }
    }
}

/// The sheet, on its way to being the plane. Every corner of the plane is a corner of the sheet, or a point on one of
/// its creases, so one turns into the other.
struct Folding {
    struct Face: Equatable {
        var corners: [CGPoint]
        let color: Int
    }

    /// The plane where it lands, in the space it was drawn in: a wing, its body, the fold under that, and the other wing.
    static let plane = [
        Face(corners: [CGPoint(x: 526, y: 274), CGPoint(x: 761, y: 218), CGPoint(x: 621, y: 310)], color: 0xFFFEF5),
        Face(corners: [CGPoint(x: 621, y: 310), CGPoint(x: 761, y: 218), CGPoint(x: 624, y: 361)], color: 0xE98E56),
        Face(corners: [CGPoint(x: 624, y: 361), CGPoint(x: 645, y: 314), CGPoint(x: 671, y: 327)], color: 0xAA5849),
        Face(corners: [CGPoint(x: 645, y: 314), CGPoint(x: 761, y: 218), CGPoint(x: 707, y: 357)], color: 0xFFFBDE),
    ]
    private static let middle = CGPoint(x: 645, y: 300)
    /// How far the plane is turned from pointing straight up, as the sheet does while it's folded.
    private static let heading = atan2(139.0, 117.0)

    /// The faces `t` of the way from `sheet` to the plane as `landing` places it, back to front. It becomes a page small
    /// enough to fold, its top corners come in to the middle, and its sides come down as wings while it's drawn back to fly.
    static func faces(_ t: Double, from sheet: CGRect, landing: (CGPoint) -> CGPoint) -> [Face] {
        func between(_ from: Double, _ to: Double) -> Double {
            let x = min(max((t - from) / (to - from), 0), 1)
            return x * x * (3 - 2 * x)
        }
        func mix(_ a: Double, _ b: Double, _ share: Double) -> Double { a + (b - a) * share }
        func mix(_ a: CGPoint, _ b: CGPoint, _ share: Double) -> CGPoint { CGPoint(x: mix(a.x, b.x, share), y: mix(a.y, b.y, share)) }
        func turned(_ p: CGPoint, by angle: Double) -> CGPoint { CGPoint(x: p.x * cos(angle) - p.y * sin(angle), y: p.x * sin(angle) + p.y * cos(angle)) }

        let small = between(0, 0.32), crease = between(0.27, 0.54), wings = between(0.52, 0.86), away = between(0.5, 1)
        let home = landing(middle), at = mix(CGPoint(x: sheet.midX, y: sheet.midY), home, away), rise = 54 * sin(.pi * away)
        /// A point on the page that ends up at `end` on the plane.
        func point(_ x: Double, _ y: Double, _ end: CGPoint) -> CGPoint {
            let size = mix(1, 0.42, away), last = landing(end)
            let shape = mix(CGPoint(x: x * size, y: y * size), turned(CGPoint(x: last.x - home.x, y: last.y - home.y), by: -heading), wings), turned = turned(shape, by: heading * away)
            return CGPoint(x: at.x + turned.x, y: at.y - rise + turned.y)
        }

        let w = mix(sheet.width / 2, 94, small), h = mix(sheet.height / 2, 122, small), nose = plane[0].corners[1]
        /// One side of the page, with its top corner as a flap that turns over the crease.
        func side(_ x: Double, tip: CGPoint, body: CGPoint, color: Int) -> [Face] {
            let edge = mix(nose, tip, 0.5), corner = mix(CGPoint(x: x * w, y: -h), CGPoint(x: 0, y: w - h), crease)
            // With no room for a crease this deep on a wide sheet, the flap is only there once it's small.
            let shoulder = min(w - h, h)
            return [
                Face(corners: [point(x * w, h, tip), point(x * w, shoulder, edge), point(0, -h, nose), point(0, h, body)], color: color),
                Face(corners: [point(x * w, shoulder, edge), point(0, -h, nose), point(corner.x, corner.y, nose)], color: crease < 0.5 ? color : 0xF1DDB4),
            ]
        }
        let under = plane[1].corners, keel = plane[2].corners
        return side(-1, tip: plane[0].corners[0], body: plane[0].corners[2], color: plane[0].color)
            + [Face(corners: [point(0, h, under[0]), point(0, -h, under[1]), point(0, h, under[2])], color: plane[1].color), Face(corners: keel.map { point(0, h, $0) }, color: plane[2].color)]
            + side(1, tip: plane[3].corners[2], body: plane[3].corners[0], color: plane[3].color)
    }
}

struct Flight: View, Animatable {
    var folded: Double
    var progress: Double
    let sheet: CGRect?
    let fit: Fit

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { .init(folded, progress) }
        set { (folded, progress) = (newValue.first, newValue.second) }
    }

    private static let colors = [Color(0xFFFAE0), Color(0xFFB264), Color(0xFD7860), Color(0x94F1DC), Color(0xF3C6FF)]

    private static func ribbon(_ j: Int) -> Path {
        let o = Double(j - 2)
        var path = Path()
        path.move(to: CGPoint(x: 35, y: 493 + o * 27))
        path.addCurve(to: CGPoint(x: 684, y: 298), control1: CGPoint(x: 293, y: 295 - o * 22), control2: CGPoint(x: 314, y: 588 + o * 8))
        return path
    }

    private struct Sparkle {
        let x: Double, y: Double, radius: Double, color: Color
    }

    private static let sparkles: [Sparkle] = (0...58).map { i in
        Sparkle(
            x: 115 + WorldGeometry.random(i) * 945, y: 223 + WorldGeometry.random(i + 129) * 258, radius: 1.5 + WorldGeometry.random(i + 721) * 4,
            color: [Color.paper, .aqua, .apricot, .lilac][i % 4]
        )
    }

    /// The middle ribbon, `t` of the way along, and which way it's going.
    private static func path(_ t: Double) -> (at: CGPoint, angle: Double) {
        let p = [CGPoint(x: 35, y: 493), CGPoint(x: 293, y: 295), CGPoint(x: 314, y: 588), CGPoint(x: 684, y: 298)], s = 1 - t
        func mix(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double { s * s * s * a + 3 * s * s * t * b + 3 * s * t * t * c + t * t * t * d }
        func slope(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double { 3 * s * s * (b - a) + 6 * s * t * (c - b) + 3 * t * t * (d - c) }
        return (
            CGPoint(x: mix(p[0].x, p[1].x, p[2].x, p[3].x), y: mix(p[0].y, p[1].y, p[2].y, p[3].y)),
            atan2(slope(p[0].y, p[1].y, p[2].y, p[3].y), slope(p[0].x, p[1].x, p[2].x, p[3].x))
        )
    }

    /// Where a corner of the plane is, `t` of the way along.
    private static func place(_ corner: CGPoint, _ t: Double) -> CGPoint {
        let now = path(t), end = path(1), size = 0.34 + 0.66 * t, turn = now.angle - end.angle
        let x = (corner.x - end.at.x) * size, y = (corner.y - end.at.y) * size
        return CGPoint(x: now.at.x + x * cos(turn) - y * sin(turn), y: now.at.y + x * sin(turn) + y * cos(turn))
    }

    /// How far along the line a plane that was folded here sets off from, so all of it is in the window.
    static let start = 0.09

    private func fold(_ sheet: CGRect, in context: GraphicsContext) {
        let from = CGRect(x: (sheet.minX - fit.origin.x) / fit.scale, y: (sheet.minY - fit.origin.y) / fit.scale, width: sheet.width / fit.scale, height: sheet.height / fit.scale)
        // It's dark while it's read, and turns its pale side up as it goes.
        let pale = min(max((folded - 0.04) / 0.26, 0), 1)
        for face in Folding.faces(folded, from: from, landing: { Self.place($0, Self.start) }) {
            var path = Path()
            path.addLines(face.corners)
            path.closeSubpath()
            context.fill(path, with: .color(Color(0x122234).mix(with: Color(face.color), by: pale, in: .device)))
            context.stroke(path, with: .color(.white.opacity(0.16 * min(folded * 9, 1) * (1 - pale))), lineWidth: 1)
        }
    }

    var body: some View {
        Canvas { context, _ in
            guard progress > 0 || sheet != nil else { return }
            context.translateBy(x: fit.origin.x, y: fit.origin.y)
            context.scaleBy(x: fit.scale, y: fit.scale)
            if folded < 1, let sheet { return fold(sheet, in: context) }
            context.glow(at: CGPoint(x: 635, y: 311), radius: 210, color: Color(0xFFE99F).opacity(0.68 * max(0, progress * 2 - 1)))
            // Its trail begins where it set off, and by the end reaches all the way back.
            let tail = sheet == nil ? 0 : Self.start * (1 - progress) / (1 - Self.start)
            for j in 0..<5 {
                context.stroke(
                    Self.ribbon(j).trimmedPath(from: tail, to: progress),
                    with: .linearGradient(Gradient(colors: [Self.colors[j].opacity(0), Self.colors[j].opacity(0.94)]), startPoint: CGPoint(x: 35, y: 380), endPoint: CGPoint(x: 600, y: 380)), lineWidth: 4
                )
            }
            // Each sparkle comes out as the plane goes by.
            for sparkle in Self.sparkles {
                let grown = min(max((progress - (sparkle.x - 115) / 945 * 0.82) * 7, 0), 1)
                guard grown > 0 else { continue }
                let r = sparkle.radius * grown, x = sparkle.x, y = sparkle.y
                var star = Path()
                star.addLines([
                    CGPoint(x: x, y: y - r * 1.8), CGPoint(x: x + r * 0.42, y: y - r * 0.42), CGPoint(x: x + r, y: y), CGPoint(x: x + r * 0.42, y: y + r * 0.42),
                    CGPoint(x: x, y: y + r * 1.8), CGPoint(x: x - r * 0.42, y: y + r * 0.42), CGPoint(x: x - r, y: y), CGPoint(x: x - r * 0.42, y: y - r * 0.42),
                ])
                star.closeSubpath()
                context.fill(star, with: .color(sparkle.color))
            }
            // One that was folded here is already in the air.
            if sheet == nil { context.opacity = min(progress * 9, 1) }
            for face in Folding.plane {
                var path = Path()
                path.addLines(face.corners.map { Self.place($0, progress) })
                path.closeSubpath()
                context.fill(path, with: .color(Color(face.color)))
            }
        }
    }
}
