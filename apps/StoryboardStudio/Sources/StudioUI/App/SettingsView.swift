import StudioArt
import StudioEngine
import SwiftUI

/// Which models read the answers. What this Mac has is filled in for the person to save, and keys are only ever looked for,
/// never asked for or kept.
struct SettingsView: View {
    let studio: Studio
    let host: Host
    let onDone: () -> Void
    @State private var models: ModelSettings
    /// What the last look found, or nil while one is under way.
    @State private var ollama: Ollama?
    @State private var hasOffered = false
    @State private var isOpening = false

    /// How Ollama is reached from here. Tests have one of their own.
    struct Host {
        /// Asks the one at an address what it has.
        var look: (String) async -> Ollama = Ollama.look
        /// Opens the one on this Mac out of the way, when it's installed.
        var open: (() async -> Void)?

        @MainActor static func mac() -> Host {
            let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.electron.ollama")
            return Host(open: app.map { app in
                {
                    let quietly = NSWorkspace.OpenConfiguration()
                    quietly.activates = false
                    quietly.hides = true
                    _ = try? await NSWorkspace.shared.openApplication(at: app, configuration: quietly)
                }
            })
        }
    }

    init(studio: Studio, host: Host = .mac(), onDone: @escaping () -> Void) {
        self.studio = studio
        self.host = host
        self.onDone = onDone
        _models = State(initialValue: studio.models)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Section {
                    TextField("Ollama runs at", text: $models.ollamaHost, prompt: Text(verbatim: "such as \(Ollama.here)"))
                    LabeledContent("Ollama") { standing }
                    LabeledContent("Model") {
                        HStack(spacing: 4) {
                            TextField("Model on Ollama", text: $models.localModel, prompt: Text(verbatim: "such as qwen3:4b-instruct")).labelsHidden()
                            choices
                        }
                    }
                } header: {
                    Text("On this Mac or your network")
                } footer: {
                    Text(advice).font(.callout).foregroundStyle(.secondary)
                }
                Section {
                    Picker("Reached through", selection: $models.provider) { ForEach(ModelSettings.Provider.allCases) { Text($0.name).tag($0) } }
                    if let key = models.provider.key {
                        LabeledContent(key) { hasKey(key) ? Found("Set in your shell") : Found("Not set in your shell", isMissing: true) }
                    } else {
                        LabeledContent("The claude command") { hasClaude ? Found("In your shell") : Found("Not in your shell", isMissing: true) }
                    }
                    TextField("Model", text: $models.frontierModel, prompt: Text(verbatim: "such as \(models.provider.example)"))
                } header: {
                    Text("Frontier model")
                } footer: {
                    Text(models.provider.key == nil ? "It drafts the plan, through your Claude Code login." : "It drafts the plan, and it’s billed to your key. The key stays in your shell profile. This app never shows or keeps it.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped).scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Cancel", action: onDone).keyboardShortcut(.cancelAction)
                Button("Save") {
                    studio.use(models)
                    onDone()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 520)
        .task(id: models.ollamaHost) { await find() }
        // The shell can take a moment to answer.
        .onChange(of: studio.models) {
            models = studio.models
            offer()
        }
        .onChange(of: studio.environment) { offer() }
        // One provider's name for a model means nothing to another.
        .onChange(of: models.provider) { old, new in if models.frontierModel == old.example { models.frontierModel = new.example } }
    }

    // MARK: Ollama

    @ViewBuilder private var standing: some View {
        if isOpening {
            Text("Opening…").foregroundStyle(.secondary)
        } else if let ollama {
            if let models = ollama.models {
                models.isEmpty ? Found("Running, with no models yet", isMissing: true) : Found("Running, with \(models.count == 1 ? "one model" : "\(models.count) models")")
            } else if ollama.isHere, let open = host.open {
                HStack(spacing: 10) {
                    Found("Not running", isMissing: true)
                    Button("Open Ollama") { start(open) }
                }
            } else {
                Found(ollama.isHere ? "Not on this Mac" : "Nothing answers there", isMissing: true)
            }
        } else {
            Text("Looking…").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var choices: some View {
        if let ollama, let found = ollama.models, !found.isEmpty {
            Menu {
                ForEach(found) { model in
                    let isTooBig = ollama.isHere && model.isTooBigHere
                    Button("\(model.name)  (\(Int64(model.bytes).formatted(.byteCount(style: .file)))\(isTooBig ? ", too big for this Mac" : ""))") { models.localModel = model.name }.disabled(isTooBig)
                }
            } label: {
                Image(systemName: "chevron.up.chevron.down")
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Choose from Ollama’s models").help("The models Ollama has")
        }
    }

    private var advice: String {
        switch ollama?.models {
        case nil where ollama?.isHere == true: "Ollama runs a small model that reads your three answers to see what kind of work it is. It can be on another Mac, such as mini.local."
        case .some(let models) where models.isEmpty: "To fetch a small one, type “ollama pull qwen3:4b-instruct” in Terminal."
        default: "A small model that reads your three answers to see what kind of work it is."
        }
    }

    /// Looks at the address that's there, or at this Mac when none is.
    private func find() async {
        let address = models.ollamaHost.trimmed.isEmpty ? Ollama.here : models.ollamaHost.trimmed
        guard ollama?.host != address else { return }
        // They may still be typing it.
        if hasOffered { try? await Task.sleep(for: .milliseconds(500)) }
        guard !Task.isCancelled else { return }
        ollama = nil
        let found = await host.look(address)
        guard !Task.isCancelled else { return }
        ollama = found
        // Once, so a field somebody clears stays clear.
        if !hasOffered { offer() }
        hasOffered = true
    }

    private func offer() { if let ollama { models.offer(ollama, hasClaude: hasClaude) } }

    /// Opens it, and gives it a while to answer.
    private func start(_ open: @escaping () async -> Void) {
        isOpening = true
        Task {
            await open()
            for _ in 0..<40 {
                let found = await host.look(models.ollamaHost)
                if found.models != nil {
                    ollama = found
                    offer()
                    break
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
            isOpening = false
        }
    }

    // MARK: The shell

    private var hasClaude: Bool { Engine.finds("claude", in: studio.environment) }
    private func hasKey(_ name: String) -> Bool { studio.environment[name]?.isEmpty == false }

    private var note: String {
        let missing = models.missing(in: studio.environment)
        return missing.isEmpty ? "Filled in from your shell and this Mac. Nothing changes until you save." : "Still needed: \(missing.formatted(.list(type: .and)))."
    }
}

/// Whether something the planner needs is there.
private struct Found: View {
    let text: String
    let isMissing: Bool

    init(_ text: String, isMissing: Bool = false) {
        self.text = text
        self.isMissing = isMissing
    }

    var body: some View {
        Label(text, systemImage: isMissing ? "exclamationmark.triangle.fill" : "checkmark.circle.fill").foregroundStyle(isMissing ? Color.apricot : Color.aqua)
    }
}
