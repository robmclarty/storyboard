import Foundation
import StudioCore
import StudioVoice

/// Changing one passage of an answer and nothing else in it, and writing back about the plan.
extension Idea {
    /// Starts a correction of what's selected, by voice, or of the whole answer in the editor when nothing is.
    public func correct() {
        guard case .scene(let role) = place, canCorrect, correcting == nil, brief.answers[role.rawValue].isAnswered else { return }
        stopReading()
        clearProblem()
        // The last words said for this answer may be part of the passage.
        afterLastWords { idea in
            let index = role.rawValue, span = idea.selection?.question == index ? idea.selection?.span : nil
            guard idea.correcting == nil, let correction = idea.brief.correction(of: index, at: span) else { return }
            idea.correcting = Correcting(correction: correction, phase: .reviewing)
            // The demo has a voice for one correction. For any other it hands over the keyboard.
            if correction.isWhole || (idea.isDemo && correction.original != Demo.time) {
                idea.correcting?.phase = .typing
            } else {
                idea.speakCorrection()
            }
        }
    }

    /// Listens for the words to use instead. Anything said for it before is said again.
    public func speakCorrection() {
        guard let correction = correcting?.correction, checkPassage(of: correction.question) else { return }
        if listening != nil { giveUpSilently() }
        correcting?.phase = .listening
        correcting?.problem = nil
        correcting?.correction.proposed = correction.original
        listen(.correction(correction.question), after: "", with: isDemo ? ScriptedListener(Demo.spokenCorrection, pace: demoPace * 2, cue: demoCue) : microphone())
    }

    public func typeCorrection() {
        guard correcting != nil else { return }
        afterLastWords { if $0.correcting?.isStale == false { $0.correcting?.phase = .typing } }
    }

    public func typedCorrection(_ text: String) {
        correcting?.correction.proposed = text
        correcting?.problem = nil
    }

    /// Shows the correction to look over before it's used.
    public func reviewCorrection() {
        guard correcting?.phase == .typing, let correction = correcting?.correction else { return }
        correcting?.phase = .reviewing
        announce("It would read: \(correction.isWhole ? correction.proposed : brief.sentence(with: correction))")
    }

    public func cancelCorrection() {
        guard correcting != nil else { return }
        giveUpSilently()
        correcting = nil
        announce("Correction canceled. Nothing changed.")
    }

    /// Changes the passage and nothing else.
    public func useCorrection() {
        guard let correcting, correcting.canBeUsed, checkPassage(of: correcting.correction.question) else { return }
        let correction = correcting.correction
        do {
            try brief.apply(correction)
        } catch .empty {
            self.correcting?.problem = "That would leave nothing in the answer. Skip the question instead."
            return
        } catch {
            _ = checkPassage(of: correction.question)
            return
        }
        self.correcting = nil
        select(correction.isWhole ? nil : Span(correction.span.start, correction.proposed.utf16.count), in: correction.question)
        pin(correction.question)
        say(correction.isWhole ? "Changed the whole answer" : "Changed “\(correction.original)” to “\(correction.proposed)”", canUndo: true)
    }

    /// Whether the passage is still the one that was selected. If it isn't, the correction can't go on.
    func checkPassage(of index: Int) -> Bool {
        guard let correction = drafts[index]?.correction else { return false }
        if brief.stands(correction) { return true }
        drafts[index]?.isStale = true
        drafts[index]?.phase = .reviewing
        drafts[index]?.problem = "That passage changed while you were correcting it. Select it again."
        if listening?.target == .correction(index) { giveUpSilently() }
        return false
    }

    // MARK: Writing back about the plan

    /// Whether the reply is open in front of the person. One they left stays written, and opens again when they come back to something it can answer.
    public var isReplying: Bool { place == .plan && remark != nil && replyID != nil }

    /// Whether the reply can go. What goes is what shows, so its last words have to be in.
    public var canSendRemark: Bool { isReplying && work == nil && planner != nil && listening == nil && remark?.text.saysSomething == true }

    /// Opens a reply to what's under review.
    public func startRemark() {
        guard work == nil, remark == nil, place == .plan, replyID != nil else { return }
        clearProblem()
        remark = Remark()
    }

    /// Once it's on its way it's not theirs to change until the planner has answered.
    public func typedRemark(_ text: String) { if isReplying, work == nil { remark?.text = text } }

    public func toggleRemarkDictation() {
        guard isReplying, work == nil else { return }
        if isListening || waiting != nil { return stopListening() }
        afterLastWords { idea in
            guard let remark = idea.remark else { return }
            idea.listen(.reply, after: remark.text, with: idea.isDemo ? ScriptedListener("Make it two Saturdays.", pace: idea.demoPace, cue: idea.demoCue) : idea.microphone())
        }
    }

    public func cancelRemark() {
        guard isReplying, work == nil else { return }
        giveUpSilently()
        remark = nil
    }
}
