import CoreGraphics
import Foundation
import StudioCore
import Testing
@testable import StudioArt

@Suite("The land in motion")
struct Moving {
    private let window = CGSize(width: 1200, height: 820)

    private func run(_ motion: inout Motion, for seconds: Double, level: Double = 0) {
        for _ in 0..<Int((seconds * 120).rounded()) { motion.advance(by: 1 / 120, level: level) }
    }

    private func weights(_ motion: Motion) -> [Float] {
        let frame = motion.picture(in: window, pixels: 2).frame
        return [frame.weights.x, frame.weights.y, frame.weights.z, frame.weights.w, frame.map]
    }

    @Test("a change of scene arrives within half a second, and a tilt to the map within 700 ms")
    func arrives() {
        var motion = Motion(Scenery(pose: .capture))
        motion.show(Scenery(pose: .idea))
        run(&motion, for: 0.5)
        #expect(weights(motion)[1] > 0.98)
        motion.show(Scenery(pose: .map))
        run(&motion, for: 0.7)
        #expect(weights(motion)[4] > 0.98)
    }

    @Test("it can be turned around partway, with no jump and its weights still adding up to one")
    func interrupts() {
        var motion = Motion(Scenery(pose: .capture))
        motion.show(Scenery(pose: .map))
        run(&motion, for: 0.2)
        let before = weights(motion)
        motion.show(Scenery(pose: .boundaries))
        motion.advance(by: 1 / 120, level: 0)
        let after = weights(motion)
        for (a, b) in zip(before, after) { #expect(abs(a - b) < 0.09) }
        for _ in 0..<200 {
            motion.advance(by: 1 / 120, level: 0)
            #expect(abs(weights(motion).reduce(0, +) - 1) < 0.001)
        }
        #expect(weights(motion)[3] == 1)
    }

    @Test("it comes to rest, so drawing can stop")
    func rests() {
        var motion = Motion(Scenery(pose: .capture, wind: .voice))
        run(&motion, for: 1, level: 0.8)
        let isStillWhileSpeaking = motion.isStill
        #expect(!isStillWhileSpeaking)
        motion.show(Scenery(pose: .idea, isStirring: true))
        run(&motion, for: 1)
        #expect(!motion.isStill)
        motion.show(Scenery(pose: .idea))
        run(&motion, for: 5)
        #expect(motion.isStill)
        let time = motion.time
        run(&motion, for: 1)
        #expect(motion.time == time)
    }

    @Test("the hills rise with the voice within two frames of a 60 Hz screen, and settle when it stops")
    func follows() {
        var motion = Motion(Scenery(pose: .capture, wind: .voice))
        run(&motion, for: 2.0 / 60, level: 1)
        #expect(motion.energy > 0.5)
        run(&motion, for: 2, level: 0)
        #expect(motion.energy < 0.01)
    }

    @Test("Reduce Motion goes straight there and holds the hills still while someone speaks")
    func reduces() {
        var motion = Motion(Scenery(pose: .capture, reducesMotion: true))
        motion.show(Scenery(pose: .map, wind: .voice, reducesMotion: true))
        motion.advance(by: 1 / 120, level: 0.9)
        #expect(weights(motion) == [0, 0, 0, 0, 1])
        #expect(motion.energy == 0)
        #expect(motion.isStill)
    }

    @Test("a pin settles in about 200 ms and leaves when it's taken away")
    func pins() {
        let post = Post(slot: 0, tint: 0, x: 259, top: 330, foot: 402)
        var motion = Motion(Scenery(pose: .capture))
        motion.show(Scenery(pose: .capture, posts: [post]))
        run(&motion, for: 0.2)
        let picture = motion.picture(in: window, pixels: 2)
        #expect(picture.standing == 1 && picture.pins[0].grown > 0.97)
        motion.show(Scenery(pose: .capture))
        run(&motion, for: 0.5)
        #expect(motion.picture(in: window, pixels: 2).standing == 0)
    }

    @Test("a frame takes no memory, whatever is moving")
    func allocations() {
        let posts = (0..<3).map { Post(slot: $0, tint: $0, x: 259 + 300 * Double($0), top: 330, foot: 402) }
        var motion = Motion(Scenery(pose: .capture, posts: posts, trace: Bars(CGRect(x: 0, y: 0, width: 300, height: 40)), wind: .voice)), landed = 0
        func draw(_ frames: Int) {
            // A `for` takes memory of its own in a test, which isn't optimized as the drawing is.
            var left = frames
            while left > 0 {
                motion.advance(by: 1 / 120, level: 0.6)
                if motion.picture(in: window, pixels: 2).standing > 0, !motion.isStill { landed += 1 }
                left -= 1
            }
        }
        // The first of each has things to set up that later ones don't.
        draw(2)
        #expect(Allocations.during { draw(240) } == 0)
        for pose in [Pose.map, .success, .boundaries] {
            motion.show(Scenery(pose: pose, setting: .city, islands: [.answered, .skipped, .waiting], isStirring: true))
            draw(2)
            #expect(Allocations.during { draw(60) } == 0, "going to \(pose)")
        }
        #expect(landed > 0)
        // And it would be noticed if one did.
        #expect(Allocations.during { landed += [landed, 1].map(\.description).count } > 0)
    }

    @Test("the finish starts as the sheet that was reviewed and ends as the plane, with no jump between")
    func folds() {
        let sheet = CGRect(x: 196, y: 211, width: 808, height: 430)
        func landing(_ corner: CGPoint) -> CGPoint { CGPoint(x: 35 + (corner.x - 684) * 0.34, y: 493 + (corner.y - 298) * 0.34) }
        let flat = Folding.faces(0, from: sheet, landing: landing).flatMap(\.corners)
        #expect(flat.allSatisfy { sheet.insetBy(dx: -0.001, dy: -0.001).contains($0) })
        for corner in [(sheet.minX, sheet.minY), (sheet.maxX, sheet.minY), (sheet.minX, sheet.maxY), (sheet.maxX, sheet.maxY)] {
            #expect(flat.contains { hypot($0.x - corner.0, $0.y - corner.1) < 0.001 })
        }
        // Every corner of the plane is there, and what's left of the page's creases lies along its wings.
        let folded = Folding.faces(1, from: sheet, landing: landing).flatMap(\.corners)
        for corner in Folding.plane.flatMap(\.corners).map(landing) { #expect(folded.contains { hypot($0.x - corner.x, $0.y - corner.y) < 0.001 }) }
        // Nothing leaps from one frame to the next.
        for frame in 0..<120 {
            let now = Folding.faces(Double(frame) / 120, from: sheet, landing: landing), next = Folding.faces(Double(frame + 1) / 120, from: sheet, landing: landing)
            for (a, b) in zip(now.flatMap(\.corners), next.flatMap(\.corners)) { #expect(hypot(a.x - b.x, a.y - b.y) < 24) }
        }
    }

    @Test("the drawing meets the words at any window size, and the map always fits")
    func fits() {
        for size in [CGSize(width: 860, height: 640), window, CGSize(width: 1512, height: 945), CGSize(width: 2560, height: 1080), CGSize(width: 900, height: 1300)] {
            for pose in Pose.allCases {
                let fit = Fit(pose, in: size, horizon: size.height * 0.67)
                #expect(fit.horizon <= size.height * 0.67 + 0.001)
                #expect(fit.scale * 1200 >= size.width - 0.001 || fit.reach > 0)
                if pose == .map { #expect(fit.scale * 1200 <= size.width + 0.001) } else { #expect(fit.point(830, 0).x < size.width && fit.point(370, 0).x > 0) }
            }
        }
    }

    @Test("every pose draws, and each draws something of its own")
    func draws() throws {
        let images = try Pose.allCases.map { pose in try #require(Still.image(of: Scenery(pose: pose), size: CGSize(width: 300, height: 205), pixels: 1)) }
        let pixels = images.map { $0.dataProvider?.data as Data? }
        #expect(Set(pixels.compactMap { $0 }).count == Pose.allCases.count)
    }
}
