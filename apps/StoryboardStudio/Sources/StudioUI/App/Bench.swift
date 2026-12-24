import AppKit
import StudioArt
import StudioCore
import StudioVoice

/// Measures the real window: a minute of dictation while a slow model works, then going round the
/// screens, then doing nothing at all.
///
/// While the window can't be seen, the land is drawn at the display's rate into a texture. That measures what each
/// frame costs, and how late the main thread is for it, but not what reached a screen, so those are counted apart.
///
/// The voice is a recording, played into the same recognizer and meter a microphone feeds. The
/// model is the project's own planner, which `scripts/bench` gives models that take over a minute.
@MainActor
enum Bench {
    struct Spread: Encodable {
        let p50, p95, most: Double

        init(_ values: [Double]) {
            let sorted = values.sorted()
            func at(_ share: Double) -> Double { sorted.isEmpty ? 0 : (sorted[min(Int(Double(sorted.count) * share), sorted.count - 1)] * 100).rounded() / 100 }
            (p50, p95, most) = (at(0.5), at(0.95), at(1))
        }
    }

    struct Frames: Encodable {
        /// How many were drawn, how many of those reached a screen, and how many were missed.
        let count, onScreen, dropped: Int
        /// Between one frame and the next, in milliseconds.
        let between: Spread
        /// The main thread's part of each frame, the GPU's, and the two together.
        let encoding, drawing, cost: Spread

        /// `rate` is how many the display can show in a second.
        init(_ samples: [FrameLog.Sample], rate: Double) {
            let shown = samples.filter { $0.shown > 0 }
            let gaps = zip(shown.dropFirst(), shown).filter { !$0.isFirst && $0.isOnScreen == $1.isOnScreen }.map { ($0.shown - $1.shown) * 1000 }.filter { $0 > 0 }
            count = shown.count
            onScreen = shown.count(where: \.isOnScreen)
            dropped = gaps.reduce(0) { $0 + max(Int(($1 * rate / 1000).rounded()) - 1, 0) }
            between = Spread(gaps)
            encoding = Spread(samples.map(\.encoding))
            drawing = Spread(samples.map(\.drawing))
            cost = Spread(samples.map { $0.encoding + $0.drawing })
        }
    }

    struct Report: Encodable {
        let mac, window: String
        let displayRate, seconds: Double
        /// From the audio reaching the app to the frame that shows it being worked out, and to it being on screen.
        let audioToMeter, audioToScreen: Spread
        let dictating: Frames
        let processorShare: Double
        let words: Int
        /// Whether the recognizer and the planner were both at work for all of it. If not, it measured something easier.
        let wasHearingThroughout, wasPlannerWorkingThroughout: Bool
        let changingScreens: Frames
        let framesInThreeSecondsAtRest: Int
    }

    static func run(_ studio: Studio, window: StudioWindow, into results: URL) async {
        let arguments = CommandLine.arguments
        func value(_ flag: String, _ other: String) -> String { arguments.firstIndex(of: flag).map { arguments[$0 + 1] } ?? other }
        let seconds = Double(value("--seconds", "60")) ?? 60, audio = URL(filePath: value("--audio", "")), rate = Double(window.screen?.maximumFramesPerSecond ?? 60)

        let start = CACurrentMediaTime()
        func say(_ stage: String) { FileHandle.standardError.write(Data(String(format: "%5.1f s  %@\n", CACurrentMediaTime() - start, stage).utf8)) }

        say("Opening the project")
        // A project of the person's own, whose models are slow.
        while studio.own.planner == nil || studio.own.work != nil { try? await Task.sleep(for: .milliseconds(50)) }
        for (index, answer) in Demo.answers.enumerated() {
            studio.own.type(index)
            studio.own.typed(answer)
            studio.own.endTyping()
        }
        studio.own.sendAnswers()

        // Beside it, another idea that's being dictated.
        say("Waiting for the first words")
        let idea = Idea(microphone: { LocalListener(file: audio, loops: true) })
        studio.show(idea)
        idea.dictate(into: 0)
        while idea.brief.answers[0].text.isEmpty { try? await Task.sleep(for: .milliseconds(50)) }

        let rest = window.contentView?.land?.rehearse(at: rate)
        defer { rest?() }

        say("Dictating")
        let before = processorTime(), began = CACurrentMediaTime(), take = idea.listening?.take.id
        studio.frames.start()
        try? await Task.sleep(for: .seconds(seconds))
        let spoken = studio.frames.stop(), took = CACurrentMediaTime() - began, share = (processorTime() - before) / took
        // The same take, since one that was stopped and started again heard nothing in between.
        let wasHearing = idea.isListening && idea.listening?.take.id == take, wasWorking = studio.own.work != nil
        say("Hearing the last words")
        idea.stopListening()
        while idea.listening != nil { try? await Task.sleep(for: .milliseconds(50)) }
        say("Placing the last pins")
        await idea.pinsSettled()

        // Round the screens, each one interrupted before it has quite settled.
        say("Going round the screens")
        studio.frames.start()
        for place in [Idea.Place.map, .scene(.idea), .scene(.success), .scene(.boundaries), .capture(0), .map, .scene(.success), .map, .scene(.boundaries), .scene(.idea), .capture(0)] {
            idea.go(to: place)
            try? await Task.sleep(for: .milliseconds(650))
        }
        let changing = studio.frames.stop()

        // Then nothing.
        say("Resting")
        try? await Task.sleep(for: .seconds(2))
        studio.frames.start()
        try? await Task.sleep(for: .seconds(3))
        let resting = studio.frames.stop()

        let heard = spoken.filter { $0.heard != nil }
        let report = Report(
            mac: system("machdep.cpu.brand_string") + ", " + system("hw.model"), window: "\(Int(window.frame.width)) × \(Int(window.frame.height)) at \(Int(window.backingScaleFactor))x",
            displayRate: rate, seconds: (took * 10).rounded() / 10,
            audioToMeter: Spread(heard.map { ($0.made - $0.heard!) * 1000 }), audioToScreen: Spread(heard.filter { $0.isOnScreen && $0.shown > 0 }.map { ($0.shown - $0.heard!) * 1000 }),
            dictating: Frames(spoken, rate: rate), processorShare: (share * 1000).rounded() / 1000, words: idea.brief.answers[0].text.split(separator: " ").count,
            wasHearingThroughout: wasHearing, wasPlannerWorkingThroughout: wasWorking, changingScreens: Frames(changing, rate: rate), framesInThreeSecondsAtRest: resting.count
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try? encoder.encode(report).write(to: results)
        studio.own.close()
        exit(0)
    }

    /// Seconds of processor time this process has used, on every core.
    private static func processorTime() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ time: timeval) -> Double { Double(time.tv_sec) + Double(time.tv_usec) / 1_000_000 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    private static func system(_ name: String) -> String {
        var length = 0
        sysctlbyname(name, nil, &length, nil, 0)
        var bytes = [UInt8](repeating: 0, count: length)
        sysctlbyname(name, &bytes, &length, nil, 0)
        return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }
}
