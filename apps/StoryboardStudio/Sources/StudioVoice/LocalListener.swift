import AVFoundation
import Speech
import StudioCore

/// Dictation on this Mac, with Apple's on-device recognizer. Audio goes from the microphone to the
/// recognizer in memory and is never written down or sent anywhere.
public final class LocalListener: Listener, @unchecked Sendable {
    public let meter = Meter()
    private let locale: Locale
    private let source: any AudioSource
    private let asksPermission: Bool
    private let lock = NSLock()
    private var take: LocalTake?

    init(source: any AudioSource, locale: Locale, asksPermission: Bool = false) {
        self.source = source
        self.locale = locale
        self.asksPermission = asksPermission
    }

    /// Listens to the microphone.
    public convenience init(locale: Locale = .current) { self.init(source: MicrophoneSource(), locale: locale, asksPermission: true) }

    /// Listens to a recording, at the speed it was spoken.
    public convenience init(file: URL, loops: Bool = false, locale: Locale = Locale(identifier: "en_US")) { self.init(source: FileSource(file, loops: loops), locale: locale) }

    /// Gets recognition and the sound system ready, so the first take starts as soon as later ones do. It doesn't turn
    /// the microphone on, ask for it, or fetch a model.
    public static func warmUp(for locale: Locale = .current) async {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .authorized { _ = AVAudioEngine().inputNode }
        guard let recognizer = await Recognizer.best(for: locale) else { return }
        let analyzer = SpeechAnalyzer(modules: [recognizer.module], options: .init(priority: .utility, modelRetention: .processLifetime))
        try? await analyzer.prepareToAnalyze(in: SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [recognizer.module]))
        await analyzer.cancelAndFinishNow()
    }

    public func listen() -> AsyncStream<VoiceEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: VoiceEvent.self)
        let take = LocalTake(source: source, meter: meter, locale: locale, asksPermission: asksPermission, events: continuation)
        let previous = lock.withLock {
            defer { self.take = take }
            return self.take
        }
        previous?.cancel()
        // The person's stream going away is the same as a cancel: nothing may arrive after it.
        continuation.onTermination = { _ in take.cancel() }
        take.start()
        return stream
    }

    public func finish() {
        lock.withLock { take }?.finish()
    }
}

/// One take, from the first buffer to the last confirmed word.
private final class LocalTake: @unchecked Sendable {
    private let source: any AudioSource
    private let meter: Meter
    private let locale: Locale
    private let asksPermission: Bool
    private let events: AsyncStream<VoiceEvent>.Continuation
    private let input: AsyncStream<AnalyzerInput>
    private let feed: AsyncStream<AnalyzerInput>.Continuation
    /// Ends when the microphone is told to stop, however early that is.
    private let stopped: AsyncStream<Void>
    private let stopping: AsyncStream<Void>.Continuation
    private let lock = NSLock()
    private var work: Task<Void, Never>?
    private var isOver = false
    private var isStopped = false
    /// Whether the microphone has been asked to start, so there may be words to wait for.
    private var isHearing = false
    private var change: VoiceProblem?

    init(source: any AudioSource, meter: Meter, locale: Locale, asksPermission: Bool, events: AsyncStream<VoiceEvent>.Continuation) {
        self.source = source
        self.meter = meter
        self.locale = locale
        self.asksPermission = asksPermission
        self.events = events
        (input, feed) = AsyncStream.makeStream(of: AnalyzerInput.self)
        (stopped, stopping) = AsyncStream.makeStream(of: Void.self)
    }

    func start() {
        let work = Task(priority: .userInitiated) { await self.run() }
        lock.withLock { self.work = work }
    }

    /// Stops the microphone now. The recognizer still gets to finish the words it already has.
    func finish() {
        let mayHaveWords = lock.withLock {
            isStopped = true
            return isHearing
        }
        source.stop()
        feed.finish()
        stopping.finish()
        guard !mayHaveWords else { return }
        // It was still getting ready, and nobody is waiting for that now. A permission or a model can take minutes.
        end(.finished)
        lock.withLock { work }?.cancel()
    }

    func cancel() {
        let work = lock.withLock {
            isOver = true
            return self.work
        }
        source.stop()
        feed.finish()
        stopping.finish()
        events.finish()
        work?.cancel()
    }

    private var isWanted: Bool { !Task.isCancelled && !lock.withLock { isStopped } }

    private func end(_ ending: Ending) {
        let isFirst = lock.withLock {
            defer { isOver = true }
            return !isOver
        }
        source.stop()
        // The person and the take can end it at the same moment. Only the first closes the stream, or the second could
        // close it before the first has said how it ended.
        guard isFirst else { return }
        events.yield(.ended(ending))
        events.finish()
    }

    private func run() async {
        do {
            if asksPermission {
                guard await AVCaptureDevice.requestAccess(for: .audio) else { throw VoiceProblem.microphoneDenied }
            }
            // Someone may have stopped it while a permission or a model was being asked for. Nothing was said yet.
            guard isWanted else { return end(.finished) }
            let recognizer = try await Recognizer.make(for: locale) { self.events.yield(.preparing($0)) }
            guard isWanted else { return end(.finished) }
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [recognizer.module]) else {
                throw VoiceProblem.noSpeech(Recognizer.name(of: locale))
            }
            let analyzer = SpeechAnalyzer(modules: [recognizer.module], options: .init(priority: .userInitiated, modelRetention: .processLifetime))
            // From here on there may be words, so a stop waits for them.
            guard lock.withLock({
                isHearing = !isStopped && !isOver
                return isHearing
            }) else { return end(.finished) }
            // The meter starts with the first sound. Audio waits in the stream until the recognizer is ready for it.
            let converter = Converter(to: format)
            try source.start(into: meter) { [feed] buffer in
                if let ready = converter.convert(buffer) { feed.yield(AnalyzerInput(buffer: ready)) }
            } onChange: { [weak self] in
                guard let self else { return }
                self.lock.withLock { self.change = .inputChanged }
                self.finish()
            }
            // Whoever stopped it while it was starting found nothing to stop.
            guard isWanted else { return end(.finished) }
            events.yield(.listening)
            try await analyzer.start(inputSequence: input)
            try await listen(to: recognizer, on: analyzer)
        } catch let problem as VoiceProblem {
            end(.failed(problem))
        } catch is CancellationError {
            end(.cutShort)
        } catch {
            end(.failed(.couldNotStart(error.localizedDescription)))
        }
    }

    private func listen(to recognizer: Recognizer, on analyzer: SpeechAnalyzer) async throws {
        let confirmed = try await withThrowingTaskGroup(of: Bool.self) { group in
            group.addTask {
                try await recognizer.results { self.events.yield(.heard($0)) }
                return true
            }
            group.addTask {
                // Finishing the input ends this wait. Then the recognizer has a few seconds to confirm what it heard.
                for await _ in self.stopped {}
                let last = Task { try await analyzer.finalizeAndFinishThroughEndOfInput() }
                let limit = Task {
                    try await Task.sleep(for: .seconds(4))
                    last.cancel()
                    await analyzer.cancelAndFinishNow()
                }
                defer { limit.cancel() }
                try await last.value
                try await Task.sleep(for: .seconds(4))
                return false
            }
            defer { group.cancelAll() }
            return try await group.next() ?? false
        }
        if let change = lock.withLock({ change }) { return end(.failed(change)) }
        end(confirmed ? .finished : .cutShort)
    }
}

/// Brings the microphone's audio to the recognizer's format, on the audio thread that gave it.
private final class Converter: @unchecked Sendable {
    private let format: AVAudioFormat
    private var converter: AVAudioConverter?

    init(to format: AVAudioFormat) { self.format = format }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if converter?.inputFormat != buffer.format { converter = AVAudioConverter(from: buffer.format, to: format) }
        guard let converter else { return nil }
        // It has to answer at once, so it may start a little less exact than it could.
        converter.primeMethod = .none
        let room = AVAudioFrameCount((Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate).rounded(.up)) + 16
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: room) else { return nil }
        nonisolated(unsafe) var given = false
        nonisolated(unsafe) let source = buffer
        var problem: NSError?
        converter.convert(to: output, error: &problem) { _, status in
            if given {
                status.pointee = .noDataNow
                return nil
            }
            given = true
            status.pointee = .haveData
            return source
        }
        return problem == nil && output.frameLength > 0 ? output : nil
    }
}

/// The best on-device recognizer this Mac has for a language, with its results in one shape.
private struct Recognizer: Sendable {
    let module: any SpeechModule
    let results: @Sendable (@escaping @Sendable (Recognized) -> Void) async throws -> Void

    static func name(of locale: Locale) -> String {
        Locale(identifier: "en").localizedString(forIdentifier: locale.identifier) ?? locale.identifier
    }

    static func make(for locale: Locale, preparing: @escaping @Sendable (Double?) -> Void) async throws -> Recognizer {
        guard let recognizer = await best(for: locale) else { throw VoiceProblem.noSpeech(name(of: locale)) }
        let modules = [recognizer.module]
        switch await AssetInventory.status(forModules: modules) {
        case .installed: return recognizer
        case .unsupported: throw VoiceProblem.noSpeech(name(of: locale))
        default:
            // The system keeps the models and shares them between apps. This asks it for the language's.
            guard let request = try? await AssetInventory.assetInstallationRequest(supporting: modules) else { return recognizer }
            preparing(nil)
            let watch = Task {
                while !Task.isCancelled {
                    preparing(request.progress.fractionCompleted)
                    try await Task.sleep(for: .milliseconds(300))
                }
            }
            defer { watch.cancel() }
            do { try await request.downloadAndInstall() } catch { throw VoiceProblem.noModel(name(of: locale)) }
            return recognizer
        }
    }

    static func best(for locale: Locale) async -> Recognizer? {
        if SpeechTranscriber.isAvailable, let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) {
            let transcriber = SpeechTranscriber(locale: supported, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
            return Recognizer(module: transcriber) { hear in
                for try await result in transcriber.results { hear(words(result.text, isFinal: result.isFinal)) }
            }
        }
        if let supported = await DictationTranscriber.supportedLocale(equivalentTo: locale) {
            let transcriber = DictationTranscriber(locale: supported, contentHints: [], transcriptionOptions: [.punctuation], reportingOptions: [.volatileResults], attributeOptions: [])
            return Recognizer(module: transcriber) { hear in
                for try await result in transcriber.results { hear(words(result.text, isFinal: result.isFinal)) }
            }
        }
        return nil
    }

    private static func words(_ text: AttributedString, isFinal: Bool) -> Recognized {
        let words = String(text.characters)
        return isFinal ? .final(words) : .interim(words)
    }
}
