import AppKit
import Observation
import StudioArt
import StudioCore
import StudioEngine
import StudioVoice
import SwiftUI

/// The app: the demo, the person's own idea, and the settings both are shown with.
@MainActor @Observable
public final class Studio {
    public private(set) var demo: Idea
    public private(set) var own: Idea
    public private(set) var isShowingDemo: Bool
    /// What the window shows.
    public var idea: Idea { isShowingDemo ? demo : own }
    /// Whether there's an idea to go back to from the demo.
    public var hasOwnIdea: Bool { own.brief.hasContent || own.planner != nil }

    public var showsMapAsList = false
    /// Where a correction leaves room for the voice's bars.
    var correctionTrace: CGRect?
    /// Where the question on the capture screen ends, which its pins stay under.
    var questionEnd = 0.0
    /// Holds everything still whatever the system says, for testing.
    @ObservationIgnored var reducesMotion = false
    /// How much bigger the person wants the words.
    public private(set) var textScale: Double
    public private(set) var models: ModelSettings
    /// The keys and paths the person's shell sets up. Until it has answered, this process's own.
    public private(set) var environment = ProcessInfo.processInfo.environment

    /// Asks something that has to be answered before going on, and gives whether they agreed.
    @ObservationIgnored var confirm: (_ title: String, _ detail: String, _ action: String) async -> Bool = { _, _, _ in true }
    /// Asks which folder a plan is for.
    @ObservationIgnored var pickFolder: () async -> URL? = { nil }
    /// Asks which folder an export goes into.
    @ObservationIgnored var pickExportFolder: () async -> URL? = { nil }
    @ObservationIgnored var showSettings: () -> Void = {}
    @ObservationIgnored var showExport: (Idea) -> Void = { _ in }

    @ObservationIgnored let thumbnails = Thumbnails()
    /// Measures frames for the benchmark.
    @ObservationIgnored let frames = FrameLog()
    /// Asking the planner about a written plan before its export opens.
    @ObservationIgnored private var recalling: Task<Void, Never>?
    /// Whether that's under way, which can take as long as the plan's check. The button that was pressed says so.
    public private(set) var isCheckingPlan = false
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let shell: Task<[String: String], Never>
    @ObservationIgnored private let demoPace: Duration
    @ObservationIgnored private let demoPlanner: () -> any Planner
    @ObservationIgnored private let microphone: @MainActor () -> any Listener

    static let textScales = [1.0, 1.15, 1.3, 1.5, 1.75]
    private enum Key {
        static let models = "models", textScale = "textScale", hasSeenDemo = "hasSeenDemo"
    }

    public init(
        defaults: UserDefaults = .standard, demoPace: Duration = .milliseconds(230), demoPlanner: @escaping () -> any Planner = { DemoPlanner() }, shell: @escaping @Sendable () async -> [String: String] = { await LoginShell.environment() },
        microphone: @escaping @MainActor () -> any Listener = { LocalListener() }
    ) {
        self.defaults = defaults
        self.demoPace = demoPace
        self.demoPlanner = demoPlanner
        self.microphone = microphone
        let shell = Task { await shell() }
        self.shell = shell
        let scale = defaults.double(forKey: Key.textScale)
        textScale = Self.textScales.contains(scale) ? scale : 1
        models = ModelSettings(environment: ProcessInfo.processInfo.environment, chosen: defaults.dictionary(forKey: Key.models) as? [String: String] ?? [:])
        demo = Idea(isDemo: true, demoPace: demoPace)
        own = Idea(microphone: microphone)
        // The example shows what this is once. After that it's a menu away.
        isShowingDemo = !defaults.bool(forKey: Key.hasSeenDemo)
        settle(demo)
        settle(own)
        demo.open(demoPlanner())
        Task {
            environment = await shell.value
            models = ModelSettings(environment: environment, chosen: chosenModels)
        }
    }

    private func settle(_ idea: Idea) {
        idea.voiceOver = { text, waits in
            var words = AttributedString(text)
            words.accessibilitySpeechAnnouncementPriority = waits ? .low : .default
            AccessibilityNotification.Announcement(words).post()
        }
        if !idea.isDemo { idea.missingSettings = { [weak self] in self.map { $0.models.missing(in: $0.environment) } ?? [] } }
    }

    // MARK: Going between ideas

    /// Starts the example from its first word.
    public func playDemo() {
        afterLeavingExport("Play the example?", action: "Play Example") { $0.startDemo() }
    }

    private func startDemo() {
        idea.suspend()
        demo.close()
        demo = Idea(isDemo: true, demoPace: demoPace)
        settle(demo)
        demo.open(demoPlanner())
        isShowingDemo = true
        defaults.set(true, forKey: Key.hasSeenDemo)
        Task {
            // Its questions are in place by then, so the first word isn't lost to them.
            await demo.workSettled()
            demo.playDemo()
        }
    }

    /// Goes back from the example to the person's own idea, once the example's export sheet can go.
    public func goBackToOwnIdea() {
        afterLeavingExport("Go back to your idea?", action: "Go Back") { $0.showOwnIdea() }
    }

    public func showOwnIdea() {
        idea.suspend()
        isShowingDemo = false
        defaults.set(true, forKey: Key.hasSeenDemo)
    }

    /// Shows an idea in the example's place, to be measured.
    func show(_ idea: Idea) {
        demo.close()
        demo = idea
        isShowingDemo = true
    }

    /// An empty session, with the microphone off. Whatever would be lost is asked about first.
    public func newIdea() {
        afterLeavingExport("Start a new idea?", action: "Start New Idea") { $0.startNewIdea() }
    }

    private func startNewIdea() {
        guard hasOwnIdea else { return showOwnIdea() }
        // Quiet while it asks. An export sheet stays until they agree, so Cancel leaves it as it was.
        idea.stopListening()
        idea.stopReading()
        Task {
            guard await mayLeaveOwn("Start a new idea?", action: "Start New Idea") else { return }
            own.close()
            own = Idea(microphone: microphone)
            settle(own)
            showOwnIdea()
        }
    }

    /// Whether the person's own idea can go. Nothing asks when nothing would be lost.
    func mayLeaveOwn(_ title: String, action: String) async -> Bool {
        if own.work != nil {
            return await confirm(title, "The planner is still working on “\(own.name)”, and this stops it. What it has finished is kept in the project.", action)
        }
        guard own.hasUnsent else { return true }
        return await confirm(title, "Your answers to “\(own.name)” haven’t been sent, and they’re only kept while the app is open.", action)
    }

    /// Does `then` once the export sheet can go. It asks first only when the person corrected something in it, since
    /// those words are kept nowhere else. If they cancel, the sheet stays as it was.
    private func afterLeavingExport(_ title: String, action: String, _ then: @escaping @MainActor (Studio) -> Void) {
        let idea = idea
        guard let exporting = idea.exporting, exporting.isCorrected else { return then(self) }
        Task {
            guard await confirm(title, "Your corrections in the export for Runciter haven’t been exported, and they’re only kept while it’s open.", action) else { return }
            // Only what they were asked about goes. A sheet that has closed or changed since then is left to them.
            guard idea === self.idea, idea.exporting == exporting else { return }
            then(self)
        }
    }

    // MARK: Projects

    public func chooseProject() {
        afterLeavingExport("Open another project?", action: "Choose Folder") { studio in
            studio.idea.suspend()
            Task { if let folder = await studio.pickFolder() { await studio.open(folder) } }
        }
    }

    /// Opens a folder that came from Finder, the Dock or a drop on the window, once the export sheet can go.
    public func openFromElsewhere(_ folder: URL) {
        afterLeavingExport("Open “\(folder.lastPathComponent)”?", action: "Open") { studio in
            Task { await studio.open(folder) }
        }
    }

    /// Takes a folder's session, or gets one ready to start there.
    public func open(_ project: URL) async {
        // The same folder comes with a slash on the end from some places and without from others.
        let project = URL(filePath: project.standardizedFileURL.path, directoryHint: .isDirectory)
        // Answers that have gone to a planner belong to that project, so another folder gets a new idea.
        if own.isSent, own.project != project {
            guard await mayLeaveOwn("Open “\(project.lastPathComponent)”?", action: "Open") else { return }
            own.close()
            own = Idea(microphone: microphone)
            settle(own)
        }
        let idea = own
        showOwnIdea()
        do { idea.open(try await planner(for: project)) } catch { idea.problem = .init(text: Self.message(error)) }
    }

    private func planner(for project: URL) async throws -> CLIPlanner {
        let environment = await settledEnvironment()
        return CLIPlanner(engine: try await Engine.locate(environment: environment), project: project, environment: environment.merging(models.variables) { _, chosen in chosen })
    }

    private static func message(_ error: any Error) -> String { (error as? PlannerProblem)?.message ?? error.localizedDescription }

    private func settledEnvironment() async -> [String: String] {
        environment = await shell.value
        models = ModelSettings(environment: environment, chosen: chosenModels)
        return environment
    }

    // MARK: Runciter

    /// Shows what Runciter would get. Nothing is written until the person confirms that and then chooses a folder.
    /// A plan this has no record of is asked about again first, each time, so the reason it was refused is today's.
    public func openExport() {
        let idea = idea
        guard idea.exporting == nil, recalling == nil else { return }
        idea.suspend()
        guard idea.needsRecall else { return present(idea) }
        isCheckingPlan = true
        recalling = Task {
            await idea.recallIfNeeded()
            recalling = nil
            isCheckingPlan = false
            // Only over the idea that's still showing.
            if idea === self.idea { present(idea) }
        }
    }

    /// Closes the export sheet by its Cancel or Escape, asking first when something in it was corrected.
    public func cancelExport() {
        afterLeavingExport("Close the export?", action: "Close Export") { $0.idea.cancelExport() }
    }

    private func present(_ idea: Idea) {
        idea.startExport()
        if idea.exporting != nil { showExport(idea) }
    }

    /// Waits for the planner to answer about a plan this had no record of. Tests use it.
    func exportSettled() async { await recalling?.value }

    /// Writes what the person confirmed, once they've said where.
    func export(_ confirmed: String, from idea: Idea) {
        Task { if let folder = await pickExportFolder() { idea.export(confirmed, into: folder) } }
    }

    // MARK: Settings

    private var chosenModels: [String: String] { defaults.dictionary(forKey: Key.models) as? [String: String] ?? [:] }

    public func openSettings() { showSettings() }

    /// Keeps the choice, and gives it to the project that's open.
    public func use(_ settings: ModelSettings) {
        guard settings != models else { return }
        defaults.set(settings.variables, forKey: Key.models)
        // A field left blank goes back to what the shell sets.
        models = ModelSettings(environment: environment, chosen: chosenModels)
        guard let project = own.project else { return }
        let idea = own
        Task {
            do { idea.use(try await planner(for: project)) } catch { idea.problem = .init(text: Self.message(error)) }
        }
    }

    public func resizeText(_ step: Int) {
        let now = Self.textScales.firstIndex(of: textScale) ?? 0
        textScale = step == 0 ? 1 : Self.textScales[min(max(now + step, 0), Self.textScales.count - 1)]
        defaults.set(textScale, forKey: Key.textScale)
    }

    // MARK: Elsewhere on the Mac

    public func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") { NSWorkspace.shared.open(url) }
    }

    /// The person's own words, to paste anywhere.
    public func copyAnswers() {
        copy(Idea.transcript(idea.brief))
        idea.say("Copied your answers", canUndo: false)
    }

    /// What they wrote here that was never sent, after another client's answers took its place.
    public func copyUnsent() {
        guard let words = idea.takeUnsent() else { return }
        copy(words)
        idea.say("Copied what wasn’t sent", canUndo: false)
    }

    public func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    public func reveal(_ path: String) { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path)]) }
}
