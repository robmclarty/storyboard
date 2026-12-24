import AppKit
import StudioCore
import StudioVoice
import SwiftUI
import UniformTypeIdentifiers

/// How the app was asked to start. Without arguments it starts as it does from the Finder.
struct Launch {
    /// Writes a picture of each state here and quits.
    var shots: URL?
    /// Measures a minute of dictation, writes the results here and quits.
    var bench: URL?
    /// Draws the app's icon here and quits.
    var icon: URL?
    var project: URL?
    var size: CGSize?
    var reducesMotion = false

    init(_ arguments: [String]) {
        func value(_ flag: String) -> String? { arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil } }
        shots = value("--shots").map { URL(filePath: $0) }
        bench = value("--bench").map { URL(filePath: $0) }
        icon = value("--icon").map { URL(filePath: $0) }
        project = value("--project").map { URL(filePath: $0) }
        size = value("--size").flatMap { text in
            let parts = text.split(separator: "x").compactMap { Double($0) }
            return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
        }
        reducesMotion = arguments.contains("--reduce-motion")
    }
}

/// Starts the app and keeps its one window.
@MainActor
public final class StudioApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let launch: Launch
    private let studio: Studio
    private var window: StudioWindow?
    private var settings: NSWindow?

    /// A test gives a studio of its own.
    init(_ launch: Launch, studio: Studio? = nil) {
        self.launch = launch
        // Measuring leaves the person's own settings alone.
        self.studio = studio ?? (launch.bench == nil ? Studio() : Studio(defaults: Shots.settings("storyboard.studio.bench")))
        super.init()
        if launch.reducesMotion { self.studio.reducesMotion = true }
    }

    public static func main() {
        let arguments = CommandLine.arguments
        if (arguments.contains("--bench") || arguments.contains("--shots")),
           ProcessInfo.processInfo.environment["RUN_GUI_TESTS"] != "1" {
            FileHandle.standardError.write(Data("Visible Studio tests require RUN_GUI_TESTS=1.\n".utf8))
            exit(2)
        }
        let launch = Launch(arguments), app = NSApplication.shared
        if let folder = launch.shots { return Shots.run(into: folder) }
        if let folder = launch.icon {
            do { return try Icon.write(to: folder) } catch {
                FileHandle.standardError.write(Data("Couldn’t draw the icon: \(error)\n".utf8))
                exit(1)
            }
        }
        let delegate = StudioApp(launch)
        app.delegate = delegate
        // Measuring keeps out of the Dock and ⌘-Tab, so nothing brings it forward to take a key.
        app.setActivationPolicy(launch.bench == nil ? .regular : .accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    // MARK: Starting

    public func applicationWillFinishLaunching(_ notification: Notification) { NSApp.mainMenu = Commands.menu(for: studio) }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        let window = openWindow()
        if launch.bench == nil { NSApp.activate() }

        if let project = launch.project {
            Task { await studio.open(project) }
        } else if studio.isShowingDemo {
            // The example shows what this is, once.
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                if studio.isShowingDemo, !studio.demo.brief.hasContent { studio.playDemo() }
            }
        }
        if let results = launch.bench {
            Task { await Bench.run(studio, window: window, into: results) }
        } else {
            Task.detached(priority: .utility) { await LocalListener.warmUp() }
        }
    }

    /// Opens the one window, which every question and panel then opens over.
    func openWindow() -> StudioWindow {
        connect()
        let window = StudioWindow(isReference: false)
        window.delegate = self
        window.onKey = { [studio] in studio.press($0) }
        window.fill(with: Shell(studio: studio, window: window))
        if let size = launch.size {
            window.setContentSize(size)
            window.center()
        } else {
            window.center()
            window.setFrameAutosaveName("Studio")
        }
        self.window = window
        if launch.bench == nil {
            window.makeKeyAndOrderFront(nil)
        } else {
            // In view, without taking a key or a click from whatever they're doing. Either could stop the dictation.
            // A click goes to the window behind it, which would come forward and cover it.
            window.ignoresMouseEvents = true
            window.level = .floating
            // Over an app that fills the screen too, since out of sight nothing says when a frame was shown.
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.orderFrontRegardless()
        }
        window.placeButtons()
        return window
    }

    private func connect() {
        studio.confirm = { [weak self] title, detail, action in
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = detail
            alert.addButton(withTitle: action).hasDestructiveAction = true
            alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
            guard let window = self?.window else { return false }
            // The Dock can ask from behind other apps, or with the window closed. It comes back and shows what would be lost.
            NSApp.activate()
            if window.isMiniaturized { window.deminiaturize(nil) } else { window.makeKeyAndOrderFront(nil) }
            // Over the export sheet while it's open, which is what it asks about. Over the window it would wait for that sheet to close.
            return await alert.beginSheetModal(for: window.attachedSheet ?? window) == .alertFirstButtonReturn
        }
        studio.pickFolder = { [weak self] in await Self.pickFolder("Choose the project folder the plan is for.", "Choose", over: self?.window) }
        studio.pickExportFolder = { [weak self] in await Self.pickFolder("Choose where the new folder goes.", "Export Here", over: self?.window?.attachedSheet) }
        studio.showSettings = { [weak self] in self?.openSettings() }
        studio.showExport = { [weak self] idea in self?.window?.showExport(of: idea, onExport: { self?.studio.export($0, from: idea) }, onCancel: { self?.studio.cancelExport() }) }
    }

    private static func pickFolder(_ message: String, _ prompt: String, over window: NSWindow?) async -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = message
        panel.prompt = prompt
        guard let window else { return nil }
        return await panel.beginSheetModal(for: window) == .OK ? panel.url : nil
    }

    private func openSettings() {
        let window = settings ?? {
            let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Settings"
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .darkAqua)
            return window
        }()
        settings = window
        // Its height follows what it has to say.
        window.contentViewController = NSHostingController(rootView: SettingsView(studio: studio) { [weak window] in window?.close() })
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
    }

    /// A folder dropped on the icon, or named by `open -a`.
    public func application(_ application: NSApplication, open urls: [URL]) {
        if let folder = urls.first(where: \.hasDirectoryPath) { studio.openFromElsewhere(folder) }
    }

    // MARK: Leaving

    /// Nothing hears anyone who has gone somewhere else.
    public func applicationDidResignActive(_ notification: Notification) { if launch.bench == nil { studio.own.leaveFront() } }
    public func applicationDidBecomeActive(_ notification: Notification) { studio.own.returnToFront() }

    /// Closing the window keeps the words. The Dock brings them back.
    public func windowWillClose(_ notification: Notification) { studio.idea.suspend() }
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { window?.makeKeyAndOrderFront(nil) }
        return true
    }

    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        studio.idea.suspend()
        guard studio.own.hasUnsent || studio.own.work != nil else { return .terminateNow }
        Task {
            let mayGo = await studio.mayLeaveOwn("Quit Storyboard Studio?", action: "Quit")
            if mayGo { studio.own.close() }
            sender.reply(toApplicationShouldTerminate: mayGo)
        }
        return .terminateLater
    }

    // MARK: The window

    public func windowDidResize(_ notification: Notification) { window?.placeButtons() }
    public func windowDidExitFullScreen(_ notification: Notification) { window?.placeButtons() }
    public func windowDidBecomeKey(_ notification: Notification) { window?.placeButtons() }
}

/// The window's contents, with the header measured for the window's own buttons.
private struct Shell: View {
    let studio: Studio
    weak var window: StudioWindow?
    @State private var isFullScreen = false

    var body: some View {
        RootView(studio: studio, inset: isFullScreen ? 0 : StudioWindow.inset)
            .onGeometryChange(for: Double.self) { Layout($0.size).unit * 72 } action: { window?.headerHeight = $0 }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) { _ in isFullScreen = true }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.willExitFullScreenNotification)) { _ in isFullScreen = false }
            .dropDestination(for: URL.self) { urls, _ in
                guard let folder = urls.first(where: \.hasDirectoryPath) else { return false }
                Task { @MainActor in studio.openFromElsewhere(folder) }
                return true
            }
    }
}
