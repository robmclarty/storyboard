# Changelog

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
