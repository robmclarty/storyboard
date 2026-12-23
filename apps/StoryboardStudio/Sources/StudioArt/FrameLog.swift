import Foundation
import Synchronization

/// Measures frames while something asks it to. The benchmark reads it; nothing else does.
public final class FrameLog: Sendable {
    public struct Sample: Sendable {
        /// The main thread's time to work out and encode the frame, and the GPU's to draw it, in milliseconds.
        public var encoding = 0.0, drawing = 0.0
        /// When it reached the screen, on `CACurrentMediaTime`'s clock, or was drawn if there was no screen to reach.
        public var shown = 0.0
        public var isOnScreen = false
        /// Whether the land was at rest before it, so nothing was late.
        public var isFirst = false
        /// When the audio it shows arrived, or nil when it shows none that's new.
        public var heard: Double?
        /// When it was worked out.
        public var made = 0.0
    }

    private let samples = Mutex<[Int: Sample]?>(nil)

    public init() {}

    public var isRecording: Bool { samples.withLock { $0 != nil } }

    public func start() { samples.withLock { $0 = [:] } }

    public func stop() -> [Sample] {
        samples.withLock { held in
            defer { held = nil }
            return (held ?? [:]).sorted { $0.key < $1.key }.map(\.value)
        }
    }

    func note(_ frame: Int, _ change: @Sendable (inout Sample) -> Void) {
        samples.withLock { held in
            guard held != nil else { return }
            change(&held![frame, default: Sample()])
        }
    }
}
