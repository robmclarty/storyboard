import Accelerate
import AVFoundation
import Synchronization

/// How loud the voice is, written by the audio thread and read by whatever draws it.
///
/// Neither side ever waits for the other, so a slow frame can't hold up audio and a busy planner
/// can't hold up the meter.
public final class Meter: Sendable {
    public struct Reading: Sendable, Equatable {
        /// 0 for silence to 1 for loud.
        public var level: Double = 0
        /// When the audio arrived, on `CACurrentMediaTime`'s clock.
        public var arrived: Double = 0

        public init(level: Double = 0, arrived: Double = 0) {
            self.level = level
            self.arrived = arrived
        }
    }

    /// Both halves of a reading, swapped whole. The audio hardware's own thread writes here, and it may not take a lock.
    private let reading = Atomic(WordPair(first: 0, second: 0))

    public init() {}

    public var latest: Reading {
        let pair = reading.load(ordering: .acquiring)
        return Reading(level: Double(bitPattern: UInt64(pair.first)), arrived: Double(bitPattern: UInt64(pair.second)))
    }

    public func record(_ level: Double, arrived: Double) {
        reading.store(WordPair(first: UInt(min(max(level, 0), 1).bitPattern), second: UInt(arrived.bitPattern)), ordering: .releasing)
    }

    public func silence() { reading.store(WordPair(first: 0, second: 0), ordering: .releasing) }

    /// Maps the useful range of a voice, −60 to −12 dBFS, onto 0 to 1.
    static func level(of samples: UnsafePointer<Float>, count: Int, stride: Int = 1) -> Double {
        guard count > 0 else { return 0 }
        var rms: Float = 0
        vDSP_rmsqv(samples, vDSP_Stride(stride), &rms, vDSP_Length(count))
        let decibels = 20 * log10(Double(max(rms, 0.000_01)))
        return min(max((decibels + 60) / 48, 0), 1)
    }

    static func level(of buffer: AVAudioPCMBuffer) -> Double {
        buffer.floatChannelData.map { level(of: $0[0], count: Int(buffer.frameLength), stride: buffer.stride) } ?? 0
    }
}
