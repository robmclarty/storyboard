import CoreGraphics
import StudioCore

/// Where the world's camera is. The same contours make every one of these.
public enum Pose: Int, CaseIterable, Sendable {
    case capture, idea, success, boundaries, map

    public init(_ role: Role) { self = [.idea, .success, .boundaries][role.rawValue] }

    /// Where the drawing starts to fade into ink, and where only ink is left.
    var fade: (from: Double, to: Double) {
        switch self {
        case .capture: (437.88, 535.46)
        case .map: (561, 690)
        default: (459, 552)
        }
    }

    /// Whether it's dark enough for light text over the sky.
    public var isDark: Bool { self != .capture && self != .idea }
}

/// How a pose's 1200 × 820 drawing sits in a window.
///
/// It's sized to meet the words, so when they need more room the drawing gets shorter. A window
/// that's wider than it needs sees more of the land. A narrow one loses some of each side, where
/// nothing in the story stands.
public struct Fit: Equatable, Sendable {
    public let scale: Double
    public let origin: CGPoint
    /// How far the window sees past the drawing on each side, in the drawing's points.
    public let reach: Double
    /// Where only ink is left, in the window.
    public let horizon: Double

    public init(_ pose: Pose, in size: CGSize, horizon: Double) {
        let end = pose.fade.to
        // The map has to show all of itself.
        let widest = size.width / (pose == .map ? 1200 : 700)
        scale = max(min(horizon / end, widest), 0.2)
        reach = max(0, (size.width / scale - 1200) / 2)
        // A tall window has height to spare. Most of it goes to the sky.
        origin = CGPoint(x: size.width / 2 - 600 * scale, y: max(0, (horizon - end * scale) * 0.6))
        self.horizon = origin.y + end * scale
    }

    public func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: origin.x + x * scale, y: origin.y + y * scale) }

    /// A point that keeps to the window's left side, as the ledge and whoever is on it do.
    public func left(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * scale, y: origin.y + y * scale) }

    var stand: SIMD4<Float> { SIMD4(Float(scale), Float(origin.x), Float(origin.y), Float(reach)) }
}

/// An answer on the map.
public enum Island: Equatable, Sendable { case waiting, answered, skipped }

/// A pin's post over the hills. Its label is a view of its own, and stays still while the post follows the ground.
public struct Post: Equatable, Sendable {
    public var slot: Int
    public var tint: Int
    /// Across the window, in points.
    public var x: Double
    /// Where the label ends.
    public var top: Double
    /// Where the ground is at rest.
    public var foot: Double

    public init(slot: Int, tint: Int, x: Double, top: Double, foot: Double) {
        self.slot = slot
        self.tint = tint
        self.x = x
        self.top = top
        self.foot = foot
    }
}

/// The voice's bars.
public struct Bars: Equatable, Sendable {
    /// Where they go in the window.
    public var rect: CGRect
    /// How tall they stay once the microphone is off, as a mark of what was said. Without it they go flat.
    public var kept: Double?

    public init(_ rect: CGRect, kept: Double? = nil) {
        self.rect = rect
        self.kept = kept
    }
}

/// What moves the hills.
public enum Wind: Equatable, Sendable {
    /// Nothing. They settle, and drawing stops.
    case still
    /// A voice, as loud as the world's `level` says.
    case voice
    /// A fixed strength, which the finish keeps.
    case steady(Double)
}

/// Everything the world shows. Giving it a new one starts it moving there from wherever it is.
public struct Scenery: Equatable, Sendable {
    public var pose: Pose
    public var setting: Vocabulary.Setting
    public var islands: [Island]
    public var posts: [Post]
    /// The voice's bars, if they're showing.
    public var trace: Bars?
    public var wind: Wind
    /// Whether the small things drift: fireflies, water and stars.
    public var isStirring: Bool
    /// Where each pose has to have faded into ink, in the window's points.
    public var horizons: [Double]
    public var reducesMotion: Bool
    /// Holds the clock, so a screenshot comes out the same every time.
    public var heldTime: Double?

    public init(
        pose: Pose, setting: Vocabulary.Setting = .trail, islands: [Island] = [.answered, .answered, .answered], posts: [Post] = [], trace: Bars? = nil,
        wind: Wind = .still, isStirring: Bool = false, horizons: [Double] = [535.46, 552, 552, 552, 690], reducesMotion: Bool = false, heldTime: Double? = nil
    ) {
        self.pose = pose
        self.setting = setting
        self.islands = islands
        self.posts = posts
        self.trace = trace
        self.wind = wind
        self.isStirring = isStirring
        self.horizons = horizons
        self.reducesMotion = reducesMotion
        self.heldTime = heldTime
    }
}
