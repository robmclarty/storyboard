import AppKit
import ScreenCaptureKit
import StudioArt
import StudioCore
import StudioEngine
import StudioVoice
import SwiftUI
import Synchronization
import UniformTypeIdentifiers

/// Pictures of the real window in each state, made without a microphone, a model or a clock.
///
/// They're for holding against the drawings in `docs/specs/studio/`, whose names the first eight
/// share. Each is reached the way a person reaches it, through the same model.
@MainActor
enum Shots {
    struct Shot {
        let name: String
        var still = RootView.Still(time: Moment.drawn)
        let arrange: @MainActor (Stage) async -> Void
    }

    enum Moment { static let drawn = 3.7 }

    /// The window and what it shows.
    @MainActor
    final class Stage {
        var studio: Studio
        init(_ studio: Studio) { self.studio = studio }
        var idea: Idea { studio.idea }

        func fresh() async {
            studio = Shots.studio()
            await studio.demo.workSettled()
        }

        func answer(_ texts: [String]) async {
            for (index, text) in texts.enumerated() where !text.isEmpty {
                idea.type(index)
                idea.typed(text)
                idea.endTyping()
            }
            await idea.pinsSettled()
        }

        func showOwn(_ texts: [String]) async {
            await fresh()
            studio.showOwnIdea()
            await answer(texts)
        }
    }

    /// The eight drawings, in the order one interview goes through them.
    static let drawings: [Shot] = [
        // The drawing's moment: the voice partway through a word, and the hills up with it.
        Shot(name: "capture", still: .init(time: Moment.drawn, wind: .steady(0.73 + 0.18 * sin(5 * Moment.drawn)))) { stage in
            stage.idea.listen(.answer(0), after: "", with: Held(Demo.answers[0]))
            while stage.idea.brief.answers[0].text != Demo.answers[0] { await Task.yield() }
            await stage.idea.pinsSettled()
        },
        Shot(name: "map") { stage in
            stage.idea.giveUpSilently()
            await stage.answer(Demo.answers)
            stage.idea.go(to: .map)
        },
        Shot(name: "idea") { $0.idea.go(to: .scene(.idea)) },
        Shot(name: "success") { $0.idea.go(to: .scene(.success)) },
        Shot(name: "correct", still: .init(time: 2.7)) { stage in
            let answer = stage.idea.brief.answers[1]
            if let time = answer.phrases.first(where: { $0.kind == .time }) { stage.idea.select(time.span, in: 1) }
            stage.idea.correct()
            stage.idea.giveUpSilently()
            stage.idea.correcting?.phase = .reviewing
            stage.idea.typedCorrection(Demo.spokenCorrection)
        },
        Shot(name: "limits") { stage in
            stage.idea.useCorrection()
            await stage.idea.pinsSettled()
            stage.idea.go(to: .scene(.boundaries))
        },
        Shot(name: "proof") { stage in
            stage.idea.go(to: .handoff)
            stage.idea.sendAnswers()
            await stage.idea.workSettled()
            stage.idea.passChunk()
            await stage.idea.workSettled()
        },
        Shot(name: "written", still: .init(time: 5, wind: .steady(0.48))) { stage in
            stage.idea.write()
            await stage.idea.workSettled()
        },
    ]

    /// The states the drawings leave out.
    static let others: [Shot] = [
        Shot(name: "handoff") { stage in
            await stage.fresh()
            await stage.answer(Demo.answers)
            stage.idea.go(to: .handoff)
        },
        Shot(name: "review") { stage in
            stage.idea.sendAnswers()
            await stage.idea.workSettled()
        },
        Shot(name: "remark") { stage in
            stage.idea.startRemark()
            stage.idea.typedRemark("Make it two Saturdays.")
        },
        Shot(name: "empty") { await $0.showOwn([]) },
        Shot(name: "typing") { stage in
            await stage.showOwn(["A practice tool for guitarists. They mark a difficult phrase and hear it again."])
            stage.idea.type(0)
        },
        Shot(name: "open-map") { stage in
            await stage.showOwn(["A practice tool for guitarists. They mark a difficult phrase and hear it again.", "", ""])
            stage.idea.go(to: .capture(2))
            stage.idea.skip()
            stage.idea.go(to: .map)
        },
        Shot(name: "music-idea") { stage in
            await stage.showOwn([
                "A practice tool for guitarists. They mark a difficult phrase on a waveform and hear it again.",
                "A marked phrase plays back twice without touching the screen. I’d give it three evenings.",
                "It must never share a recording without asking, and never delete a take.",
            ])
            stage.idea.go(to: .scene(.idea))
        },
        Shot(name: "music-success") { $0.idea.go(to: .scene(.success)) },
        Shot(name: "music-limits") { $0.idea.go(to: .scene(.boundaries)) },
        Shot(name: "own-handoff") { $0.idea.go(to: .handoff) },
        Shot(name: "list") { stage in
            stage.studio.showsMapAsList = true
            stage.idea.go(to: .map)
        },
    ]

    /// Settings that start empty and are nobody's.
    static func settings(_ name: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    static func studio() -> Studio {
        // Settings of its own, so a picture never depends on the person's, and never changes them.
        let studio = Studio(defaults: settings("storyboard.studio.shots"), demoPlanner: { DemoPlanner(pace: .zero) }, shell: { [:] }, microphone: { Held("") })
        studio.reducesMotion = true
        return studio
    }

    static func run(into folder: URL) {
        let app = NSApplication.shared, arguments = CommandLine.arguments
        app.setActivationPolicy(.accessory)
        let launch = Launch(arguments), names = arguments.firstIndex(of: "--state").map { arguments[$0 + 1].split(separator: ",").map(String.init) }
        let scale = arguments.firstIndex(of: "--text").flatMap { Double(arguments[$0 + 1]) } ?? 1
        let window = StudioWindow(isReference: true)
        if let size = launch.size { window.setContentSize(size) }
        window.level = .floating
        window.center()
        Task {
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try await take(drawings, names, window, scale, folder)
                try await take(others, names, window, scale, folder)
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("Couldn’t take the pictures: \(error)\n".utf8))
                exit(1)
            }
        }
        app.run()
    }

    /// Goes through every state in order, since each starts from the one before, and keeps the ones asked for.
    private static func take(_ shots: [Shot], _ names: [String]?, _ window: StudioWindow, _ scale: Double, _ folder: URL) async throws {
        guard names == nil || shots.contains(where: { names!.contains($0.name) }) else { return }
        let stage = Stage(studio())
        await stage.studio.demo.workSettled()
        for shot in shots {
            await shot.arrange(stage)
            while stage.studio.textScale < scale { stage.studio.resizeText(1) }
            window.fill(with: RootView(studio: stage.studio, still: shot.still))
            window.orderFrontRegardless()
            guard names?.contains(shot.name) ?? true else { continue }
            // Long enough for the land's first frame and for text to be laid out.
            try await Task.sleep(for: .milliseconds(450))
            guard let picture = await picture(of: window) else { throw NoPicture(name: shot.name) }
            try write(picture, to: folder.appending(path: "\(shot.name).png"))
            print(shot.name)
        }
    }

    private struct NoPicture: Error { let name: String }

    /// Whether the system is putting windows on a screen. A locked Mac isn't.
    private static var isComposited = true

    /// The window as the system composites it, or put together here when the system won't.
    static func picture(of window: NSWindow) async -> CGImage? {
        if isComposited, let picture = await composited(window) { return picture }
        isComposited = false
        return window.contentView.flatMap { Still.image(of: $0, pixels: 2) }
    }

    /// The system can lose a request without ever answering it, so each gets a few seconds and there are three.
    private static func composited(_ window: NSWindow) async -> CGImage? {
        for _ in 0..<3 {
            let answers = AsyncStream<CGImage?>.makeStream()
            let asking = Task { @MainActor in answers.continuation.yield(try? await ask(for: window)) }
            let limit = Task {
                try? await Task.sleep(for: .seconds(4))
                answers.continuation.yield(nil)
            }
            var first = answers.stream.makeAsyncIterator()
            let picture = await first.next() ?? nil
            asking.cancel()
            limit.cancel()
            if let picture { return picture }
            try? await Task.sleep(for: .milliseconds(300))
        }
        return nil
    }

    /// An app can always see its own windows, so this needs no permission.
    private static func ask(for window: NSWindow) async throws -> CGImage? {
        let content = try await SCShareableContent.currentProcess
        guard let shared = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else { return nil }
        let settings = SCStreamConfiguration(), pixels = window.backingScaleFactor
        settings.width = Int(window.frame.width * pixels)
        settings.height = Int(window.frame.height * pixels)
        settings.showsCursor = false
        settings.ignoreShadowsSingleWindow = true
        settings.captureResolution = .best
        // The drawings are in sRGB, whatever the display is.
        settings.colorSpaceName = CGColorSpace.sRGB
        return try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: shared), configuration: settings)
    }

    static func write(_ image: CGImage, to file: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}

/// Hears one thing at once and goes on listening until it's stopped.
private final class Held: Listener {
    let meter = Meter()
    private let words: String
    private let events = Mutex<AsyncStream<VoiceEvent>.Continuation?>(nil)

    init(_ words: String) { self.words = words }

    func listen() -> AsyncStream<VoiceEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: VoiceEvent.self)
        continuation.yield(.listening)
        if !words.isEmpty { continuation.yield(.heard(.final(words))) }
        events.withLock { $0 = continuation }
        return stream
    }

    func finish() {
        let events = events.withLock { $0 }
        events?.yield(.ended(.finished))
        events?.finish()
    }
}
