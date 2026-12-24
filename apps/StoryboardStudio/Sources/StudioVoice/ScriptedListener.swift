import Foundation
import QuartzCore
import StudioCore

/// Speaks a written line as if someone were saying it: words arrive one by one and the level moves
/// with them. The demo and the tests listen to this. It never touches a microphone.
public final class ScriptedListener: Listener, @unchecked Sendable {
    public let meter = Meter()
    private let line: String
    private let pace: Duration
    /// What each word waits for instead of `pace`, so a test decides when it comes.
    private let cue: (@Sendable () async -> Void)?
    private let lock = NSLock()
    private var isFinishing = false

    /// `pace` is how long each word takes, unless there's a `cue` to wait for.
    public init(_ line: String, pace: Duration = .milliseconds(230), cue: (@Sendable () async -> Void)? = nil) {
        self.line = line
        self.pace = pace
        self.cue = cue
    }

    public func listen() -> AsyncStream<VoiceEvent> {
        lock.withLock { isFinishing = false }
        let words = line.split(separator: " ").map(String.init)
        return AsyncStream { continuation in
            let work = Task { [meter, pace, cue] in
                let voice = Task {
                    while !Task.isCancelled {
                        let now = CACurrentMediaTime()
                        meter.record(Self.level(at: now), arrived: now)
                        try await Task.sleep(for: .milliseconds(20))
                    }
                }
                defer {
                    voice.cancel()
                    meter.silence()
                }
                continuation.yield(.listening)
                var spoken = ""
                for count in words.indices {
                    if let cue { await cue() } else { try? await Task.sleep(for: pace) }
                    if Task.isCancelled || self.lock.withLock({ self.isFinishing }) { break }
                    spoken = words.prefix(count + 1).joined(separator: " ")
                    continuation.yield(.heard(.interim(spoken)))
                }
                guard !Task.isCancelled else { return }
                // Stopping early keeps what was said, as it does with a real voice.
                if !spoken.isEmpty { continuation.yield(.heard(.final(spoken))) }
                continuation.yield(.ended(.finished))
                continuation.finish()
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }

    public func finish() { lock.withLock { isFinishing = true } }

    /// The level a steady speaking voice has at a moment.
    public static func level(at time: Double) -> Double { 0.73 + 0.18 * sin(5 * time) }
}
