# Changelog

## v0.4.3 — 2026-12-26

`storyboard part` now tells you how to bring a part's plan under your project's own `keyframes check`.

### Changed

- Storyboard checks plans with keyframes 0.5.1, up from 0.3.0. This version follows the Map in the root `keyframes.md` to the plans of a project's parts. The keyframes text storyboard gives a project's agents comes from it too.

### Fixed

- `keyframes check` run at a project's root never read a part storyboard wrote, so it passed whatever the part said. Where the Map already led to a folder beside the part, it warned `orphan-plan` instead. `storyboard part` now gives the Map entry to add to `keyframes.md`, in the preview and after `--accept`. Storyboard still doesn't edit the root for you.
- Adding that entry word for word doesn't stop you drafting another part or a spec. `storyboard preview` of the accepted plan, and the export for Runciter, do still say that `keyframes.md` has changed.

## v0.4.2 — 2026-12-24

Storyboard doesn't read or write through a link in a session's folder.

### Security

- A project you got from somebody else could hold a link at, say, `.storyboard/<slug>/brief.md`, leading to a file outside the project. An interview there wrote over that file. This has been so since v0.2.0. Now a command stops before it reads or writes a session that has a link among its files or folders, and says which one it is. If you keep `.storyboard` somewhere else through a link, move it into the project.

## v0.4.1 — 2026-12-24

Undo in Studio's export sheet and in Settings now changes what gets exported or saved, not only the words you see.

### Fixed

- Studio: ⌘Z and ⇧⌘Z in the export sheet and in Settings change the value as well as the words in the field. Before, the field showed your earlier words while the export or the saved setting kept the ones you had undone.
- Studio: the speed test, `scripts/bench`, plays its recording into the app again. In 0.4.0 it listened through the Mac's microphone instead. It kept a count of the words, but no sound and no text.

### Internal

- Studio's window tests cover undo and redo in the export sheet, undo in Settings, leaving the sheet with corrections in it, and ⌘Q while the sheet is open.
- `scripts/bench` ignores keys and clicks, so a stray one can't stop its dictation, and stays in front of an app that fills the screen. Its report says whether it was listening throughout, and the app's guide shows what it measured.
- A compiler warning in Studio now stops a test build. The mistake with the microphone had only shown up as a warning.

## v0.4.0 — 2026-12-23

Talk an idea through in a native Mac app, read the exact plan before it's written and export it for Runciter.

### Added

- [Storyboard Studio](apps/StoryboardStudio/README.md) is a native Mac app for the planner. Talk or type through three questions, see your words as a map and three illustrated scenes, and correct any phrase. Then read the exact file before it's written. Speech is recognized on your Mac, and no audio is kept or sent. The app runs the planner's own CLI, so an interview can start at the terminal and finish in the app. Build it with `apps/StoryboardStudio/scripts/build` on macOS 26.
- `storyboard preview` shows the staged plan word for word, where it would go and what `keyframes check` makes of it. It writes nothing. `storyboard turn --accept --revision` publishes the text you read, or refuses if the plan has changed since.
- For front ends, `turn --json --progress` reports each step on stderr, and `status --json` includes what the person has said so far.
- Studio: **Export for Runciter…** (⇧⌘E) shows the two files Runciter would get from a written plan, `keyframes.md` and `storyboard.json`. You can correct the goal, the budget and each milestone first. Words that came from something you corrected, and that you haven't touched, follow your correction. Both files go in a new folder you choose, outside the project and outside any Git checkout. If you chose a folder inside a checkout, the message names the checkout, such as your home folder, so you know which one to choose outside of. Nothing is sent to Runciter. Cancelling or leaving the sheet with corrections in it asks first, including Escape and going back to your idea from the example.
- `storyboard-export`, in `apps/StoryboardExport`, does the same from the command line. It checks that `keyframes.md` is the plan in a `storyboard preview --json`, but not that anyone accepted it.
- `storyboard preview` shows a plan that was already accepted, the same way it shows a staged one, while `keyframes.md` is still exactly what was accepted. In text it says that this is the accepted plan and whether it still passes `keyframes check`. It still writes nothing and never moves the session on. If the file has been edited or removed, it refuses and says which.
- Studio: a plan written before you opened the project can be exported for Runciter, as long as `keyframes.md` hasn't changed since it was accepted. Studio asks `storyboard preview` when you start an export, and again each time until the plan's check has passed, so a file that was put back, or a check that ran out of time once, doesn't stop the next try. The button says "Checking the plan…" while it asks. When the file was edited or removed, the sheet and `storyboard preview` give the same reason. A link in its place is the exception: `storyboard preview` says the file has changed, and Studio says that, or that it's a link if Studio already had the plan before the link appeared.

### Fixed

- Stopping `storyboard` with Ctrl-C or a signal also ends the model command it started, which used to go on working and spending.
- Studio: ⌘Z and ⇧⌘Z undo typing in the export sheet and in Settings. Over either one, ⌘Z no longer undoes a step of the idea behind it.
- Studio: the demo's plan states its budget as “Budget: two weekends.”, so the export reads it with nothing left to fill in.

### Internal

- Both apps have their own builds and tests, which `pnpm check` doesn't run. Tests that open windows start only with `RUN_GUI_TESTS=1` on that one command.

## v0.3.0 — 2026-12-16

Start with three answers, see what storyboard understood and review a first draft. You can pause between questions, return later or keep exploring decisions in a longer interview.

### Added

- `storyboard turn` now runs the interview interactively at a terminal. Each complete answer is saved as you go. Use `/pause` to stop and run the same command to resume.
- `storyboard turn --quick` goes from intake to a draft without web research. During a longer interview, `/draft` uses what you've answered so far.
- `storyboard status` shows your last saved answer and what comes next. Use `/rate` or `storyboard rate` to record annoyance from 1 to 5. Ratings stay local and separate from model input. `status --json` includes ratings, question counts, corrections and elapsed time.
- The Claude CLI can search for alternatives after you review the working brief. You can correct the brief or skip the search and continue the interview. Set `STORYBOARD_METHODS=1` to include academic methods.
- `storyboard inspect` surveys an existing project locally. Start with `turn --existing` and select documented rules with `--from`. Source tables in the session folder trace plan items back to those rules.
- After accepting a root plan, use `storyboard part` to preview a plan beside a component or under `docs/plans/<concern>/`. Use `storyboard spec` to turn accepted scenarios into a behavior spec. Each requires its own `--accept` to publish.

### Changed

- Interview questions draw on concrete examples, counterexamples and trade-offs. Each topic gets the strongest relevant research finding still to discuss. The brief records skipped, empty and failed searches.
- Quick mode presents short plans in a single review. Later reviews highlight additions, edits, removals and renumbering. Acceptance checks that the staged plan still matches the reviewed text.
- For a single turn at a terminal, use `--no-input` or `--json`. Piped input still works as before. Older sessions without saved plan text need a new interview to produce a part or spec.

### Fixed

- Answers containing only punctuation no longer advance the interview. Failed interpretation can be retried without retyping saved terminal answers.
- Drafts keep the time budget in the intent, ask about missing checks for constraints and track which scenarios a correction names.

### Internal

- The [interview benchmark](docs/research/benchmark.md) checks two scripted interviews for missing facts, unsupported claims and time to first draft. It also describes how to measure annoyance with real users.

## v0.2.0 — 2026-11-02

The first release. storyboard interviews a person broad to narrow and drafts a `keyframes.md` they correct before it's written.

### Added

- `storyboard turn` runs an interview one turn at a time, from intake's three open questions to an accepted `keyframes.md`, and `--json` gives front ends the same output.
- The `/storyboard:storyboard` Claude Code skill asks each round with `AskUserQuestion` and plays the draft back one chunk at a time.
- The frame and intent lenses have slots, question banks and rubrics. They cover what the person makes, what the work isn't, testable constraints, concrete decision forks and ideas.
- The scheduler ranks questions by impact times uncertainty. It finishes the frame before the intent lens, asks every slot once before any twice, and caps a round at four questions and a lens at six.
- The drafted plan has Intent, Principles, Constraints, Scenarios, Taste, Questions and Ideas. Scenarios are lifted from what the person said done looks like, and a Question carries a lean only from the question it answers.
- When a constraint's answer names a test and its file, the draft writes a `held-by:` pointer marked `(new)`, and the emitter writes keyframes' full pointer and `paths:` grammar.
- Accept writes the plan only when `keyframes check --strict` passes, then hands over keyframes' agent snippet for `AGENTS.md`.
- Models are reached through fascicle: a local model for intake, and a frontier model on the claude CLI, Anthropic or OpenRouter.
- Each interview keeps its answers log, brief and staged draft in `.storyboard/`, and running it again resumes where it stopped.

### Internal

- Two live redrafts of keyframes' own plan, each compared with the hand-written original, are recorded in `docs/research/`.
- A checkride gate covers types, lint, tests, docs, links and spelling, and ast-grep rules keep each ring and effect in its own module.
