# storyboard: research before the draft

2026-11-11. A sketch, not a plan. It comes from a chat in plumbbob about where checking an idea
against the world belongs. The answer split the work in two. Whether a plan is buildable on the
versions installed today, in this codebase, is plumbbob's question, asked when it plans
(`plumbbob/research/17-proof-reach-and-research.md`). Whether the idea is the right thing to
build at all is a question for alignment, and alignment is storyboard's.

Revised the same day, after reading it against the code: where a finding is kept, how it's
scored, and the query call dropped from the first build. Build step 1 landed the same day too;
[Built](#built) says where it differs from what's written above it. It ran live on 2026-11-13
([the record](../research/first-research-interview.md)).

Updated 2026-12-16. The [research checkpoint](#built) now lets the person correct the frame,
search for alternatives, skip the search and keep talking, or draft immediately. Set
`STORYBOARD_METHODS=1` to include studies of practical methods in the search.

## The idea

After the frame lens has heard the problem, storyboard looks outward before it drafts. Two
research lenses run side by side:

- **Competitive:** who already solves this problem, how they solve it, and where the person's idea
  differs.
- **Academic:** the methods, algorithms and papers that bear on the problem, and what they say
  about the approach the person has in mind.

What they find does not go straight into the draft. It comes back as questions, chosen the way
every other question is: by how much the answer would cut what the brief is unsure of. "Three
tools already queue retries this way; is yours different in what it keeps?" is a question with a
high score, because the answer either sharpens the scope or ends the project early, and both are
worth knowing before a line of keyframes is written.

## Starting point in November

- The frame lens already owns a `prior-art` slot, "What it starts from, replaces or learns from"
  (`lenses/frame/SKILL.md:27`), and asks about it from the person's memory alone
  (`lenses/frame/questions.md:146-158`). Research looks for what the person may not know.
- The scheduler already scores slots by impact times uncertainty and caps a round at four
  questions (`src/scheduler.ts:23, 42, 104-128`). A lens after the frame already waits until
  every frame slot has been asked about once and the impact-3 ones are Clear (D18
  (whole-frame-first), D15 (clear-threshold)).
- A slot that is Clear scores 0 (`src/scheduler.ts:43`). So a finding pinned to `prior-art` after
  the person has made it Clear would never be asked. That's why findings get slots of their own,
  below.
- Every lens is files: its slots, a static question bank and a rubric (`lenses/README.md`). Its
  slots have to land in a section of `keyframes.md`.
- The answers log has one entry kind per event of the core (`src/brief/log.ts:58-76`), and the
  brief replays from it, so a session survives a crash.
- Before the first build, no call reached the web. Every model call goes through one fascicle engine in
  `src/models/` (`src/models/open.ts:143-167`), and only `src/models/` may touch the network
  (`rules/model-calls-only-in-models.yml`).
- On `claude_cli`, the default frontier provider, calls started with no tools at all
  (`NO_TOOLS`, `src/models/call.ts:29-33`, which passes `--tools ''`), so a model cannot read the
  project (D21 (frontier-provider), in the 2026-10-28 build's `intent.md`).
- The pinned fascicle, 0.17.2, already takes `allowed_tools` on `claude_cli`, which it passes as
  `--allowedTools`. fascicle's own `examples/amplify/src/stages/researcher.ts` runs a
  `model_step` with `WebSearch` this way. So the first build step needs no upgrade.
- Fascicle 0.18.0 shipped `web_tools()`: a guarded `web_fetch`, and a `web_search` built from a
  search backend the app passes in (SearXNG or Brave, or a function of its own). Both run in the
  app's own process on any provider fascicle's tool loop drives. Only the native path needs it.

## Recommendation

Run research as a step between the frame lens and the intent lens, with its own model call per
lens. Keep each finding in the answers log, and ask about findings through a `research` lens with
slots of its own, so the scheduler weighs them unchanged. Keep the draft blind: research reads
the web, never the project, so C10 (draft-blind) stands as written.

## How it works

1. **When.** Research runs once, when the frame lens is through: the same wait that holds the
   intent lens today, so it needs no trigger of its own. `turn`'s `decide` gives a new next step,
   `research`, when the scheduler moves past the lenses before the one research fills and the log
   has no `researched` entry yet, the way it gives `classify` when the brief has no size. A person
   who has said done gets the draft immediately. Quick interviews and tiny projects skip research.
2. **The lenses.** The flow runs one call per enabled lens in parallel. Each call reads the
   occupied slots from the brief. The prompt asks the model to stay within six searches and
   ten fetches. Each lens returns up to five findings. Each needs a source URL, a slot and
   an assessment of what could change. A missing source invalidates the reply.
3. **The record.** The flow appends one `researched` entry to the log with every finding, before
   anything is asked. A session that resumes replays the findings from the log; it never searches
   again. A lens that fails, or finds nothing, is recorded too, with the reason, so the run can
   say so in one line.
4. **The `research` lens.** It's a lens in `lenses/research/`, ordered between frame and intent.
   Its two slots, both impact 2 so neither can hold the intent lens back past one question:

   | Slot | Holds | Impact | Lands in |
   | --- | --- | --- | --- |
   | rivals | What already does this, and how the person's idea differs from it | 2 | Intent |
   | methods | The methods and papers that bear on the approach, and what the person takes from them | 2 | Ideas |

   A research slot joins the board only once the `researched` entry holds a finding for it. A slot
   with no findings is never on the board, so it's never asked and never drafted as unreached.
5. **Back to the interview.** The flow gives `phrase` the strongest remaining finding for
   each selected slot and the questions in [the bank](../../lenses/research/questions.md).
   A question about a study explains the trade-off and asks whether the method is worth
   trying. Each research question raises one finding. The flow adds `(source: <url>)` so
   it's in the log with the question and the person sees it. A finding a question has raised is never handed
   to `phrase` again, whatever the answer, so a finding the person waves away isn't asked twice.
   The scheduler asks about the slot again while it's Partial, the lens is under its cap, and a
   finding about it is still to be raised. Every slot never asked comes first, the intent lens's
   among them, so a second finding is asked after the intent lens's first rounds.
6. **The draft.** The draft call reads the person's answers, which now include what they said
   about the findings. How the person's work differs from a thing found is what the work isn't,
   so it goes in the Intent, naming the thing by its name, once, and no source. What the person
   would borrow from a thing found can land as an Idea, and what they left open as a Question,
   each with its source. A finding never lands as a Decision: a person decides those.

## Provider and tools

The Claude CLI supports research. Native transport support is planned for build step 3.

- **Native transports** (`anthropic`, `openrouter`, or Ollama for the whole run): the lens calls
  get fascicle's `web_tools()`, from 0.18.0 on. Search needs a backend, named the way the provider
  is (`STORYBOARD_SEARCH=searxng` with a URL, or `brave` with a key). With no backend, the lenses
  run on `web_fetch` alone over the sources the person named, and the run says so in one line.
- **`claude_cli`**, as a proof of concept: the lens calls alone run with
  `--tools WebSearch,WebFetch` in place of `NO_TOOLS`'s `--tools ''`, and with those two as
  `allowed_tools`, so they can't be refused for permission. Nothing that reads a file is offered.
  It's the cheapest path to a first run, and it rests on the change to D21 settled below.

A turn that runs research can take minutes. The call that reaches the checkpoint shows
`research` with a short summary of the frame. The person can correct the summary first.
On providers without web tools the research step records why it couldn't run and the
interview continues.

## Outputs

- **Questions** in the interview, as above.
- **Session files** keep all findings and outcomes in `answers.jsonl` and `brief.md`.
- **Planned for step 4**, `research.md`, written beside the drafts when the person accepts them. Its first
  line is a stamp, `Researched 2026-11-11 · 2 lenses · 14 sources`, and under it each lens's
  findings, each with its source and what the person said about it. A plan that absorbs
  storyboard's drafts links this record rather than repeating the work, and plumbbob's own
  research asks only whether the plan is buildable.

## The map

- **`research`**, a new wiring module: it runs the lens calls through `models` and hands the
  findings to the flow. It goes in `fallow.toml`'s wiring zone, gets a row in
  `docs/architecture.md`, and `test/integration/layout.test.ts` changes with it, in the same
  change as the code.
- **`models`** gains a fifth call, `research`, with its own system prompt and zod schema, and a
  refusal for a reply that fails it, like the other four.
- **`brief`** gains the `researched` entry kind, and a question's finding ids.
- **`turn`** gains the `research` next step and the event it waits for.
- **`draft`**'s prompt and rubric put a difference from a finding in the Intent, and carry a
  finding's source onto an Idea or a Question.

## Build order

1. *Built, 2026-11-11, and run live on 2026-11-13.* The competitive lens alone on `claude_cli`,
   feeding the `rivals` slot. That proves the loop: finding, log, question, answer, draft. One
   live interview on a fresh idea ran it, written up in
   [`research/first-research-interview.md`](../research/first-research-interview.md) the way
   the redrafts were. The loop held: one finding of four was raised, and what the person said
   about it reached the Intent, a Taste item, a Decision and an Idea. The record lists what the
   run missed, and what was fixed after it.
2. *Built, 2026-12-16.* The academic lens and the `methods` slot, enabled on request.
3. The native path: fascicle 0.18.0, `web_tools()` and a search backend.
4. `research.md` and its stamp.
5. A separate query call, which turns the frame into a research brief: the problem in a sentence,
   the nearest things it could be mistaken for, and what the person said they start from. Only if
   the first runs show the lens calls searching for the wrong thing.

## Tests

No test reaches the network (C1 (offline-gate)). The lens calls run against a scripted engine,
and later against `web_tools()` with a search function that returns fixtures, as the other model
calls' tests do. Tests cover these cases.

- A session resumed after a `researched` entry replays its findings and runs no lens call.
- An interview through a finding the person waves away never hands that finding to `phrase`
  again.
- A research slot with no findings is never asked, and never drafted as "what the interview
  didn't reach".
- The closest useful fit within each impact group stays first. Only the highest ranked
  remaining finding for each selected slot reaches the next question.
- When one search fails, the other lens's findings and the failure both survive replay.
- Skipping the search runs neither lens and continues to intent.

## Settled

- **`claude_cli` research calls may use the CLI's web tools** (Rob, 2026-11-11: "quick poc is
  fine"). D21 runs every frontier call with no tools so the model cannot read the project, and
  web search and fetch read no project file. The research calls alone get `WebSearch` and
  `WebFetch`; every other call keeps `NO_TOOLS`. The exception is written where D21 is in force:
  `docs/architecture.md`'s `models` row, the README, and `src/models/call.ts`. The 2026-10-28
  build's `intent.md` is a record of that build, and stays as it was. The native path in build
  step 3 stays in the plan, so the proof of concept is not the only way to run research.
- **Findings live in the log** (Rob, 2026-11-11, on the revision). One `researched` entry holds
  them, so a resumed session never searches again and the waved-finding test has something to
  replay from.
- **A `research` lens with slots of its own** (Rob, 2026-11-11), between frame and intent, instead
  of findings pinned to frame or intent slots. The scheduler's wait stays as it is.
- **Research prefers the newest sources** (Rob, 2026-11-13, after the first live finding cited a
  2015 review: "that is the primary purpose of search, as opposed to the model's own training: to
  discover what is new and different in the outer world"). The call is given the turn's date,
  prefers pages from the last year or two and the thing's own site over an article about it,
  gives a page's date when it shows one, and leaves out what looks gone unless it's still the
  closest thing there is.
- **`rivals` lands in the Intent** (Rob, 2026-11-13, after the first live interview). The slot
  landed in Ideas, so the first draft held two Ideas that began "Unlike Momentum, mine ...", each
  with its source, and the correction on them was "I5 and I6 aren't ideas, they're how mine
  differs from Momentum, which the Intent and T4 already say". A difference is what the work
  isn't, so the slot feeds the Intent's "what it isn't" now: the thing is named once, with no
  source, since the log and `brief.md` keep it and `research.md` will (build step 4). What the
  person would borrow, or left open, is still an Idea or a Question with its source.
- **No query call in the first build** (Rob, 2026-11-11). The lens calls read the frame's slots
  directly; the query call comes back only if the searches miss (build step 5).

## Built

The current behavior includes both build steps.

- **One search by default.** The competitive search fills `rivals`. On a turn that runs
  research, `STORYBOARD_METHODS=1` adds a parallel academic search for the `methods` slot.
  It looks for an original study with a result that bears on the person's constraints.
  A method the person wants to try lands in Ideas, with the study's source. A method the
  person dismisses stays out of the plan.
- **Rank by consequence.** The model labels each finding by what could change. Findings
  that could change scope come first, followed by a change of approach, then a detail.
  The model ranks ties by fit to the person's needs. The log keeps that order using stable
  IDs such as `competitive-1` and `academic-1`. A resumed session needs no fresh ranking.
- **The lens says research fills it.** A lens's frontmatter can say `source: research`, and its
  slots join the board only once a finding bears on them. Research runs after the first lens, so
  the loader refuses such a lens first.
- **A finding is raised once.** The scheduler adds one rule: a slot research fills is worth asking
  about only while a finding about it is still to be raised. A question raises one finding, and
  the replay refuses a question that raises a finding research never found, one raised before, or
  one about a slot it doesn't ask about.
- **`brief.md` shows what happened.** It lists each finding, whether the interview raised it
  and its source. A skipped search, failed search and completed search with no useful
  findings have distinct notes.
- **At the checkpoint**, Enter starts research, `skip` continues to the intent lens and
  `/draft` drafts immediately. For a scripted turn the corresponding inputs are an empty
  answer object, `--skip-research` and `--done`. A correction under the `frame` key
  returns an updated checkpoint.

## Open questions

1. **How should research treat an existing project?** The current flow offers the same
   checkpoint. Whether and how to exclude the person's own repository remains open.
2. **Is six searches a lens enough?** Lean: start there, record the count in the stamp, and move
   it once real interviews show whether findings run out or the cap does.

## Sources

Local pass only, 2026-11-11: `lenses/README.md`, `lenses/frame/SKILL.md`,
`lenses/frame/questions.md`, `src/scheduler.ts`, `src/turn.ts`, `src/brief/log.ts`,
`src/models/open.ts`, `src/models/call.ts`, `rules/model-calls-only-in-models.yml`,
`docs/architecture.md`, and fascicle's `research/web-tools-spec.md`, `CHANGELOG.md` (0.18.0),
`src/engine/providers/claude_cli/argv.ts` and `examples/amplify/src/stages/researcher.ts`.
