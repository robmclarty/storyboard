import AppKit
import StudioCore
import StudioEngine
import StudioFixtures
import SwiftUI
import Testing
@testable import StudioUI

extension InTheWindow {
@MainActor @Suite("Choosing models")
struct Settings {
    /// The settings window, over an Ollama that has what the test says.
    @MainActor private final class Window {
        let studio: Studio
        let window = Front.KeyForm(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        var isDone = false
        /// What Ollama has, or nil while it isn't running.
        var models: [Ollama.Model]?

        /// `opening` is what it has once it's been opened, when it can be.
        init(models: [Ollama.Model]?, opening: [Ollama.Model]? = nil, shell: [String: String] = [:]) async {
            self.models = models
            let name = "storyboard.studio.tests.settings"
            UserDefaults.standard.removePersistentDomain(forName: name)
            studio = Studio(defaults: UserDefaults(suiteName: name)!, demoPlanner: { DemoPlanner(pace: .zero) }, shell: { shell }, microphone: { Mouth() })
            try? await until("the shell") { self.studio.environment == shell }
            NSApplication.shared.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: NSNumber(value: true), with: "AXEnhancedUserInterface")
            window.animationBehavior = .none
            let host = SettingsView.Host(
                look: { [weak self] in Ollama(host: $0.isEmpty ? Ollama.here : $0, models: self?.models) },
                open: opening.map { opening in { [weak self] in self?.models = opening } }
            )
            window.contentViewController = NSHostingController(rootView: SettingsView(studio: studio, host: host) { [weak self] in self?.isDone = true })
            window.makeKeyAndOrderFront(nil)
        }

        /// What's in the three fields, from the top.
        var fields: [String] { Front.elements(in: window).filter { $0.role == NSAccessibility.Role.textField.rawValue }.map(\.value) }
        func says(_ text: String) -> Bool { Front.elements(in: window).contains { $0.label.contains(text) || $0.value.contains(text) } }

        /// The Return key, which is Save's.
        func save() {
            window.performKeyEquivalent(with: Front.event(.enter, in: window))
        }

        func close() {
            window.contentViewController = nil
            window.orderOut(nil)
        }
    }

    /// A shell with a `claude` command in it.
    private func shell() throws -> (environment: [String: String], folder: URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "studio-shell-\(UUID().uuidString)")
        try writeCommand("", to: folder.appending(path: "claude"))
        return (["PATH": folder.path], folder)
    }

    @Test("what this Mac has is filled in, and nothing uses it until it's saved")
    func offers() async throws {
        let shell = try shell()
        defer { try? FileManager.default.removeItem(at: shell.folder) }
        let settings = await Window(models: [.init(name: "qwen3:4b-instruct", bytes: 2_500_000_000), .init(name: "gemma4:12b", bytes: 8_100_000_000)], shell: shell.environment)
        defer { settings.close() }
        try await until("the models it found") { settings.fields == ["127.0.0.1:11434", "qwen3:4b-instruct", "opus"] }
        #expect(settings.says("Running, with 2 models") && settings.says("In your shell"))
        #expect(settings.studio.models == ModelSettings())

        settings.save()
        #expect(settings.isDone && settings.studio.models == ModelSettings(localModel: "qwen3:4b-instruct", ollamaHost: "127.0.0.1:11434", frontierModel: "opus"))
        #expect(settings.studio.models.missing(in: shell.environment).isEmpty)
    }

    @Test("a field with nothing to offer stays blank, and what's still needed is said")
    func blanks() async throws {
        let settings = await Window(models: nil)
        defer { settings.close() }
        let missing = ["a local model", "where Ollama runs", "a frontier model"].formatted(.list(type: .and))
        try await until("what's missing") { settings.says("Still needed: \(missing).") && settings.says("Not in your shell") }
        try await until("the look to end") { settings.says("Not on this Mac") }
        #expect(settings.fields == ["", "", ""])
    }

    @Test("a field that's cleared goes back to what the shell sets")
    func cleared() async throws {
        let settings = await Window(models: nil, shell: ["STORYBOARD_LOCAL_MODEL": "small", "OLLAMA_HOST": "mini.local"])
        defer { settings.close() }
        try await until("the shell's own") { settings.fields == ["mini.local", "small", ""] }
        settings.studio.use(ModelSettings(ollamaHost: " other.local ", frontierModel: "  "))
        #expect(settings.studio.models == ModelSettings(localModel: "small", ollamaHost: "other.local"))
    }

    @Test("⌘Z takes typing back in what's saved as well as what shows")
    func undo() async throws {
        let settings = await Window(models: nil, shell: ["STORYBOARD_LOCAL_MODEL": "small", "OLLAMA_HOST": "mini.local"])
        defer { settings.close() }
        try await until("the field") { Front.field("small", in: settings.window.contentView) != nil }
        let field = try #require(Front.field("small", in: settings.window.contentView))
        settings.window.makeFirstResponder(field)
        let typing = try #require(Commands.typing(in: settings.window))
        typing.insertText("large", replacementRange: NSRange(location: 0, length: 5))
        try await until("what was typed") { settings.fields == ["mini.local", "large", ""] }
        #expect(Front.choose(.letter("z"), in: settings.window, of: settings.studio))
        #expect(field.stringValue == "small")
        settings.save()
        #expect(settings.isDone && settings.studio.models.localModel == "small")
    }

    @Test("Ollama can be opened from here, and what it has is filled in once it answers")
    func opening() async throws {
        let settings = await Window(models: nil, opening: [.init(name: "qwen3:4b-instruct", bytes: 2_500_000_000)])
        defer { settings.close() }
        try await until("the way to open it") { settings.says("Not running") }
        #expect(settings.fields == ["", "", ""])
        try #require(Front.elements(in: settings.window).first { $0.label == "Open Ollama" }).press()
        try await until("its model") { settings.fields == ["127.0.0.1:11434", "qwen3:4b-instruct", ""] }
        #expect(settings.says("Running, with one model") && !settings.says("Open Ollama"))
    }

    @Test("with a project but no models, the handoff's main button chooses them, and then sends")
    func handoff() async throws {
        let settings = await Window(models: nil)
        defer { settings.close() }
        let studio = settings.studio, front = Front(studio)
        defer { front.close() }
        studio.showOwnIdea()
        for (index, text) in ["A map of tide pools.", "I find a crab.", "Never sell it."].enumerated() {
            studio.own.type(index)
            studio.own.typed(text)
            studio.own.endTyping()
        }
        var opened = 0
        studio.showSettings = { opened += 1 }
        studio.own.go(to: .handoff)
        front.settle(0.3)
        // The folder comes first, and the models can be chosen meanwhile.
        #expect(front.element("Choose folder")?.isEnabled == true && front.element("Model settings") != nil && front.element("Send answers") == nil)

        studio.own.open(DemoPlanner(pace: .zero))
        await studio.own.workSettled()
        studio.own.go(to: .handoff)
        front.settle(0.3)
        #expect(front.element("Choose models")?.isEnabled == true && front.element("Send answers") == nil && front.element("Choose folder") == nil)
        #expect(front.elements.contains { $0.value.contains("Still needed: a local model") || $0.label.contains("Still needed: a local model") })

        studio.use(ModelSettings(localModel: "test", ollamaHost: "localhost", frontierModel: "opus"))
        front.settle(0.3)
        #expect(front.element("Send answers") != nil && front.element("Choose models") == nil && front.element("Model settings") != nil)
        #expect(opened == 0)
    }
}
}
