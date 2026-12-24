import AppKit
import StudioCore

/// A menu item that carries what it does, whether it can, and what it's called just now.
@MainActor
final class Command: NSMenuItem, NSMenuItemValidation {
    private let run: () -> Void
    private let canRun: () -> Bool
    private let name: (() -> String)?
    private let isOn: (() -> Bool)?
    /// Whether holding the keys down may do it again and again.
    private let repeats: Bool

    init(
        _ title: String, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command, repeats: Bool = false, name: (() -> String)? = nil, isOn: (() -> Bool)? = nil,
        when canRun: @escaping () -> Bool = { true }, run: @escaping () -> Void
    ) {
        self.run = run
        self.canRun = canRun
        self.name = name
        self.isOn = isOn
        self.repeats = repeats
        super.init(title: title, action: #selector(choose), keyEquivalent: key)
        keyEquivalentModifierMask = modifiers
        target = self
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError("Not used") }

    @objc private func choose() {
        // A key that's held must not run through one step after another.
        if !repeats, let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
        if canRun() { run() }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if let name { title = name() }
        if let isOn { state = isOn() ? .on : .off }
        return canRun()
    }
}

/// The menu bar, which gives a shortcut to the item it belongs to.
///
/// Left to itself AppKit takes ⇧⌘↩ for ⌘↩ and ⌘[ for ⇧⌘[, whichever comes first in the menus, and stops there
/// even when that item can't be chosen.
@MainActor
private final class MenuBar: NSMenu {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let held = event.modifierFlags.intersection([.shift, .option, .control, .command]), typed = event.charactersIgnoringModifiers ?? ""
        let key = ["{": "[", "}": "]"][typed] ?? typed.lowercased()
        // AppKit only ever asks on the main thread, though its header doesn't say so.
        nonisolated(unsafe) let bar = self
        let isTaken = MainActor.assumeIsolated { bar.take(key, held) }
        return isTaken || super.performKeyEquivalent(with: event)
    }

    private func take(_ key: String, _ held: NSEvent.ModifierFlags) -> Bool {
        for menu in items.compactMap(\.submenu) {
            for (index, item) in menu.items.enumerated() where item.keyEquivalent == key && item.keyEquivalentModifierMask == held {
                // Works out what can be chosen just now, as opening the menu would.
                menu.update()
                guard item.isEnabled else { continue }
                menu.performActionForItem(at: index)
                return true
            }
        }
        return false
    }
}

/// Everything the app can do, with a key for each step along the way. A screen's own buttons do the same things.
@MainActor
enum Commands {
    static let enter = "\r", left = String(UnicodeScalar(NSLeftArrowFunctionKey)!), right = String(UnicodeScalar(NSRightArrowFunctionKey)!)

    /// `front` is the window that has the keyboard, which a test gives itself.
    static func menu(for studio: Studio, over front: @escaping () -> NSWindow? = { NSApp.keyWindow }) -> NSMenu {
        let bar = MenuBar()
        /// The editor that has the keyboard, if one does.
        var editor: NSTextView? { typing(in: front()) }
        var isOverIdea: Bool { isIdeaWindow(front()) }
        func add(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
            let menu = NSMenu(title: title), holder = NSMenuItem()
            items.forEach(menu.addItem)
            holder.submenu = menu
            bar.addItem(holder)
            return menu
        }
        func system(_ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            return item
        }

        /// The same key without Shift, for keyboards where + needs it.
        func unlisted(_ item: NSMenuItem) -> NSMenuItem {
            item.isHidden = true
            item.allowsKeyEquivalentWhenHidden = true
            return item
        }

        _ = add("Storyboard Studio", [
            system("About Storyboard Studio", #selector(NSApplication.orderFrontStandardAboutPanel(_:))), .separator(),
            Command("Settings…", ",") { studio.openSettings() }, Command("Microphone Settings…") { studio.openMicrophoneSettings() }, .separator(),
            system("Hide Storyboard Studio", #selector(NSApplication.hide(_:)), "h"), system("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            system("Show All", #selector(NSApplication.unhideAllApplications(_:))), .separator(), system("Quit Storyboard Studio", #selector(NSApplication.terminate(_:)), "q"),
        ])
        _ = add("File", [
            Command("New Idea", "n") { studio.newIdea() },
            Command("Open Project…", "o", when: { studio.own.work == nil }) { studio.chooseProject() }, .separator(),
            Command("Play the Trail Journal Demo", "d", [.command, .shift]) { studio.playDemo() },
            Command("Go Back to My Idea", when: { studio.isShowingDemo && studio.hasOwnIdea }) { studio.goBackToOwnIdea() }, .separator(),
            system("Close Window", #selector(NSWindow.performClose(_:)), "w"),
        ])
        _ = add("Edit", [
            Command("Undo", "z", name: { "Undo" + (editor?.undoManager.flatMap { $0.canUndo ? " Typing" : nil } ?? (isOverIdea ? studio.idea.undoName.map { " \($0)" } : nil) ?? "") }, when: { editor?.undoManager?.canUndo ?? (isOverIdea && studio.idea.canUndo) }) {
                if let editor, editor.undoManager?.canUndo == true { step(editor) { $0.undo() } } else if isOverIdea { studio.idea.undo() }
            },
            Command("Redo", "z", [.command, .shift], when: { editor?.undoManager?.canRedo ?? false }) { if let editor { step(editor) { $0.redo() } } }, .separator(),
            system("Cut", #selector(NSText.cut(_:)), "x"), system("Copy", #selector(NSText.copy(_:)), "c"), system("Paste", #selector(NSTextView.pasteAsPlainText(_:)), "v"),
            system("Select All", #selector(NSText.selectAll(_:)), "a"), .separator(),
            Command("Copy My Answers", when: { studio.idea.brief.hasContent }) { studio.copyAnswers() },
            Command("Copy What Wasn’t Sent", when: { studio.idea.displaced != nil }) { studio.copyUnsent() },
            Command("Copy Agent Snippet", "c", [.command, .shift], when: { written(studio.idea) != nil }) {
                guard let snippet = written(studio.idea)?.snippet else { return }
                studio.copy(snippet)
                studio.idea.say("Copied the agent snippet", canUndo: false)
            },
        ])
        _ = add("View", [
            Command("Capture", "1", isOn: { if case .capture = studio.idea.place { true } else { false } }) { studio.idea.openCapture() },
            Command("Idea Map", "2", isOn: { studio.idea.place == .map }) { studio.idea.openMap() },
            Command("Brief", "3", isOn: { [.capture(studio.idea.question), .map].contains(studio.idea.place) == false }) { studio.idea.openBrief() }, .separator(),
            Command("Show Map as List", "l", [.command, .option], isOn: { studio.showsMapAsList }) {
                studio.showsMapAsList.toggle()
                studio.idea.openMap()
            }, .separator(),
            Command("Bigger Text", "+", when: { studio.textScale < Studio.textScales.last! }) { studio.resizeText(1) },
            unlisted(Command("Bigger Text", "=", when: { studio.textScale < Studio.textScales.last! }) { studio.resizeText(1) }),
            Command("Smaller Text", "-", when: { studio.textScale > 1 }) { studio.resizeText(-1) },
            Command("Actual Size", "0", when: { studio.textScale != 1 }) { studio.resizeText(0) }, .separator(),
            system("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
        _ = add("Idea", ideaItems(studio))
        let window = add("Window", [
            system("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), system("Zoom", #selector(NSWindow.performZoom(_:))), .separator(),
            system("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))),
        ])
        NSApp.windowsMenu = window
        NSApp.helpMenu = add("Help", [Command("Play the Trail Journal Demo") { studio.playDemo() }])
        return bar
    }

    private static func ideaItems(_ studio: Studio) -> [NSMenuItem] {
        var idea: Idea { studio.idea }
        var scene: Role? { if case .scene(let role) = idea.place { role } else { nil } }
        var isCapturing: Bool { if case .capture = idea.place { true } else { false } }
        var hasPhrases: Bool { (scene != nil || idea.place == .map || (isCapturing && idea.round == nil && idea.canAnswer)) && idea.correcting == nil }
        var isResearching: Bool { if case .research = idea.standing { idea.place == .plan && idea.work == nil && !idea.isReplying } else { false } }
        return [
            Command("Dictate", "d", name: { idea.isListening ? "Stop Listening" : idea.isDemo && isCapturing ? "Play" : "Dictate" }, when: { (isCapturing && idea.canAnswer) || (idea.isReplying && idea.work == nil) || idea.correcting != nil }) {
                if idea.isReplying { idea.toggleRemarkDictation() } else if idea.correcting != nil { idea.isListening ? idea.stopListening() : idea.speakCorrection() } else { idea.toggleDictation() }
            },
            Command("Type the Answer", "e", name: { idea.correcting == nil ? "Type the Answer" : "Type the Correction" }, when: { idea.canAnswer }) {
                if idea.correcting != nil { idea.typeCorrection() } else if idea.typing != nil { idea.endTyping() } else if let scene {
                    idea.type(scene.rawValue, selecting: idea.selection?.span)
                } else if idea.place == .map, let selection = idea.selection {
                    idea.type(selection.question, selecting: selection.span)
                } else {
                    idea.type()
                }
            },
            Command("Skip the Question", when: { isCapturing && idea.canAnswer }) { idea.skip() },
            Command("Continue", enter, name: { onward(idea)?.name ?? "Continue" }, when: { onward(idea) != nil }) { onward(idea)?.go() },
            Command("Go Back", "[", [.command, .shift], name: { back(idea) ?? "Go Back" }, when: { back(idea) != nil }) { idea.previous() }, .separator(),
            Command("Read Aloud", "r", name: { idea.isReading ? "Stop Reading" : "Read Aloud" }, when: { scene != nil && idea.correcting == nil }) { idea.toggleReading() },
            Command("Select Next Phrase", "]", repeats: true, when: { hasPhrases }) { idea.selectNextPhrase() },
            Command("Select Previous Phrase", "[", repeats: true, when: { hasPhrases }) { idea.selectNextPhrase(-1) },
            Command("Correct", "k", when: { (scene != nil && idea.canCorrect && idea.correcting == nil) || canReply(idea) }) {
                if canReply(idea) {
                    idea.startRemark()
                    idea.toggleRemarkDictation()
                } else {
                    idea.correct()
                }
            },
            Command("Use Correction", enter, [.command, .option], name: { idea.isReplying ? "Send Correction" : "Use Correction" }, when: { idea.correcting?.canBeUsed == true || idea.canSendRemark }) {
                if idea.isReplying { idea.sendRemark() } else { idea.useCorrection() }
            }, .separator(),
            Command("Send Answers", enter, [.command, .shift], when: { idea.place == .handoff && idea.canSend }) { idea.sendAnswers() },
            Command("Skip the Search", when: { isResearching }) { idea.skipResearch() },
            Command("Search the Web", when: { isResearching }) { idea.searchWeb() },
            Command("Go On Where It Stopped", when: { idea.standing == .interrupted && idea.work == nil && idea.missingSettings().isEmpty }) { idea.continueWork() }, .separator(),
            Command("Write keyframes.md", "s", [.command, .shift], when: { if case .proofing(let plan) = idea.standing { plan.canBeWritten && idea.place == .plan && idea.work == nil && !idea.isReplying } else { false } }) { idea.write() },
            Command("Reveal in Finder", "r", [.command, .shift], when: { written(idea) != nil }) { if let path = written(idea)?.path { studio.reveal(path) } },
            Command("Export for Runciter…", "e", [.command, .shift], when: { written(idea) != nil && idea.work == nil && idea.exporting == nil }) { studio.openExport() }, .separator(),
            Command("Stop the Planner", ".", when: { idea.work != nil }) { idea.stopWork() },
        ]
    }

    /// What going on would do here. Sending, writing and searching have to be asked for by name, so this never does any of them.
    private static func onward(_ idea: Idea) -> Onward? {
        switch idea.place {
        case .capture(let index):
            let isLast = index + 1 >= idea.asked.questions.count
            return Onward(name: !isLast ? "Next Question" : idea.round == nil ? "See the Brief" : "Review the Answers") { idea.next() }
        case .map: return Onward(name: "Play the Brief") { idea.next() }
        case .scene(let role):
            if let correcting = idea.correcting {
                guard correcting.phase == .typing, correcting.correction.changesSomething else { return nil }
                return Onward(name: "Preview the Correction") { idea.reviewCorrection() }
            }
            return Onward(name: role != .boundaries ? "Next Scene" : idea.isSent ? "See the Plan" : "Draft Plan") { idea.next() }
        case .plan:
            guard idea.work == nil, !idea.isReplying else { return nil }
            if case .reviewing = idea.standing { return Onward(name: "Looks Right") { idea.passChunk() } }
            if case .proofing(let plan) = idea.standing, !plan.canBeWritten { return Onward(name: "Check Again") { idea.lookAgain() } }
            return nil
        case .handoff: return nil
        }
    }

    private struct Onward {
        let name: String
        let go: () -> Void
    }

    private static func back(_ idea: Idea) -> String? {
        guard idea.before != nil, idea.correcting == nil else { return nil }
        return switch idea.place {
        case .capture: "Previous Question"
        case .scene: "Previous Scene"
        default: "Back to the Scenes"
        }
    }

    private static func written(_ idea: Idea) -> (path: String, snippet: String)? { if case .written(let path, let snippet) = idea.standing { (path, snippet) } else { nil } }

    private static func canReply(_ idea: Idea) -> Bool { idea.place == .plan && idea.replyID != nil && idea.remark == nil && idea.work == nil }

    /// The typing ⌘Z and ⇧⌘Z belong to: an answer being written, or any field in the export sheet or Settings.
    static func typing(in window: NSWindow?) -> NSTextView? {
        guard let text = window?.firstResponder as? NSTextView else { return nil }
        if let answer = text as? EditorView { return answer.isLive() ? answer : nil }
        // In the idea's own window, only an answer's editor has typing of its own to undo, as before.
        return text.isEditable && !isIdeaWindow(window) ? text : nil
    }

    /// Takes typing back or forward a step. A field shows that by itself but doesn't pass it on, so what's exported or
    /// saved would keep the words that were undone.
    private static func step(_ typing: NSTextView, _ move: (UndoManager) -> Void) {
        guard let steps = typing.undoManager else { return }
        move(steps)
        if typing.isFieldEditor { typing.didChangeText() }
    }

    /// A step of the idea is undone only in its own window. Over a sheet or in Settings it would change something out of sight.
    static func isIdeaWindow(_ window: NSWindow?) -> Bool { window.map { $0 is StudioWindow } ?? true }
}

extension Studio {
    /// The keys that need no modifier. An editor takes its own first, so these never reach it.
    func press(_ event: NSEvent) -> Bool {
        let held = event.modifierFlags.intersection([.shift, .option, .control, .command])
        switch (event.keyCode, held) {
        case (49, []): return pressSpace(isRepeat: event.isARepeat)
        case (53, []): return pressEscape()
        case (123, []), (124, []):
            guard case .scene(let role) = idea.place, idea.correcting == nil, let next = Role(rawValue: role.rawValue + (event.keyCode == 124 ? 1 : -1)) else { return false }
            idea.go(to: .scene(next))
            return true
        case (_, []):
            // The answers a question suggests, by their numbers.
            guard case .capture(let index) = idea.place, idea.typing == nil, let number = event.charactersIgnoringModifiers.flatMap({ Int($0) }), idea.asked.questions[index].options.indices.contains(number - 1) else { return false }
            idea.choose(idea.asked.questions[index].options[number - 1], for: index)
            return true
        case (123, .option), (124, .option):
            guard case .scene = idea.place, idea.correcting == nil else { return false }
            idea.selectNextPhrase(event.keyCode == 124 ? 1 : -1)
            return true
        default: return false
        }
    }

    private func pressSpace(isRepeat: Bool) -> Bool {
        switch idea.place {
        case .capture where idea.typing == nil: if !isRepeat { idea.toggleDictation() }
        case .scene where idea.correcting == nil: if !isRepeat { idea.toggleReading() }
        case .scene where idea.isListening: idea.stopListening()
        default: return false
        }
        return true
    }

    private func pressEscape() -> Bool {
        if idea.correcting != nil { idea.cancelCorrection() }
        else if idea.isReplying { idea.cancelRemark() }
        else if idea.typing != nil { idea.endTyping() }
        else if idea.isListening || idea.waiting != nil { idea.stopListening() }
        else if idea.isReading { idea.stopReading() }
        else if idea.problem != nil { idea.dismissProblem() }
        else if let notice = idea.notice { idea.dismissNotice(notice.id) }
        else { return false }
        return true
    }
}
