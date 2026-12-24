# Storyboard Studio for Mac

Design proposal · 23 December 2026 · Built in [`apps/StoryboardStudio`](../../apps/StoryboardStudio/README.md)

[Jump to the illustrated brief](#3-play-the-brief-as-three-scenes) · [Interview contract](../../README.md#one-turn-a-call-with-json-on-stdin) · [Architecture](../architecture.md)

**Let someone talk through a rough idea, see it happen, then fix what we got wrong.**
The first useful result should arrive while the person is still talking. By the time
they read a plan, they should already have watched a person try the idea, pictured
success and caught a mistake.

The example follows a solo hiker recording a trail journal. The eight mockups follow
one interview from the opening question through a correction to the published plan.
They're what the app is held to, and [what was built](#what-was-built) says where it differs.

## 1. Capture one thought at a time

![A live transcript under sunrise ridges. Trail journal, solo hikers and voice notes appear as pins in the matching colors.](studio/capture.jpg)

Keep this composition. One large question in open sky, the voice moving the hills,
and a stable band for the person's words and controls. The picture shows the optional
demo. **New idea** opens an empty session with the mic off, without example words,
suggested answers or landmarks.

- Ask the [three intake questions](../../lenses/frame/questions.md#intake) in order, one at
  a time. Space or the mic toggles dictation. **Type** opens the same answer for editing.
  Space inserts a space while editing. Switching input stops the mic and keeps the text.
- Start the meter as soon as audio arrives. The ridges follow smoothed volume.
  Show interim words with less emphasis. Pin up to three stable, verbatim phrases per
  answer. A revised recognition result can move or remove a pin. Never interrupt for
  confirmation while someone is speaking.
- Selecting a pin stops listening and brings the source sentence into view with the
  phrase selected. Preserve the whole answer even when only the latest lines fit.
  On stop, finish the current take before editing. If that fails, keep the last visible
  words and flag the ending for review. Discard any later callbacks from that take.
- **Next** keeps the answer locally and changes the question. Silence never advances.
  Offer **Skip** separately. After the last answer, open the first scene. The map is
  available throughout and costs no extra step.

## 2. Turn the landscape over

![Three islands connected by a dotted route. Selecting Two weekends on Success and time reveals the original sentence.](studio/map.jpg)

The camera tilts overhead. The contour lines of the hills become the edges of three
islands. Each represents one answer. The dotted line shows interview order. Island
size, distance and elevation carry no score.

Select an island to open its scene. Select a small marker to read the sentence that
gave rise to it. Here, the time budget is one click away even though the speaker
mentioned it in passing. **Edit answer** returns to that sentence. **Play brief**
starts at the first scene, with sound off until requested.

Keep the islands in place when answers change. Give an unanswered island a dashed
outline, the actual question and an **Answer** action. A question someone explicitly
skipped says **Skipped**. Keep the same controls available in an ordered list for
people who prefer text or use a screen reader.

## 3. Play the brief as three scenes

The **Brief** tab is a filmstrip. Each frame shows one thing about the project that
the person can judge. Hold the quoted answer, controls and thumbnails still while the
scene changes. Left and Right move between scenes outside an editor. Selecting a
thumbnail jumps directly there. Stop at each frame, including after read-aloud.

### Scene one · Who is this for?

![A lone hiker on a ridge leaves a voice note. A dotted line reaches a glowing audio marker above the valley.](studio/idea.jpg)

The first pin leaves the transcript and lands across the valley. Someone can see
the relationship between the hiker, the note and the place. **Read aloud** speaks
only the words under **Your words** using a local voice. Stop speech before dictation.
No recording is needed for playback.

### Scene two · What would count as success?

![At dusk the same marker glows at the end of a route. The answer names a phone in a pocket and two weekends.](studio/success.jpg)

Pull back. The marker remains recognizable as the light changes. A single line
traces the return journey. Keep both the observable outcome and time budget visible.
The journey illustrates the goal. It does not commit the product to navigation,
an alert or a particular location technology.

### A correction happens inside the scene

![The valley stays in place. Two weekends is struck through and two Saturdays is proposed. Cancel, Edit text and Use correction remain available.](studio/correct.jpg)

Select **two weekends**, choose **Correct** and say “two Saturdays”. Stop recording.
Show the old and proposed text together with the resulting sentence. **Cancel**
restores the original. **Edit text** allows a precise change. **Use correction**
changes only the selected span. Announce the replacement and offer Undo.

Without a selection, edit the whole answer with a preview. If a selected passage
changed during dictation, ask the person to select it again. Never do a global
replacement. After applying this edit, the island, frame, read-aloud and outgoing
second answer must all say “two Saturdays”. The first and third answers stay identical.

### Scene three · What must stay protected?

![The return route fades into a moonlit lake. A lock and a muted bell accompany the complete sentence about both prohibited behaviors.](studio/limits.jpg)

Let the route go dark and the lake settle. Make the negation impossible to miss.
Both limits remain in the sentence. A pin for “share my location” on its own would
reverse the meaning. Use the entire negative clause or omit the pin.

**Draft plan** opens the handoff. Name the project folder, show which text will go
to the configured models and let the person go back. The illustrated path uses
Quick mode. **Send answers** submits once. Choosing a thumbnail, reading aloud,
playing the brief or finishing a correction never sends answers.

## 4. Review what will actually be written

![A dark reading surface holds the staged Markdown over the evening valley. The intent now says two Saturdays. The Write button names keyframes.md.](studio/proof.jpg)

Keep the last landscape visible and still. Give the text enough contrast to inspect
punctuation. The visual brief ends where engine review starts.

1. Present every review chunk in order, including changes, removals, unresolved checks,
   skipped topics and sources. Show the full text, selectable and scrollable. A spoken
   correction becomes editable text for that chunk. A pass requires an explicit action.
2. After the last chunk, let the engine redraft if needed. Replay the changed review.
   Return visits to the three illustrated answers are read-only once submitted.
   Any further correction goes through the engine's current review action.
3. At final approval, show the destination and exact staged file. The mockup shows a
   short plan after review. Keep **Back to scenes** and **Correct** available.
   **Write keyframes.md** is the only publishing action. No default Return key, voice
   phrase, timeout or end of playback can trigger it.

### Finish on the original sunrise

![A folded paper plane follows a multicolored trail over the hills. The written file path and buttons to reveal the file or copy the agent snippet appear below.](studio/written.jpg)

Only after the engine confirms the write, fold the reviewed sheet into a paper plane.
Let it follow the opening waveform once. Leave the actual path and actions in place.
**Reveal in Finder** selects the file. **Copy agent snippet** copies the returned text
and explains where it belongs. Never change the agent instructions automatically.

## How to build the experience

### Make the art work for other ideas

Use a small collection of locally drawn layers. The three authored trail illustrations
show the target quality. A fresh project must work without an illustration service.

| Scene | Visual rule | Example for a music practice tool |
| --- | --- | --- |
| Idea | Bring a person and one object together | A musician marks a difficult phrase on a waveform |
| Success | Keep the object and show the observable change | The marked phrase plays back twice |
| Boundaries | Stop or shield the forbidden action | A muted sharing control sits beside a private take |

Use only details supported by the answer. If the subject is unclear, reuse the
abstract ridges, a highlighted phrase and a ripple. Fall back to the intake question
for the heading. Titles, scenery and icons are presentation only. Never include
them in a model prompt or turn them into requirements. Do not make the person
pick a style before speaking.

### Composition and motion

- At 1200 × 820 points, reserve the top 72 for navigation. Give the scene roughly the
  upper two thirds. Fade into ink at the transcript. Keep the main action reachable
  in the same lower band. At narrow widths or larger type, shorten the illustration
  first, collapse the filmstrip to a labeled position control and let text scroll.
- Use a system serif for the question and scene titles, system sans for answers
  and controls, and monospace for the exact plan. Use ink `#0C1B2A`, paper `#FFFAF0`,
  mint `#79E3D1`, apricot `#FFB384` and lilac `#C6B6FF`. Pair color with a label,
  shape or underline. Keep normal text at least 4.5 to 1 against its background.
- Target 150–220 ms for a pin to settle, 350–500 ms for a scene change and up to
  700 ms for the map tilt. Interrupt an animation immediately on input. A still
  scene stops redrawing. Reduce Motion uses an immediate state change or a short
  dissolve. Keep mic status, selection, correction and success readable without motion.
- Give every action a keyboard route and accessible name. Announce complete sentences,
  changes in mic state and errors. Ignore decorative layers and interim word churn.
  Read-aloud is optional and never starts in response to a screen reader.

### Native client and planner

Build the proposed Mac client in SwiftUI. Draw procedural layers in Canvas, cache
static contours and profile before moving expensive drawing to Metal. Keep audio
capture, on-device recognition, phrase extraction and planner work off the main
thread. Use the [existing flow](../architecture.md#front-ends) as the authority for
session state. This proposal leaves the planner, its module boundaries and the
order of the other planned front ends unchanged.

| Event | Contract |
| --- | --- |
| Start | The native build targets a new project in Quick mode first. Start `storyboard turn --quick --json --no-input` in the selected project. Use the returned question IDs and wording. Keep the same directory and slug. |
| Capture | Keep a local draft per question, with a revision and ranges into the current text. Discard stale ranges on edit. The CLI has no per-word evidence or partial JSON save operation. Keep unsent drafts in memory for this first build and warn before discarding them. |
| Send | Send one JSON object on stdin keyed by `intake-1`, `intake-2` and `intake-3`. Omit only explicitly skipped IDs. Require one real answer. A partial submission advances the round. Quick mode skips web research. |
| Playback | Render `chunk.text` with its position and total from `place` and `of`. Reply under the returned ID with an empty string to pass or the reviewed correction to change it. At `accept`, send further corrections under its ID. |
| Preview | The `accept` payload has an ID only. [`storyboard preview --json`](../../README.md#read-the-exact-plan-before-accepting-it) gives the exact staged text, destination and check verdict, bound to the reviewed revision, and writes nothing. Never reconstruct the file from chunks. |
| Publish | Only at `accept` invoke `turn --json --accept --revision` with the reviewed revision, on deliberate activation. Require it to match at publication. A mismatch requires fresh review. Preserve the engine's check and refusal to overwrite. Only `accepted` supplies the final path and snippet. |
| Resume | Inspect with `status --json` before resuming. Keep submitted history distinct from local edits. If another client has advanced the session, refresh before acting. Never retry a submission or publication blindly. |

Full interviews can reuse the scenes later. Preserve the research checkpoint.
An empty turn there can start a search, so inspecting a session must be read-only.
The first build excludes existing-project surveys, design generation and follow-on
spec publication.

### Failure states

| Condition | What the person sees and keeps |
| --- | --- |
| Mic access denied or local speech unavailable | Focus the editor and retain the text. Never fall back to sending audio elsewhere. |
| Device changes, app loses focus or window closes | Stop capture and indicate mic off. Preserve visible words while the session is open. Keep no audio recording. |
| Slow planner | Leave the filmstrip usable. Show the pending operation with elapsed time, without a fabricated percentage. Prevent duplicate sends. |
| `no-planner` | Explain the tiny change using the engine message. Let the person copy the answers. No write confirmation. |
| `refused`, `error` or unavailable check | Keep the scene, show the exact problem and disable writing. Offer correction or retry only when the current engine state permits it. |

## Acceptance walkthrough

1. On a fresh project, dictate then type in the same answer. Pause for ten seconds.
   Nothing advances. Every visible pin selects the right passage after editing.
2. Replay the example with the time correction. Inspect the outgoing JSON. Only
   the intended phrase changes. Repeat with Cancel and Undo. Both restore the original.
3. Skip one answer. Visit its island and frame. No invented text appears. Confirm
   the missing ID is omitted only after explicit skip.
4. Run without a mic, with Reduce Motion and using only the keyboard. Finish the same
   review, including a long answer and a negative constraint, without losing content.
5. Exercise the [turn contract](../../test/contract/turn-json.test.ts) with a fake
   planner. Test a changed plan, a failing check and an existing destination. None
   may show the plane. A successful write must match the reviewed bytes.
6. On a reference Apple silicon Mac, measure a minute of dictation while simulating
   a slow model. Target a 95th percentile under 50 ms from audio callback to meter
   update and under 16.7 ms per active animation frame at 60 Hz. Record hardware,
   window size and dropped frames. These are targets to verify.

## What was built

The app does everything on this page. These are the places where it chose something else or
went further:

- **The land is drawn in Metal.** Profiling asked for it. [The app's
  numbers](../../apps/StoryboardStudio/README.md#how-fast-it-is) have both versions. The figures
  over the land are still Canvas.
- **A full interview can be finished in it.** The app starts Quick interviews. It also opens a full
  one begun at the terminal, with its further rounds and its choice of whether to search the web.
- **⌘↩ goes on, and never sends, writes or searches.** Those have keys of their own, so holding one
  key can't publish anything.
- **Two small differences from the drawings.** The filmstrip keeps **Success & time** on one line, and
  the selected phrase has rounded corners.
