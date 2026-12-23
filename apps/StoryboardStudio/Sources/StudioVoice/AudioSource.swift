import AVFoundation
import QuartzCore

/// Where a take's audio comes from. No source keeps any of it.
protocol AudioSource: Sendable {
    /// Starts giving buffers to recognize, and tells `meter` how loud each moment is. `onChange` says the input went away.
    func start(into meter: Meter, onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void, onChange: @escaping @Sendable () -> Void) throws
    /// Stops, and leaves the meter silent.
    func stop()
}

/// The Mac's microphone. Starting one can take a few hundred milliseconds, so it's never done on the main thread.
final class MicrophoneSource: AudioSource, @unchecked Sendable {
    private let queue = DispatchQueue(label: "studio.microphone", qos: .userInitiated)
    private var engine: AVAudioEngine?
    private var observer: NSObjectProtocol?
    private var meter: Meter?

    func start(into meter: Meter, onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void, onChange: @escaping @Sendable () -> Void) throws {
        try queue.sync {
            let engine = AVAudioEngine(), input = engine.inputNode, format = input.outputFormat(forBus: 0)
            guard format.channelCount > 0, format.sampleRate > 0 else { throw VoiceProblem.noMicrophone }
            // The recognizer's audio comes a tenth of a second at a time, which is the least a tap gives. That's soon
            // enough for words and too late for hills, so the meter hears each few milliseconds as the hardware does.
            // This runs on the hardware's own thread: it works out one number, stores it, and never waits.
            let ear = AVAudioSinkNode { _, frames, audio in
                let first = audio.pointee.mBuffers
                if let samples = first.mData?.assumingMemoryBound(to: Float.self) {
                    meter.record(Meter.level(of: samples, count: Int(frames), stride: Int(max(first.mNumberChannels, 1))), arrived: CACurrentMediaTime())
                }
                return noErr
            }
            engine.attach(ear)
            engine.connect(input, to: ear, format: format)
            input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: format) { buffer, _ in onBuffer(buffer) }
            self.engine = engine
            self.meter = meter
            observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { _ in onChange() }
            engine.prepare()
            do { try engine.start() } catch {
                tearDown()
                throw VoiceProblem.couldNotStart(error.localizedDescription)
            }
        }
    }

    func stop() { queue.async { self.tearDown() } }

    private func tearDown() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        // Only once nothing is left to write to it.
        meter?.silence()
        meter = nil
    }
}

/// An audio file played into recognition at the speed it was spoken, for tests and measurements.
/// After the file it goes on in silence, as a microphone would in a quiet room.
final class FileSource: AudioSource, @unchecked Sendable {
    private let file: URL
    private let loops: Bool
    private let queue = DispatchQueue(label: "studio.audio-file", qos: .userInitiated)
    private var timer: DispatchSourceTimer?
    private var meter: Meter?

    init(_ file: URL, loops: Bool = false) {
        self.file = file
        self.loops = loops
    }

    func start(into meter: Meter, onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void, onChange: @escaping @Sendable () -> Void) throws {
        let audio = try AVAudioFile(forReading: file)
        let format = audio.processingFormat
        let step = AVAudioFrameCount(format.sampleRate / 50)
        let loops = loops
        let source = audio
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(20), leeway: .milliseconds(1))
        timer.setEventHandler {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: step) else { return }
            if source.framePosition >= source.length, loops { source.framePosition = 0 }
            if source.framePosition < source.length {
                guard (try? source.read(into: buffer, frameCount: step)) != nil, buffer.frameLength > 0 else { return }
            } else {
                buffer.frameLength = step
                for channel in 0..<Int(format.channelCount) { buffer.floatChannelData?[channel].update(repeating: 0, count: Int(step)) }
            }
            meter.record(Meter.level(of: buffer), arrived: CACurrentMediaTime())
            onBuffer(buffer)
        }
        queue.sync {
            self.timer = timer
            self.meter = meter
        }
        timer.resume()
    }

    func stop() {
        queue.async { [self] in
            timer?.cancel()
            timer = nil
            meter?.silence()
            meter = nil
        }
    }
}
