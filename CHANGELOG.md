# Changelog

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
