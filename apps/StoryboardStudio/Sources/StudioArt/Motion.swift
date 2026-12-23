import CoreGraphics
import Foundation
import StudioCore

/// A value on its way somewhere. It can be sent somewhere else at any moment and carries on from
/// where it is at the speed it has, so nothing ever has to finish before the next thing starts.
struct Spring: Equatable {
    var value: Double
    var speed = 0.0

    /// Moves toward `goal` without passing it. `pull` is how hard: it's nearly there after 5.8 / pull seconds.
    mutating func step(to goal: Double, pull: Double, by time: Double) {
        let away = value - goal, push = speed + pull * away, left = exp(-pull * time)
        value = goal + (away + push * time) * left
        speed = (speed - pull * push * time) * left
        if abs(value - goal) < 0.0004, abs(speed) < 0.004 { settle(at: goal) }
    }

    mutating func settle(at goal: Double) {
        value = goal
        speed = 0
    }

    func isAt(_ goal: Double) -> Bool { value == goal && speed == 0 }
}

/// Where the world is between what it showed and what it should show.
///
/// Every pose has a weight and the weights add up to one. Each hill has its own set, moving at a
/// slightly different speed, which is what gives a change its depth.
///
/// It's moved and drawn from up to 120 times a second, so neither takes any memory it doesn't already have.
struct Motion {
    private(set) var scenery: Scenery
    /// Where everything is going, worked out once for each scenery.
    private var goals: Goals
    private var air: [Spring]
    private var hills: [[Spring]]
    private var presence: [Spring]
    private var muted: [Spring]
    private var trail: Spring
    private var city: Spring
    /// By slot. One that's been taken away stays until it has shrunk back into the ground.
    private var posts: [Standing?] = [nil, nil, nil]
    private var traceStrength: Spring
    private var traceRect = CGRect.zero
    private var rate: Spring
    private var stir: Spring
    private(set) var energy = 0.0
    /// The clock the hills roll by. It only runs while something moves them.
    private(set) var time: Double

    /// The clock and the voice in the drawing of the capture screen, where a post's foot sits exactly where it was placed.
    static let drawnTime = 3.7, drawnEnergy = 0.73 + 0.18 * sin(5 * 3.7)

    private struct Standing {
        var post: Post, grown: Spring
    }

    init(_ scenery: Scenery) {
        self.scenery = scenery
        goals = Goals(scenery)
        func weights() -> [Spring] { Pose.allCases.map { Spring(value: $0 == scenery.pose ? 1 : 0) } }
        air = weights()
        hills = (0..<6).map { _ in weights() }
        presence = scenery.islands.map { Spring(value: $0 == .waiting ? 0 : 1) }
        muted = scenery.islands.map { Spring(value: $0 == .skipped ? 1 : 0) }
        trail = Spring(value: scenery.setting == .trail ? 1 : 0)
        city = Spring(value: scenery.setting == .city ? 1 : 0)
        traceStrength = Spring(value: scenery.trace == nil ? 0 : 1)
        rate = Spring(value: 0)
        stir = Spring(value: 0)
        time = scenery.heldTime ?? Self.drawnTime
        traceRect = scenery.trace?.rect ?? .zero
        for post in scenery.posts { posts[post.slot % 3] = Standing(post: post, grown: Spring(value: 1)) }
        if scenery.heldTime != nil { settle() }
    }

    mutating func show(_ scenery: Scenery) {
        self.scenery = scenery
        goals = Goals(scenery)
        for post in scenery.posts { posts[post.slot % 3] = Standing(post: post, grown: posts[post.slot % 3]?.grown ?? Spring(value: 0)) }
        if let trace = scenery.trace { traceRect = trace.rect }
    }

    /// Whether everything has arrived and nothing is moving the hills, so there's nothing new to draw.
    var isStill: Bool {
        guard scenery.heldTime == nil else { return true }
        // With Reduce Motion a voice moves nothing, so there's nothing to keep drawing.
        return (scenery.wind == .still || isSteady || scenery.reducesMotion) && isAtRest
    }

    private var isSteady: Bool { if case .steady(let level) = scenery.wind { abs(energy - level) < 0.002 } else { false } }

    private var isAtRest: Bool {
        func has(_ springs: [Spring], arrivedAt goals: [Double]) -> Bool { springs.indices.allSatisfy { springs[$0].isAt(goals[$0]) } }
        return has(air, arrivedAt: goals.weights) && hills.allSatisfy { has($0, arrivedAt: goals.weights) } && has(presence, arrivedAt: goals.presence) && has(muted, arrivedAt: goals.muted)
            && trail.isAt(goals.trail) && city.isAt(goals.city) && traceStrength.isAt(goals.trace) && rate.isAt(0) && stir.isAt(goals.stir) && goals.stir == 0
            && posts.indices.allSatisfy { posts[$0]?.grown.isAt(goals.posts[$0]) ?? true } && (isSteady || energy < 0.002)
    }

    private struct Goals {
        let weights: [Double], presence: [Double], muted: [Double], posts: [Double], trail: Double, city: Double, trace: Double, stir: Double

        init(_ scenery: Scenery) {
            weights = Pose.allCases.map { $0 == scenery.pose ? 1 : 0 }
            presence = scenery.islands.map { $0 == .waiting ? 0 : 1 }
            muted = scenery.islands.map { $0 == .skipped ? 1 : 0 }
            posts = (0..<3).map { slot in scenery.posts.contains { $0.slot % 3 == slot } ? 1 : 0 }
            trail = scenery.setting == .trail ? 1 : 0
            city = scenery.setting == .city ? 1 : 0
            trace = scenery.trace == nil ? 0 : 1
            stir = scenery.isStirring && !scenery.reducesMotion ? 1 : 0
        }
    }

    /// Moves everything on by `seconds`. `level` is how loud the voice is now.
    mutating func advance(by seconds: Double, level: Double) {
        guard scenery.heldTime == nil, !scenery.reducesMotion else { return settle() }
        // A long gap means drawing was paused, not that something should leap.
        let step = min(max(seconds, 0), 0.05)

        // A tilt to or from the map covers more ground than a change of scene, so it takes longer.
        let isTilting = scenery.pose == .map || air[Pose.map.rawValue].value > 0.02
        let pull = isTilting ? 9.0 : 13.0
        for i in air.indices { air[i].step(to: goals.weights[i], pull: pull, by: step) }
        for hill in hills.indices {
            let own = pull * (0.9 + 0.055 * Double(hill))
            for i in hills[hill].indices { hills[hill][i].step(to: goals.weights[i], pull: own, by: step) }
        }
        for i in presence.indices {
            presence[i].step(to: goals.presence[i], pull: 14, by: step)
            muted[i].step(to: goals.muted[i], pull: 14, by: step)
        }
        trail.step(to: goals.trail, pull: 7, by: step)
        city.step(to: goals.city, pull: 7, by: step)
        traceStrength.step(to: goals.trace, pull: 20, by: step)
        stir.step(to: goals.stir, pull: goals.stir > 0 ? 6 : 2.6, by: step)
        for slot in posts.indices {
            // Nearly there in about 200 ms.
            posts[slot]?.grown.step(to: goals.posts[slot], pull: 29, by: step)
            if goals.posts[slot] == 0, let left = posts[slot]?.grown.value, left <= 0 { posts[slot] = nil }
        }

        let isMoving = scenery.wind != .still
        rate.step(to: isMoving && !isSteady ? 1 : 0, pull: isMoving ? 12 : 4, by: step)
        time += step * rate.value
        let loud: Double = switch scenery.wind {
        case .still: 0
        case .voice: level
        case .steady(let strength): strength
        }
        // It rises with the voice at once and falls more slowly, as a hill would.
        energy += (loud - energy) * (1 - exp(-step / (loud > energy ? 0.045 : 0.2)))
        if abs(loud - energy) < 0.001 { energy = loud }
    }

    /// Puts everything where it's going at once, for Reduce Motion and for screenshots.
    private mutating func settle() {
        for i in air.indices {
            air[i].settle(at: goals.weights[i])
            for hill in hills.indices { hills[hill][i].settle(at: goals.weights[i]) }
        }
        for i in presence.indices {
            presence[i].settle(at: goals.presence[i])
            muted[i].settle(at: goals.muted[i])
        }
        trail.settle(at: goals.trail)
        city.settle(at: goals.city)
        traceStrength.settle(at: goals.trace)
        rate.settle(at: 0)
        stir.settle(at: goals.stir)
        for slot in posts.indices { if goals.posts[slot] == 1 { posts[slot]?.grown.settle(at: 1) } else { posts[slot] = nil } }
        if let held = scenery.heldTime { time = held }
        energy = switch scenery.wind {
        case .steady(let strength): strength
        // With Reduce Motion the hills hold still, and the bars alone say a voice is on.
        case .still, .voice: 0
        }
    }

    // MARK: A frame

    /// What the bars show: the voice, or a low steady line when motion is reduced.
    private var traceLevel: Double {
        if case .steady(let strength) = scenery.wind { return strength }
        let least = scenery.trace?.kept ?? 0.04
        return scenery.reducesMotion ? (scenery.wind == .voice ? 0.3 : least) : max(energy, least)
    }

    /// Which answer's island each layer of the land becomes, by layer. The rest of the land has no answer in it.
    private static let answers: [Int?] = [nil, 1, 2, nil, 0, nil, nil, nil, nil]

    func picture(in size: CGSize, pixels: Double) -> Picture {
        let fits = Fits { Fit(Pose(rawValue: $0)!, in: size, horizon: scenery.horizons[$0]) }
        let shares = InlineArray<5, Double> { air[$0].value }
        var frame = Picture.Frame()
        frame.size = SIMD2(Float(size.width), Float(size.height))
        frame.pixels = Float(pixels)
        frame.time = Float(time)
        frame.energy = Float(energy)
        frame.stir = Float(stir.value)
        frame.trail = Float(trail.value)
        frame.city = Float(city.value)
        frame.weights = SIMD4(Float(shares[0]), Float(shares[1]), Float(shares[2]), Float(shares[3]))
        frame.map = Float(shares[4])
        frame.awake = Float(shares[2] + shares[3])
        for i in fits.indices {
            let fade = Pose(rawValue: i)!.fade
            frame.poses[i] = fits[i].stand
            frame.fades[i] = SIMD4(Float(fade.from), Float(fade.to), 0, 0)
        }

        // The sea and what's in it only show on the map.
        let layers = InlineArray<9, Picture.Layer> { k in
            func own(_ pose: Int) -> Float { k < 6 ? Float(hills[k][pose].value) : pose == 4 ? Float(shares[4]) : 0 }
            let answer = Self.answers[k]
            return Picture.Layer(
                weights: SIMD4(own(0), own(1), own(2), own(3)), map: own(4), index: Float(k), presence: Float(answer.map { presence[$0].value } ?? 1),
                muted: Float(answer.map { muted[$0].value } ?? 0), shading: k < 6 ? .init(WorldGeometry.shading[k]) : .init()
            )
        }

        var pins = InlineArray<3, Picture.Pin>(repeating: Picture.Pin()), standing = 0
        for slot in posts.indices {
            guard let held = posts[slot] else { continue }
            let u = (held.post.x - fits[0].origin.x) / fits[0].scale / 1200, hill = slot == 0 ? 3 : slot == 1 ? 2 : 4
            let moved = WorldGeometry.sway(hill: hill, at: u, time: time, energy: energy) - WorldGeometry.sway(hill: hill, at: u, time: Self.drawnTime, energy: Self.drawnEnergy)
            // The label is still while the ground under it moves.
            let foot = max(held.post.foot + moved * 820 * fits[0].scale, held.post.top + 12), grown = max(held.grown.value, 0)
            pins[standing] = Picture.Pin(
                at: SIMD2(Float(held.post.x), Float(held.post.top + (foot - held.post.top) * grown)), top: Float(held.post.top), grown: Float(min(grown, 1) * max(shares[0], 0)),
                color: rgba(Accent.pinHex[held.post.tint % 3]), halo: Float(12 + 2.5 * sin(time * 3 + Double(slot))), scale: 1
            )
            standing += 1
        }
        let trace = traceStrength.value > 0 ? Picture.Trace(
            rect: traceRect, size: SIMD2(Float(traceRect.width), Float(traceRect.height)), pixels: Float(pixels), time: Float(time), level: Float(traceLevel), opacity: Float(min(traceStrength.value, 1))
        ) : nil
        return Picture(frame: frame, layers: layers, sun: sun(fits, width: size.width), moon: moon(fits, width: size.width), pins: pins, standing: standing, trace: trace)
    }

    private typealias Fits = InlineArray<5, Fit>

    private func share(_ pose: Int) -> Double { max(air[pose].value, 0) }
    private var day: Double { share(0) + share(1) + share(2) }

    /// Keeps a light in the window when its side of the drawing isn't.
    private static func inside(_ x: Double, _ radius: Double, width: Double) -> Double { min(max(x, radius * 1.15), max(width - radius * 1.15, width / 2)) }

    /// Where each daylight pose has the sun, and how big.
    private static let suns = [(x: 960.0, y: 309.14, radius: 63.96), (x: 834.0, y: 310.0, radius: 87.0), (x: 307.0, y: 304.0, radius: 58.0)]

    /// The sun, which every daylight pose shares.
    private func sun(_ fits: Fits, width: Double) -> Picture.Sun? {
        let day = day
        guard day > 0.001 else { return nil }
        var radius = 0.0, x = 0.0, y = 0.0
        for i in 0..<3 {
            let own = share(i) / day, size = Self.suns[i].radius * fits[i].scale, at = fits[i].point(Self.suns[i].x, Self.suns[i].y)
            radius += own * size
            x += own * Self.inside(at.x, size, width: width)
            y += own * at.y
        }
        // Between one side of the sky and the other it goes down behind the hills and comes up again.
        let crossing = 4 * min(share(0) + share(1), day) / day * share(2) / day, gone = 1 - min(day, 1)
        // The camera tilts it out of the top of the picture. Night lets it down behind the land.
        let away = share(4) > share(3) ? -gone * 320 : gone * 240
        let isDrawn = share(0) / day
        return Picture.Sun(
            at: SIMD2(Float(x), Float(y + crossing * 190 + away)), radius: Float(radius), glowFrom: Float(radius * 0.2 * isDrawn), glowTo: Float(radius * (3.65 + 0.75 * isDrawn)),
            glow: Float(0.57 + 0.18 * isDrawn), spacing: Float(0.17 + 0.02 * isDrawn), rings: Float(4 - isDrawn), ringTop: Float(0.5 + 0.03 * isDrawn),
            ringStep: Float(0.09 + 0.02 * isDrawn), ringWidth: Float(1.1 - 0.2 * isDrawn), strength: Float(min(day, 1)),
            tone: mix(rgba(0xFFB343), rgba(0xFFB555), Float(isDrawn)), top: mix(rgba(0xFFFEE1), rgba(0xFFFFE5), Float(isDrawn)), bottom: mix(rgba(0xFFDC8D), rgba(0xFFDD8E), Float(isDrawn))
        )
    }

    private func moon(_ fits: Fits, width: Double) -> Picture.Sun? {
        guard share(3) > 0.001 else { return nil }
        let fit = fits[3], radius = 43 * fit.scale, night = min(share(3), 1)
        let at = fit.point(929, 246 + (1 - night) * (share(4) > day ? -260 : 150))
        return Picture.Sun(
            at: SIMD2(Float(Self.inside(at.x, radius, width: width)), Float(at.y)), radius: Float(radius), glowFrom: 0, glowTo: Float(radius * 3.65), glow: 0.28, spacing: 0.17, rings: 4, ringTop: 0.5,
            ringStep: 0.09, ringWidth: 1.1, strength: Float(night), tone: rgba(0xAFFFFF), top: rgba(0xFFFEED), bottom: rgba(0xB3EEEA)
        )
    }
}

private func mix(_ a: SIMD4<Float>, _ b: SIMD4<Float>, _ share: Float) -> SIMD4<Float> { a + (b - a) * share }

/// One frame, as the shaders take it.
struct Picture {
    /// Matches `Frame`.
    struct Frame {
        var size = SIMD2<Float>()
        var pixels: Float = 1
        var time: Float = 0
        var energy: Float = 0
        var stir: Float = 0
        var trail: Float = 0
        var city: Float = 0
        var weights = SIMD4<Float>()
        var map: Float = 0
        var awake: Float = 0
        var spare = SIMD2<Float>()
        var poses = InlineArray<5, SIMD4<Float>>(repeating: .zero)
        var fades = InlineArray<5, SIMD4<Float>>(repeating: .zero)
    }

    /// Matches `Layer`.
    struct Layer {
        struct Shading {
            var idea = SIMD4<Float>(), success = SIMD4<Float>(), boundaries = SIMD4<Float>()
            init() {}
            init(_ scenes: [SIMD4<Float>]) { (idea, success, boundaries) = (scenes[0], scenes[1], scenes[2]) }
        }
        var weights: SIMD4<Float>
        var map: Float
        var index: Float
        var presence: Float
        var muted: Float
        var shading: Shading
    }

    /// Matches `Sun`.
    struct Sun {
        var at: SIMD2<Float>
        var radius: Float, glowFrom: Float, glowTo: Float, glow: Float, spacing: Float, rings: Float
        var ringTop: Float, ringStep: Float, ringWidth: Float, strength: Float
        var tone: SIMD4<Float>, top: SIMD4<Float>, bottom: SIMD4<Float>
    }

    /// Matches `Pin`.
    struct Pin {
        var at = SIMD2<Float>()
        var top: Float = 0, grown: Float = 0
        var color = SIMD4<Float>()
        var halo: Float = 0, scale: Float = 0
        var spare = SIMD2<Float>()
    }

    struct Trace {
        var rect: CGRect
        var size: SIMD2<Float>
        var pixels: Float, time: Float, level: Float, opacity: Float
    }

    var frame: Frame
    var layers: InlineArray<9, Layer>
    var sun: Sun?
    var moon: Sun?
    /// Of which the first `standing` are there.
    var pins: InlineArray<3, Pin>
    var standing: Int
    var trace: Trace?
}
