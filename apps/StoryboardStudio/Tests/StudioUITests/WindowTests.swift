import AppKit
import StudioCore
import StudioEngine
import StudioFixtures
import StudioVoice
import Testing
@testable import StudioUI

/// Everything that needs the window. There's one menu bar, so these take turns.
@Suite("In the window", .serialized,
       .enabled(if: ProcessInfo.processInfo.environment["RUN_GUI_TESTS"] == "1", "Set RUN_GUI_TESTS=1 for visible window tests"))
enum InTheWindow {}

/// What's there, in every state the app has and at sizes nobody drew.
extension InTheWindow {
@MainActor @Suite("The screens")
struct Screens {
    private static let header = ["Storyboard Studio", "Views", "Capture", "Idea map", "Brief", "Choose project", "New idea", "My idea"]

    /// Goes through every state the screenshots show, and gives each to the test in a window of its own.
    private func everyState(size: CGSize = CGSize(width: 1200, height: 820), bigger steps: Int = 0, _ check: (String, Front) -> Void) async {
        let stage = Shots.Stage(Shots.studio())
        await stage.studio.demo.workSettled()
        for shot in Shots.drawings + Shots.others {
            await shot.arrange(stage)
            stage.studio.resizeText(0)
            for _ in 0..<steps { stage.studio.resizeText(1) }
            let front = Front(stage.studio, size: size, still: shot.still)
            check(shot.name, front)
            front.close()
        }
    }

    @Test("every screen reads from its title, through the words and what can be done, to the header, and every control has a name")
    func readingOrder() async {
        await everyState { name, front in
            let elements = front.elements
            #expect(elements.prefix(3).contains { $0.role == "AXHeading" }, "\(name) starts with \(elements.first?.label ?? "nothing")")
            #expect(elements.filter { $0.isButton && $0.label.isEmpty }.isEmpty, "\(name) has a button with no name")
            // Nothing of the screen's own comes after the header begins.
            let start = elements.firstIndex { $0.label == "Storyboard Studio" } ?? 0
            #expect(start > 2 && elements[start...].allSatisfy { Self.header.contains($0.label) }, "\(name): \(elements[start...].map(\.label))")
            // On the map the islands are the words.
            let firstButton = elements.firstIndex { $0.isButton && $0.label != "Your answer" } ?? 0
            #expect(name.hasSuffix("map") || elements[..<firstButton].contains { !$0.value.isEmpty }, "\(name) offers buttons before it has said anything")
        }
    }

    @Test("the window can't be made smaller than the screens can be read in")
    func smallest() {
        let front = Front(Shots.studio())
        defer { front.close() }
        #expect(front.window.contentMinSize == NSSize(width: 720, height: 600))
    }

    @Test("nothing leaves the window or covers a control or the title, from the smallest window to a big display, with bigger text too", arguments: [
        (CGSize(width: 1200, height: 820), 0), (CGSize(width: 720, height: 600), 0), (CGSize(width: 756, height: 945), 0), (CGSize(width: 1920, height: 1080), 0),
        (CGSize(width: 1200, height: 820), 3), (CGSize(width: 720, height: 600), 4), (CGSize(width: 1512, height: 945), 4),
    ])
    func fits(_ size: CGSize, _ steps: Int) async {
        let room = CGRect(origin: .zero, size: size).insetBy(dx: -1, dy: -1)
        await everyState(size: size, bigger: steps) { name, front in
            let isMap = name.hasSuffix("map")
            let shown = front.elements.filter { !["AXGroup", "AXScrollArea"].contains($0.role) && $0.frame.width > 1 && $0.frame.height > 1 }
            for element in shown { #expect(room.contains(element.frame), "\(name): “\(element.label)” leaves the window at \(element.frame)") }
            for (index, one) in shown.enumerated() {
                for other in shown.dropFirst(index + 1) where one.isButton || other.isButton {
                    let shared = one.frame.intersection(other.frame)
                    guard shared.width > 3, shared.height > 3 else { continue }
                    // An island's label, post and landmark are one button, and there's land in between that its phrases stand on.
                    if isMap, one.isButton, other.isButton { continue }
                    Issue.record("\(name): “\(one.label)\(one.value.prefix(30))” and “\(other.label)\(other.value.prefix(30))” overlap at \(shared)")
                }
            }
        }
    }

    /// The menu item that does what each control does. A pin or an island is reached by stepping through the phrases or the scenes.
    private static let twins = [
        "Capture": "Capture", "Idea map": "Idea Map", "Brief": "Brief", "Choose project": "Open Project…", "Choose folder": "Open Project…", "Change…": "Open Project…",
        "New idea": "New Idea", "My idea": "Go Back to My Idea", "Undo": "Undo",
        "Your answer": "Type the Answer", "Type": "Type the Answer", "Edit": "Type the Answer", "Transcript": "Type the Answer", "Answer": "Type the Answer", "Edit answer": "Type the Answer", "Edit text": "Type the Correction",
        "Dictate": "Dictate", "Play the demo": "Play", "Pause the demo": "Stop Listening", "Stop": "Stop Listening", "Stop listening": "Stop Listening", "Say it": "Dictate", "Say it again": "Dictate",
        "Skip": "Skip the Question", "Next": "Next Question", "See it": "See the Brief", "Review": "Review the Answers", "Previous question": "Previous Question",
        "Show as list": "Show Map as List", "Show map": "Show Map as List", "Play brief": "Play the Brief", "Open scene": "Brief",
        "Read aloud": "Read Aloud", "Stop reading": "Stop Reading", "Correct": "Correct", "Use correction": "Use Correction", "Send correction": "Send Correction", "Preview": "Preview the Correction",
        "Next scene": "Next Scene", "Previous scene": "Previous Scene", "Draft plan": "Draft Plan", "See the plan": "See the Plan", "Back to scenes": "Back to the Scenes",
        "Send answers": "Send Answers", "Looks right": "Looks Right", "Check again": "Check Again", "Skip the search": "Skip the Search", "Search the web": "Search the Web", "Go on": "Go On Where It Stopped",
        "Write keyframes.md": "Write keyframes.md", "Reveal in Finder": "Reveal in Finder", "Export for Runciter…": "Export for Runciter…", "Copy agent snippet": "Copy Agent Snippet", "Copy my answers": "Copy My Answers", "Copy what wasn’t sent": "Copy What Wasn’t Sent", "Model settings": "Settings…", "Choose models": "Settings…", "Open System Settings": "Microphone Settings…",
    ]

    /// What Escape does.
    private static let escapes = ["Cancel", "Done", "Dismiss"]

    @Test("whatever a control does, there's a menu item for it, and it's ready when the control is")
    func everythingHasAMenuItem() async {
        await everyState { name, front in
            let phrases = front.studio.idea.brief.answers.flatMap(\.phrases).map { $0.label.lowercased() }
            // Validating names each item for where the person is, as opening the menu would.
            let ready = NSApp.mainMenu!.items.compactMap(\.submenu).flatMap(\.items).compactMap { $0 as? Command }.filter { $0.validateMenuItem($0) }.map(\.title)
            let controls = front.elements.filter { $0.isButton && $0.isEnabled }.map(\.label)
            for control in controls where !Self.escapes.contains(control) {
                if let twin = Self.twins[control] {
                    let isReady = ready.contains { $0.hasPrefix(twin) }
                    #expect(isReady, "\(name): “\(control)” has nothing in the menus. Ready: \(ready)")
                } else {
                    // A phrase or a scene is reached by stepping to it.
                    let isPhrase = phrases.contains { control.lowercased().hasPrefix($0) }, isScene = Role.allCases.contains { control.contains($0.title) }
                    let isReady = isPhrase && ready.contains("Select Next Phrase") || isScene && (ready.contains("Next Scene") || ready.contains("Previous Scene") || ready.contains("Play the Brief"))
                    #expect(isReady, "\(name): “\(control)” can't be stepped to. Ready: \(ready)")
                }
            }
        }
    }

    @Test("an answer of any length keeps the controls where they are, and all of it is there to read")
    func longAnswer() async throws {
        let studio = Shots.studio(), long = Array(repeating: "It should work in the rain, on a long walk, with gloves on, and never lose a note.", count: 60).joined(separator: " ")
        studio.showOwnIdea()
        let front = Front(studio)
        defer { front.close() }
        let before = try #require(front.element("Next")).frame
        studio.idea.type(0)
        studio.idea.typed(long)
        studio.idea.endTyping()
        await studio.idea.pinsSettled()
        front.settle()
        #expect(front.element("Next")?.frame == before)
        #expect(front.element("Your answer")?.value == "Mic off. \(long)")
        studio.idea.go(to: .scene(.idea))
        front.settle()
        #expect(front.element("Your words, The idea")?.value == long)
        #expect(try #require(front.element("Next scene")).frame.maxY < 820)
    }

    @Test("every phrase has a place of its own on the map, whichever was said first")
    func everyPhrase() async throws {
        let studio = Shots.studio(), texts = ["A plain text recipe box for my family.", "An afternoon. I can cook dinner from it with floury hands.", "No sign-in, no cloud, no popups."]
        studio.showOwnIdea()
        for (index, text) in texts.enumerated() {
            studio.idea.type(index)
            studio.idea.typed(text)
            studio.idea.endTyping()
        }
        await studio.idea.pinsSettled()
        studio.idea.openMap()
        let front = Front(studio)
        defer { front.close() }
        let markers = front.elements.filter { $0.label.contains(", from ") }, phrases = studio.idea.brief.answers.map(\.phrases)
        #expect(phrases.map(\.count).reduce(0, +) >= 7)
        for (role, own) in zip(Role.allCases, phrases) {
            // The one a landmark stands for has the landmark.
            let landmark = role == .idea ? own.first { $0.slot == 0 } : role == .success ? own.first { $0.kind == .outcome } : nil
            for phrase in own where phrase != landmark { #expect(markers.contains { $0.label == "\(phrase.label), from \(role.title)" }, "\(phrase.label) isn't on the map") }
        }
        for (index, one) in markers.enumerated() { for other in markers.dropFirst(index + 1) { #expect(!one.frame.insetBy(dx: 6, dy: 6).intersects(other.frame.insetBy(dx: 6, dy: 6)), "\(one.label) and \(other.label)") } }
    }

    @Test("words too long for their place are read from the beginning, and as big as they were asked to be")
    func bigWords() async throws {
        await everyState(size: CGSize(width: 720, height: 600), bigger: 4) { name, front in
            guard let quote = front.quote, let words = quote.documentView as? QuoteView else { return }
            #expect(quote.contentView.bounds.minY < 1, "\(name) opens \(quote.contentView.bounds.minY) points down")
            let size = (words.textStorage?.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize ?? 0, drawn = ["review", "remark", "proof"].contains(name) ? 16.0 : 23
            #expect(size > drawn * 1.4, "\(name) is set at \(size)")
        }
    }

    @Test("a file's closing newline is part of what can be copied, and adds no empty line to its sheet")
    func closingNewline() async throws {
        var seen = 0
        await everyState { name, front in
            guard name == "proof", let quote = front.quote, let words = quote.documentView as? QuoteView, let manager = words.layoutManager else { return }
            seen += 1
            #expect(words.string.hasSuffix("pocket.\n"))
            let last = manager.lineFragmentUsedRect(forGlyphAt: manager.numberOfGlyphs - 1, effectiveRange: nil)
            #expect(last.maxY > 200 && abs(quote.frame.height - last.maxY) < 2, "the words end at \(last.maxY) and the sheet at \(quote.frame.height)")
        }
        #expect(seen == 1)
    }

    @Test("what shows about the microphone, a doubtful ending and the time a request has taken is there to hear")
    func heard() async throws {
        let studio = Shots.studio(), mouth = Mouth(onFinish: { _ in }), idea = Idea(microphone: { mouth })
        studio.show(idea)
        let front = Front(studio)
        defer { front.close() }
        idea.toggleDictation()
        mouth.say(.interim("notes for"))
        try await until("the words") { !idea.brief.answers[0].text.isEmpty }
        front.settle()
        #expect(front.element("Your answer")?.value == "Listening on this Mac. notes for")
        idea.stopListening()
        front.settle()
        #expect(front.element("Your answer")?.value == "Finishing your last words. notes for")
        mouth.end(.cutShort)
        try await until("the take to end") { idea.listening == nil }
        front.settle()
        #expect(front.element("Your answer")?.value == "Mic off, Check the ending. notes for")

        idea.work = Idea.Work(began: .now - 72.5, steps: ["Drafting keyframes.md…"])
        idea.go(to: .scene(.idea))
        front.settle()
        #expect(front.elements.contains { $0.isButton && $0.label.contains("Drafting keyframes.md…") && $0.label.contains("1 minute, 12 seconds so far") }, "\(front.elements.map(\.label))")
    }
}
}

/// Everything, without a mouse.
extension InTheWindow {
@MainActor @Suite("From the keyboard alone")
struct Keyboard {
    /// The keys a person has for this, and nothing else.
    private func answer(_ text: String, _ front: Front) async throws {
        front.press(.letter("e"), .command)
        try await until("the editor to have the keyboard") { front.settle(); return front.editor != nil }
        front.type(text)
        front.press(.enter, .command)
    }

    /// Opens the Idea menu and chooses something in it, as anyone can from the keyboard.
    private func choose(_ title: String, sourceLocation: SourceLocation = #_sourceLocation) {
        let menu = NSApp.mainMenu!.items.compactMap(\.submenu).first { $0.title == "Idea" }!
        menu.update()
        guard let index = menu.items.firstIndex(where: { $0.title == title && $0.isEnabled }) else {
            Issue.record("“\(title)” can’t be chosen", sourceLocation: sourceLocation)
            return
        }
        menu.performActionForItem(at: index)
    }

    private func passEverything(_ studio: Studio, _ front: Front) async throws {
        for _ in 0..<12 {
            guard case .reviewing = studio.idea.standing else { return }
            front.settle()
            front.press(.enter, .command)
            await studio.idea.workSettled()
        }
    }

    @Test("the demo plays through to a written plan")
    func demo() async throws {
        let studio = Shots.studio(), front = Front(studio)
        defer { front.close() }
        front.press(.letter("d"), [.command, .shift])
        for index in 0..<3 {
            try await until("answer \(index + 1)") { studio.idea.place == .capture(index) && studio.idea.isDemoLineDone }
            if index < 2 { front.press(.enter, .command) }
        }
        await studio.idea.pinsSettled()
        // It pauses and plays with Space.
        front.press(.space)
        try await until("the voice") { studio.idea.isListening }
        front.press(.space)
        try await until("the pause") { studio.idea.listening == nil }
        front.press(.space)
        try await until("the answer again") { studio.idea.isDemoLineDone }
        await studio.idea.pinsSettled()

        front.press(.letter("2"), .command)
        #expect(studio.idea.place == .map)
        front.press(.enter, .command)
        #expect(studio.idea.place == .scene(.idea))
        front.press(.right)
        #expect(studio.idea.place == .scene(.success))
        // Along the phrases to the time, and a correction of only that.
        for _ in 0..<4 where studio.idea.brief.answers[1].text.text(at: studio.idea.selection?.span ?? Span(0, 0)) != Demo.time { front.press(.right, .option) }
        #expect(studio.idea.selection.flatMap { studio.idea.brief.answers[1].text.text(at: $0.span) } == Demo.time)
        front.press(.letter("k"), .command)
        try await until("the spoken correction") { studio.idea.correcting?.phase == .reviewing }
        front.press(.enter, [.command, .option])
        #expect(studio.idea.brief.answers[1].text.contains(Demo.spokenCorrection))
        front.press(.letter("z"), .command)
        #expect(studio.idea.brief.answers[1].text == Demo.answers[1])
        front.press(.right)
        #expect(studio.idea.place == .scene(.boundaries))
        front.press(.enter, .command)
        #expect(studio.idea.place == .handoff)

        // Going on never sends, and never writes. Those have keys of their own.
        front.press(.enter, .command)
        #expect(studio.idea.work == nil && !studio.idea.isSent)
        #expect(studio.idea.canSend, "\(studio.idea.outgoing)")
        front.press(.enter, [.command, .shift])
        await studio.idea.workSettled()
        guard case .reviewing = studio.idea.standing else { Issue.record("\(studio.idea.standing) \(studio.idea.problem?.text ?? "")"); return }
        front.settle()
        front.press(.enter, .command)
        await studio.idea.workSettled()
        guard case .proofing(let plan) = studio.idea.standing else { Issue.record("\(studio.idea.standing) \(studio.idea.problem?.text ?? "")"); return }
        front.settle()
        front.press(.enter, .command)
        #expect(studio.idea.work == nil && !FileManager.default.fileExists(atPath: plan.path))
        front.press(.letter("s"), [.command, .shift])
        await studio.idea.workSettled()
        #expect(try String(contentsOfFile: plan.path, encoding: .utf8) == plan.text)
        front.settle()
        #expect(front.element("Trail journal is ready.") != nil)
        front.press(.letter("c"), [.command, .shift])
        #expect(studio.idea.notice?.text == "Copied the agent snippet")
    }

    @Test("a new project goes from typed answers to a written plan, through the real planner")
    func project() async throws {
        let project = try await Project(named: "recipe-box")
        defer { project.close() }
        let defaults = try #require(UserDefaults(suiteName: "storyboard.studio.keyboard"))
        defaults.removePersistentDomain(forName: "storyboard.studio.keyboard")
        let studio = Studio(defaults: defaults, demoPlanner: { DemoPlanner(pace: .zero) }, shell: { project.environment }, microphone: { Mouth() })
        studio.pickFolder = { project.folder }
        let front = Front(studio)
        defer { front.close() }

        front.press(.letter("n"), .command)
        #expect(!studio.isShowingDemo && studio.idea.listening == nil)
        try await answer("A recipe box for my family. It keeps the notes in the margins.", front)
        try await answer("My sister finds the soup in ten seconds. Three evenings.", front)
        #expect(studio.idea.place == .capture(2))
        choose("Skip the Question")
        #expect(studio.idea.place == .scene(.idea) && studio.idea.brief.answers[2].skipped)

        front.press(.letter("o"), .command)
        try await until("the project") { studio.idea.project != nil && studio.idea.work == nil }
        #expect(studio.idea.problem == nil)
        front.press(.letter("3"), .command)
        for _ in 0..<3 where studio.idea.place != .handoff { front.press(.enter, .command) }
        #expect(studio.idea.place == .handoff && studio.idea.canSend)
        front.press(.enter, [.command, .shift])
        await studio.idea.workSettled()
        try await passEverything(studio, front)
        guard case .proofing(let plan) = studio.idea.standing else { Issue.record("\(studio.idea.standing) \(studio.idea.problem?.text ?? "")"); return }
        #expect(plan.text.contains("soup"))
        front.settle()
        front.press(.letter("s"), [.command, .shift])
        await studio.idea.workSettled()
        #expect(project.written == plan.text)
        front.settle()
        #expect(front.element("Recipe-box is ready.") != nil)
    }

    @Test("a full interview begun at the terminal goes on here, with its web search, its further rounds and the answers they suggest")
    func fullInterview() async throws {
        let project = try await Project(named: "field-notes")
        defer { project.close() }
        guard case .questions = try await project.planner.resume(report: { _ in }) else { Issue.record("It didn’t start"); return }
        let defaults = try #require(UserDefaults(suiteName: "storyboard.studio.keyboard"))
        defaults.removePersistentDomain(forName: "storyboard.studio.keyboard")
        let studio = Studio(defaults: defaults, demoPlanner: { DemoPlanner(pace: .zero) }, shell: { project.environment }, microphone: { Mouth() })
        await studio.open(project.folder)
        await studio.idea.workSettled()
        let front = Front(studio)
        defer { front.close() }
        front.press(.letter("1"), .command)
        for text in ["Field notes for one birdwatcher.", "They find last spring’s heron in a minute. Two weekends.", "It never shares a nest."] { try await answer(text, front) }
        for _ in 0..<3 where studio.idea.place != .handoff { front.press(.enter, .command) }
        front.press(.enter, [.command, .shift])
        await studio.idea.workSettled()

        var rounds = 0, chosen = 0, searches = 0
        for _ in 0..<9 {
            #expect(studio.idea.problem == nil)
            if case .research = studio.idea.standing {
                // A search costs money and minutes, so nothing but its own command starts one.
                searches += 1
                front.settle()
                front.press(.enter, .command)
                #expect(studio.idea.work == nil)
                choose("Skip the Search")
                await studio.idea.workSettled()
                continue
            }
            guard let round = studio.idea.round else { break }
            rounds += 1
            for (index, question) in round.questions.enumerated() {
                front.settle()
                #expect(studio.idea.place == .capture(index))
                #expect(front.element(question.text.typeset)?.role == "AXHeading")
                if let option = question.options.last {
                    front.press(.letter(Character("\(question.options.count)")))
                    #expect(studio.idea.asked.answers[index].text == option)
                    chosen += 1
                    front.press(.enter, .command)
                } else {
                    try await answer("Answer \(index + 1) of round \(rounds).", front)
                }
            }
            #expect(studio.idea.place == .handoff && studio.idea.canSend)
            front.press(.enter, [.command, .shift])
            await studio.idea.workSettled()
        }
        #expect(rounds == 3 && searches == 1 && chosen == 4)
        try await passEverything(studio, front)
        guard case .proofing(let plan) = studio.idea.standing else { Issue.record("\(studio.idea.standing) \(studio.idea.problem?.text ?? "")"); return }
        front.settle()
        front.press(.letter("s"), [.command, .shift])
        await studio.idea.workSettled()
        #expect(project.written == plan.text)
    }

    @Test("⌘Z takes typing back in the answer that's kept as well as what shows")
    func undoTyping() async throws {
        let studio = Shots.studio()
        studio.showOwnIdea()
        let front = Front(studio)
        defer { front.close() }
        front.press(.letter("e"), .command)
        try await until("the editor to have the keyboard") { front.settle(); return front.editor != nil }
        front.type("A map.")
        let editor = try #require(front.editor)
        #expect(editor.string == "A map.")
        front.press(.letter("z"), .command)
        #expect(editor.string.isEmpty)
        front.press(.letter("z"), [.command, .shift])
        #expect(editor.string == "A map.")
        front.press(.letter("z"), .command)
        front.press(.enter, .command)
        #expect(studio.own.brief.answers[0].text.isEmpty)
    }

    @Test("Escape backs out of each thing in turn, and Space does nothing while an editor is open")
    func escape() async throws {
        let studio = Shots.studio()
        studio.showOwnIdea()
        let front = Front(studio)
        defer { front.close() }
        try await answer("A quiet place to write.", front)
        // The first answer's editor is still fading out, and a key meant for this question mustn't land in either.
        front.press(.letter("x"))
        #expect(studio.idea.brief.answers.map(\.text) == ["A quiet place to write.", "", ""])
        front.press(.letter("e"), .command)
        try await until("the editor") { front.settle(); return front.editor != nil }
        front.type(" ")
        #expect(studio.idea.brief.answers[1].text == " " && !studio.idea.isListening)
        front.press(.escape)
        #expect(studio.idea.typing == nil)
        front.press(.space)
        try await until("the microphone") { studio.idea.isListening }
        front.press(.escape)
        #expect(!studio.idea.isListening)
        front.press(.letter("1"), .command)
        studio.idea.go(to: .scene(.idea))
        front.settle()
        front.press(.letter("k"), .command)
        // The microphone was only just turned off, so a correction waits for its last words to land.
        try await until("the correction") { studio.idea.correcting?.correction.isWhole == true }
        front.settle()
        front.press(.escape)
        #expect(studio.idea.correcting == nil)
        #expect(studio.idea.brief.answers[0].text == "A quiet place to write.")
    }
}
}
