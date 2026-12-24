import Foundation
import StudioCore
import StudioVoice

/// Speaking, typing, and the pins that come out of both.
extension Idea {
    // MARK: Listening

    /// Starts or stops dictation on the capture screen.
    public func toggleDictation() {
        guard case .capture(let index) = place, canAnswer else { return }
        if isListening || waiting != nil { return stopListening() }
        if isDemo { playDemo() } else { dictate(into: index) }
    }

    /// Dictates into an answer, after whatever it already says.
    public func dictate(into index: Int) {
        guard canAnswer, asked.answers.indices.contains(index) else { return }
        if typing != nil { endTyping() }
        afterLastWords { idea in
            // A take that failed opened the editor, and that comes first.
            guard idea.typing == nil else { return }
            idea.listen(.answer(index), after: idea.asked.answers[index].text, with: idea.microphone())
        }
    }

    /// Plays the demo's next words, from wherever they were left.
    public func playDemo() {
        guard isDemo, canAnswer, case .capture(let index) = place, let role = Role(rawValue: index) else { return }
        if typing != nil { endTyping() }
        afterLastWords { idea in
            let line = Demo.answers[role.rawValue], said = idea.brief.answers[index].text
            // Once it has said everything, or the words were changed, it starts again.
            let isPartway = line.hasPrefix(said) && said.count < line.count
            if !isPartway { idea.change { $0.write("", to: index) } }
            idea.listen(.answer(index), after: isPartway ? said : "", with: ScriptedListener(isPartway ? String(line.dropFirst(said.count)).trimmed : line, pace: idea.demoPace, cue: idea.demoCue))
        }
    }

    /// Whether the demo has said everything it has to say here.
    public var isDemoLineDone: Bool {
        guard isDemo, case .capture(let index) = place else { return false }
        return listening == nil && brief.answers[index].text == Demo.answers[index]
    }

    /// Does something as soon as the last take's words are in, which is at once when there's nothing to wait for.
    ///
    /// Whatever is asked for next takes its place, and so does leaving. So a microphone can't come on, or an
    /// editor open, somewhere the person no longer is.
    func afterLastWords(_ next: @escaping @MainActor (Idea) -> Void) {
        stopListening()
        guard listening != nil else { return next(self) }
        waiting = Task {
            await lastWords(within: .seconds(1.5))
            guard !Task.isCancelled else { return }
            waiting = nil
            next(self)
        }
    }

    func listen(_ target: Listening.Target, after text: String, with listener: any Listener) {
        stopReading()
        clearProblem()
        takes += 1
        let id = takes
        let question = if case .answer(let index) = target { index } else { -1 }
        self.listener = listener
        listening = Listening(target: target, take: Take(id: id, question: question, into: text))
        // It starts now, not whenever the task below first runs, so no opening words are missed.
        let events = listener.listen()
        hearing = Task { [weak self] in
            for await event in events {
                // Whatever arrives after a take is given up belongs to nothing.
                guard let self, listening?.take.id == id else { return }
                hear(event)
            }
        }
    }

    func hear(_ event: VoiceEvent) {
        switch event {
        case .preparing(let share):
            if listening?.phase != .finishing { listening?.phase = .preparing(share) }
        case .listening:
            guard listening?.phase != .finishing else { return }
            if isAway, !isDemo { return stopListening() }
            listening?.phase = .hearing
            if !isDemo { announce("Microphone on") }
        case .heard(let words):
            listening?.take.hear(words)
            putWords()
        case .ended(let ending): endTake(ending)
        }
    }

    /// Puts what's been said so far where it goes.
    func putWords() {
        guard let listening else { return }
        switch listening.target {
        case .answer(let index):
            change { $0.write(listening.take.text, to: index) }
            pin(index)
        case .correction(let index):
            guard let correction = drafts[index]?.correction, checkPassage(of: index) else { return }
            drafts[index]?.correction.proposed = correction.fitting(listening.take.spoken)
        case .reply: remark?.text = listening.take.text
        }
    }

    func endTake(_ ending: Ending) {
        guard let ended = listening else { return }
        listening = nil
        hearing = nil
        if !isDemo { announce("Microphone off") }
        switch ending {
        case .finished: break
        case .cutShort:
            if case .answer(let index) = ended.target, !ended.take.spoken.isEmpty {
                change { $0.flagEnding(of: index) }
                announce("The last words weren’t confirmed. Check the ending.", waits: true)
            }
        case .failed(let failure):
            problem = Problem(text: failure.message, remedy: failure == .microphoneDenied ? .microphone : .none)
            announce(failure.message, waits: true)
        }
        // Typing always works, so it's offered at once when the microphone can't be used. One that was unplugged is nothing to type about.
        let opensTyping = if case .failed(let failure) = ending { failure != .inputChanged } else { false }
        switch ended.target {
        case .answer(let index): if opensTyping, place == .capture(index) { startTyping(index, selecting: nil) }
        case .correction(let index):
            if drafts[index]?.phase == .listening { drafts[index]?.phase = opensTyping ? .typing : .reviewing }
            // Nothing was said, and they've left it.
            if place != .scene(Role.allCases[index]), drafts[index]?.correction.changesSomething == false { drafts[index] = nil }
            if let change = correcting?.correction, change.changesSomething, correcting?.isStale == false { announce("“\(change.original)” becomes “\(change.proposed)”", waits: true) }
        case .reply: if place != .plan, remark?.text.trimmed.isEmpty == true { remark = nil }
        }
    }

    /// Turns the microphone off now. The words it already has are still confirmed, and nothing else comes on.
    public func stopListening() {
        waiting?.cancel()
        waiting = nil
        guard isListening else { return }
        listening?.phase = .finishing
        listener?.finish()
    }

    /// Waits for the words of a take that's being finished. If they don't come in time, the ones that show are kept
    /// and flagged, and anything that arrives later is dropped.
    func lastWords(within limit: Duration) async {
        guard let id = listening?.take.id, let hearing else { return }
        let late = Task {
            try await Task.sleep(for: limit)
            guard let listening, listening.take.id == id else { return }
            endTake(listening.take.hasInterim ? .cutShort : .finished)
            hearing.cancel()
        }
        await hearing.value
        late.cancel()
    }

    /// The app lost its place at the front, so nothing goes on hearing whoever is there. The demo hears nobody, so it plays on.
    public func leaveFront() {
        guard !isDemo else { return }
        isAway = true
        // A permission question takes the front too, and that isn't leaving. If they really have gone, it's turned off as it comes on.
        if listening?.phase != .starting { stopListening() }
    }

    public func returnToFront() { isAway = false }

    /// Something else is taking over, so it goes quiet.
    public func suspend() {
        stopListening()
        stopReading()
        cancelExport()
    }

    /// The window is going away.
    public func close() {
        stopReading()
        giveUpSilently()
        working?.cancel()
        cancelExport()
    }

    // MARK: Typing

    /// Opens the answer for typing, with a passage selected when there's one to look at.
    public func type(_ index: Int? = nil, selecting span: Span? = nil) {
        let index = index ?? question
        guard canAnswer, asked.answers.indices.contains(index) else { return }
        // The editor waits for the last words, so nothing it shows can change under the person.
        afterLastWords { $0.startTyping(index, selecting: span) }
    }

    func startTyping(_ index: Int, selecting span: Span?) {
        guard canAnswer else { return }
        stopReading()
        // It's open already, so there's only somewhere else in it to look.
        if typing?.question == index {
            if let span { typing?.look(at: span) }
            return
        }
        if typing != nil { endTyping() }
        if place != .capture(index) { go(to: .capture(index)) }
        let answer = asked.answers[index]
        typing = Typing(question: index, before: answer, selecting: span.flatMap { answer.text.text(at: $0) == nil ? nil : $0 })
    }

    public func typed(_ text: String) {
        guard let question = typing?.question else { return }
        let before = asked.answers[question].text
        typing?.isAdding = text.hasPrefix(before) || before.hasPrefix(text)
        change { $0.write(text, to: question) }
        pin(question)
        pausing?.cancel()
        pausing = Task { [weak self, typingPause] in
            try? await Task.sleep(for: typingPause)
            // Whoever stops for a moment has finished the word.
            guard !Task.isCancelled, let self, typing?.question == question, typing?.isAdding == true else { return }
            typing?.isAdding = false
            pin(question)
        }
    }

    public func endTyping() {
        guard let done = typing else { return }
        typing = nil
        change { $0.recordEdit(of: done.question, from: done.before) }
        // Now the last word is whole.
        pin(done.question)
    }

    /// Takes one of a question's suggested answers as it's worded.
    public func choose(_ option: String, for index: Int) {
        guard canAnswer, asked.answers.indices.contains(index) else { return }
        if typing != nil { endTyping() }
        // It takes the place of whatever was being said for this question.
        if listening?.target == .answer(index) { giveUpSilently() } else { stopListening() }
        let before = asked.answers[index]
        change {
            $0.write(option, to: index)
            $0.recordEdit(of: index, from: before)
        }
    }

    // MARK: Pins

    /// Looks for the phrases worth pinning, then for what the scenes show, all off the main thread.
    /// What comes back for text that has changed since is refused, and the newer text is looked at instead.
    func pin(_ index: Int) {
        guard round == nil, let role = Role(rawValue: index), brief.questions[index].role == role else { return }
        unpinned.insert(index)
        guard pinning == nil else { return }
        pinning = Task {
            let isDemo = isDemo
            repeat {
                while let index = unpinned.popFirst(), let role = Role(rawValue: index) {
                    let answer = brief.answers[index]
                    let text = isGrowing(index) ? answer.text.withoutUnfinishedWord : answer.text
                    let found = await Task.detached(priority: .userInitiated) {
                        isDemo ? Demo.phrases(in: text, role: role, keeping: answer.phrases) : PhraseFinder.find(in: text, role: role, keeping: answer.phrases)
                    }.value
                    if brief.pin(found, to: index, revision: answer.revision), place == .map, selection == nil { chooseSomething() }
                }
                let settled = brief
                let read = await Task.detached(priority: .userInitiated) { Story.read(settled, isDemo: isDemo) }.value
                if stories != read { stories = read }
            } while !unpinned.isEmpty
            pinning = nil
        }
    }

    /// The recognizer sends halves of words and so does whoever's typing, and half a word makes a wrong pin.
    func isGrowing(_ index: Int) -> Bool {
        typing?.question == index ? typing?.isAdding == true : listening?.target == .answer(index) && listening?.take.hasInterim == true
    }

    /// Waits until every pin is in.
    public func pinsSettled() async { await pinning?.value }

    // MARK: Selecting

    /// Selects a passage of an answer, or nothing.
    public func select(_ span: Span?, in index: Int) {
        guard let span, span.length > 0, brief.answers.indices.contains(index), brief.answers[index].text.text(at: span) != nil else {
            if chosen?.question == index { chosen = nil }
            return
        }
        chosen = Selection(question: index, span: span, revision: brief.answers[index].revision)
    }

    /// Selects the next pinned phrase for the keyboard: of this question, of a scene's answer, or of the whole map.
    public func selectNextPhrase(_ step: Int = 1) {
        guard correcting == nil else { return }
        let phrases = switch place {
        case .capture(let index) where round == nil && canAnswer: phrases(of: [index])
        case .scene(let role): phrases(of: [role.rawValue])
        case .map: phrases(of: brief.answers.indices)
        default: phrases(of: 0..<0)
        }
        guard !phrases.isEmpty else { return }
        var isCapturing: Bool { if case .capture = place { true } else { false } }
        let here = isCapturing ? typing?.selecting : selection?.span
        let now = phrases.firstIndex { $0.phrase.span == here && (isCapturing || $0.question == selection?.question) }
        let next = phrases[now.map { ($0 + step + phrases.count) % phrases.count } ?? (step > 0 ? 0 : phrases.count - 1)]
        // On the capture screen a phrase shows where it was said, as pressing its pin does.
        if isCapturing { show(next.phrase, in: next.question) } else { select(next.phrase.span, in: next.question) }
        announce("Selected “\(next.phrase.label)”")
    }

    /// The pinned phrases of these answers, in the order they were said.
    private func phrases(of questions: some Sequence<Int>) -> [(question: Int, phrase: Phrase)] {
        questions.flatMap { index in brief.answers[index].phrases.sorted { $0.span.start < $1.span.start }.map { (index, $0) } }
    }

    /// The map opens on something they may not have noticed they said: the time, when there is one.
    func chooseSomething() {
        guard selection == nil else { return }
        let all = phrases(of: brief.answers.indices)
        if let first = all.first(where: { $0.phrase.kind == .time }) ?? all.first {
            select(first.phrase.span, in: first.question)
            chosen?.isSuggested = true
        }
    }

    /// A pin on the capture screen: stops listening and shows where it was said.
    public func show(_ phrase: Phrase, in index: Int) { type(index, selecting: phrase.span) }

    // MARK: Reading aloud

    public func toggleReading() {
        if isReading { return stopReading() }
        guard case .scene(let role) = place, brief.answers[role.rawValue].isAnswered, correcting == nil else { return }
        // Never both at once: the microphone would hear it.
        afterLastWords { idea in
            idea.narrator.speak(idea.brief.answers[role.rawValue].text)
            idea.isReading = true
        }
    }

    public func stopReading() {
        narrator.stop()
        isReading = false
        speaking = nil
    }
}

extension String {
    /// The text up to its last space, for words that are still being said or typed. After a stop the last word is whole.
    var withoutUnfinishedWord: String {
        guard let last, last.isLetter || last.isNumber || last == "'" || last == "’" || last == "-" else { return self }
        guard let end = lastIndex(where: \.isWhitespace) else { return "" }
        return String(self[..<end])
    }
}
