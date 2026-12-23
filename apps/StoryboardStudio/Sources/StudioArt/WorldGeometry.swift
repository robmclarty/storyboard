import Foundation
import StudioCore

/// Everything in the world that never changes shape, worked out once and kept on the GPU.
///
/// Positions are in the 1200 × 820 space the screens were designed in. A few things go on past its
/// sides, for windows wider than that.
enum WorldGeometry {
    static let columns = 400

    /// The scatter the artwork was drawn with. The same number always lands in the same place.
    static func random(_ n: Int) -> Double {
        let x = sin(Double(n) * 123.432 + 9.87) * 12265.83
        return x - floor(x)
    }

    // MARK: Small lights

    /// Matches `Speck` in the shaders.
    struct Speck {
        var x: Float, y: Float, halfWidth: Float, halfHeight: Float
        var alpha: Float, halo: Float = 0, haloAlpha: Float = 0, seed: Float = 0

        init(_ x: Double, _ y: Double, _ width: Double, _ height: Double, alpha: Double, halo: Double = 0, haloAlpha: Double = 0, seed: Double = 0) {
            self.x = Float(x)
            self.y = Float(y)
            halfWidth = Float(width / 2)
            halfHeight = Float(height / 2)
            self.alpha = Float(alpha)
            self.halo = Float(halo)
            self.haloAlpha = Float(haloAlpha)
            self.seed = Float(seed)
        }
    }

    static let stars: [Speck] = (0..<720).compactMap { i in
        let inside = i <= 240, y = random(i + 849) * 380
        // The first 241 are the drawing's. The rest fill the sky beyond its sides.
        let x = inside ? random(i + 17) * 1200 : (i % 2 == 0 ? -600 * random(i + 17) : 1200 + 600 * random(i + 17))
        if y < 64 || (y < 200 && abs(x - 600) < 330) { return nil }
        let radius = random(i + 1738) * 1.4, bright = i % 19 == 0
        return Speck(x, y, radius * 2, radius * 2, alpha: random(i + 19) * 0.75, halo: bright ? 6 : 0, haloAlpha: bright ? 0.38 : 0, seed: random(i + 5))
    }

    static let seaGlints: [Speck] = (0...280).map { i in
        let width = 1 + random(i + 104) * 12
        return Speck(random(i + 673) * 1200 + width / 2, 120 + random(i) * 600 + 0.6, width, 1.2, alpha: 0.08 + random(i + 302) * 0.22)
    }

    static let moonGlints: [Speck] = (0...290).map { i in
        let y = 410 + random(i) * 127
        return Speck(929 + (random(i + 937) - 0.5) * (y - 370) * 1.7, y + 0.7, 1 + random(i + 18) * 42, 1.4, alpha: 0.4 * random(i + 176), seed: random(i + 41))
    }

    static let fireflies: [Speck] = (0...35).map { i in
        Speck(143 + random(i) * 868, 314 + random(i + 79) * 193, 3.1, 3.1, alpha: 0.93, halo: 7, haloAlpha: 0.67, seed: random(i + 23))
    }

    // MARK: Trees

    /// Matches `Tree` in the shaders.
    struct Tree {
        var across: Float, height: Float, tone: Float, place: Float, side: Float
        var spare0: Float = 0, spare1: Float = 0, spare2: Float = 0
    }

    /// Matches `Leaf` in the shaders.
    struct Leaf { var x: Float, y: Float, tree: UInt32 }

    struct Forest {
        var trees: [Tree] = []
        var leaves: [Leaf] = []
        /// The vertices of the trees on slopes 4 and 5, then of the far and near trees on each cliff.
        var groups: [Range<Int>] = []
    }

    static let forest: Forest = {
        var forest = Forest()
        func group(_ add: () -> Void) {
            let start = forest.leaves.count
            add()
            forest.groups.append(start..<forest.leaves.count)
        }
        func plant(_ tree: Tree, seed: Int) {
            for corner in pine(seed: seed) { forest.leaves.append(Leaf(x: Float(corner.x), y: Float(corner.y), tree: UInt32(forest.trees.count))) }
            forest.trees.append(tree)
        }
        for slope in 4...5 {
            group {
                for j in 0...250 {
                    let column = Double(Int(random(j + 118 * slope) * 400)) / 400
                    if abs(column - 0.5) < 0.27 { continue }
                    plant(Tree(across: Float(column), height: Float(7 + random(j + 5) * 26), tone: 0, place: Float(slope), side: 0), seed: j)
                }
                for j in 251...470 {
                    let past = random(j + 118 * slope) * 0.5, height = Float(7 + random(j + 5) * 26)
                    plant(Tree(across: Float(j % 2 == 0 ? -past : 1 + past), height: height, tone: 0, place: Float(slope), side: 0), seed: j)
                }
            }
        }
        for side in 0...1 {
            group {
                for i in 0...52 {
                    let height = (0.25 + random(i + 198) * 0.96) * 164
                    plant(Tree(across: Float(random(i + 53 + side * 87)), height: Float(height), tone: i % 3 == 0 ? 1 : 0, place: 6, side: Float(side)), seed: i)
                }
            }
            group {
                for i in 0...19 {
                    plant(Tree(across: Float(random(59 + i + side * 57)), height: Float(75 + random(i + 83) * 144), tone: 0, place: 7, side: Float(side)), seed: i)
                }
            }
        }
        return forest
    }()

    /// One pine as triangles, with its foot at the origin and its tip one unit up.
    private static func pine(seed: Int) -> [CGPoint] {
        var corners: [CGPoint] = []
        for side in [1.0, -1.0] {
            let boughs = (0...12).map { j -> (inside: CGPoint, outside: CGPoint) in
                let d = Double(j) / 14, width = (0.008 + 0.14 * d) * (0.65 + random(seed + j) * 0.45), base = -(0.91 - d * 0.83)
                return (CGPoint(x: side * width * 0.31, y: base - 0.076), CGPoint(x: side * width, y: base + 0.04 * random(seed + 2 * j)))
            }
            func axis(_ y: Double) -> CGPoint { CGPoint(x: 0, y: y) }
            corners += [axis(-1), boughs[0].inside, axis(boughs[0].inside.y)]
            for (upper, lower) in zip(boughs, boughs.dropFirst()) {
                corners += [upper.inside, upper.outside, lower.inside]
                corners += [axis(upper.inside.y), upper.inside, lower.inside, axis(upper.inside.y), lower.inside, axis(lower.inside.y)]
            }
            let last = boughs[12], trunk = CGPoint(x: side * 0.013, y: 0), top = axis(last.inside.y)
            corners += [top, last.inside, last.outside, top, last.outside, trunk, top, trunk, axis(0)]
        }
        return corners
    }

    // MARK: Buildings

    /// Matches `Block` in the shaders.
    struct Block {
        var across: Float, width: Float, height: Float, side: Float, tone: Float, seed: Float
        var spare0: Float = 0, spare1: Float = 0
    }

    /// A row of buildings behind each cliff's edge and a darker, lower one in front of it.
    static let blocks: [Block] = (0...1).flatMap { side in
        [false, true].flatMap { near -> [Block] in
            var row: [Block] = [], at = near ? -8.0 : -14.0, i = side * 40 + (near ? 17 : 0)
            while at < (near ? 210 : 330) {
                let width = (near ? 38 : 26) + random(i + 7) * (near ? 34 : 30)
                let tall = (near ? 26 : 60) + random(i + 211) * (near ? 74 : 150)
                row.append(Block(
                    across: Float(at), width: Float(width), height: Float(tall * (1 - max(at, 0) / (near ? 330 : 430))), side: Float(side), tone: near ? 1 : Float(random(i + 3) * 0.5),
                    seed: Float(random(i + 90) * 50)
                ))
                at += width + 2 + random(i + 31) * 9
                i += 1
            }
            return row
        }
    }

    // MARK: Slopes

    /// Where each scene's slope starts and ends its shading: from just under its highest crest to just past its lowest.
    static let shading: [[SIMD4<Float>]] = (0...5).map { layer in
        (0...2).map { scene in
            let crests = (0...columns).map { crest(layer: layer, scene: scene, x: 1200 * Double($0) / Double(columns)) }
            return SIMD4(Float(crests.min()! + 10), Float(crests.max()! + 56), 0, 0)
        }
    }

    private static func crest(layer: Int, scene: Int, x: Double) -> Double {
        let u = x / 1200, k = Double(layer), q = k * 3.2 + 0.6 * Double(scene), reach = min(abs(u - 0.54), 0.8) * 1.85
        let swell = sin(8.6 * u + q) * 35 + sin(18.5 * u + 0.8 * q) * 17
        let grain = 6 * cos(32 * u - 2 * q) + 2.2 * cos(109 * u + q) + 1.6 * sin(143.5 * u + q)
        return 340 + k * 31 - 100 * reach * reach + swell + grain - (scene == 2 ? k * 13 : 0)
    }

    /// How far the voice and the clock have moved a capture hill at `u`, as a share of the scene's height. A pin's foot rides on it.
    static func sway(hill: Int, at u: Double, time: Double, energy: Double) -> Double {
        let (a, b, frequency, phase) = hill == 2 ? (0.056, 0.025, 9.0, 3.7) : hill == 3 ? (0.048, 0.027, 12.0, -2.4) : (0.056, 0.023, 8.0, 4.2)
        let k = Double(hill), drift = sin(time * 0.47 + k) * 0.11
        let rolls = a * sin(frequency * u + phase + drift) + b * sin(18.7 * u + 2 * phase - drift)
        let live = energy * (0.012 * cos(16.1 * u - 1.9 * time + phase) + 0.007 * sin(33.2 * u + 2.6 * time + phase))
        return rolls + live + 0.01 * energy * sin(2.4 * time + k)
    }

    /// The height of the ground a figure stands on, on the left ledge of the first scene.
    static func ledge(at u: Double) -> Double {
        399 + u * 0.11 + max(0, u - 381) * 1.28 + 6 * cos(u * 0.031) + 4 * sin(u * 0.07) + 2 * sin(u * 0.15)
    }
}
