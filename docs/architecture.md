# storyboard: architecture

This is the map the first build fills. It follows [the sketch](specs/initial_sketch.md): one
planner, one loop over one brief, and lenses instead of agents. Two files hold the map, and the
gate runs both:

- **`fallow.toml`** holds the rings: which ring each module is in, and which rings it may
  import.
- **`rules/`** holds the doors: the one module allowed each effect.

If this page and those files disagree, the files are what the gate enforces, so fix this page.
A module's ring changes in both places, in one commit.

Until storyboard has a `keyframes.md` of its own, this page stands in for its Map.

## The containers

```mermaid
flowchart LR
  P([Person])
  subgraph fronts[Front ends]
    CC[Claude Code plugin<br/>skills/storyboard]
    CLI[storyboard CLI, asking at a terminal,<br/>and ACP server for Zed]
    MAC[Storyboard Studio, the Mac app<br/>apps/StoryboardStudio]
  end
  subgraph sb[storyboard]
    F[flow: the loop]
    C[core: brief, scheduler, turn,<br/>emit, adapters, place]
  end
  P <--> CC
  P <--> CLI
  P <--> MAC
  CC -->|one turn at a time| CLI
  MAC -->|one turn at a time| CLI
  CLI --> F --> C
  F --> M[(models: the local<br/>model and the frontier)]
  F --> S[(.storyboard/slug/<br/>brief and answers log)]
  F --> R[(the project<br/>being planned)]
  F --> K[keyframes check]
  S --> O[keyframes.md, spec.md,<br/>design/, architecture.md]
  O --> T[volley, plumbbob,<br/>runciter, ridgeline]
```

- **The brief is the state.** It lives in files, so a turn can run from the CLI, from Zed over
  ACP, or from the Claude Code skill, and a session started in one can carry on in another.
- **Only the main loop asks.** Subagents keep three jobs: reading a repo into a summary,
  rendering design tiles, and sampling competing drafts.
- **Local first.** The local model classifies intake and the frontier model asks
  and drafts. No telemetry.

## The rings

```mermaid
flowchart TD
  subgraph shells
    direction LR
    cli
    prompt
    acp
    index
  end
  subgraph wiring
    direction LR
    intake
    lens
    research
    review
    parts
    draft
    flow
  end
  subgraph edges
    direction LR
    models
    store
    repo
    keyframes
  end
  subgraph core
    direction LR
    brief
    scheduler
    turn
    emit
    adapters
    place
  end
  shells --> wiring --> edges --> core
```

A ring may import any ring below it. An edge imports only the core, never another edge.

| Module | Ring | Owns | Build step |
| --- | --- | --- | --- |
| `brief` | core | The replayable record, question and answer validation, typed slots, Clear / Partial / Missing status, ranked findings and research notes, a compact working brief, the full `brief.md` and session measures. An empty rating history means the person gave no rating. | 1 |
| `scheduler` | core | The next lens and its questions. A lens after the first waits until every slot of the lenses before it has been asked about once and their impact-3 slots are Clear, or they're at their cap; among the slots worth asking about, one never asked about outranks one asked before, then impact × uncertainty orders them, a never-asked slot scoring as Missing; the caps, four a round and six a lens with intake's three uncounted, and the wait's threshold, all arguments; a slot research fills is worth asking about only while a finding about it is still to be raised; the stopping rule | 1 |
| `turn` | core | A pure step over a log. The intake entry remembers quick mode and selected sources. A correction at the research break is a `reframed` entry. Review tracks both complete draft text and the chunks the person saw. Legacy chunks retain their original replay rules. | 1, 2 |
| `emit` | core | Renders Keyframes sections, IDs, slugs, planned file pointers and source rows. Cuts sections into at most 30 lines and compares successive plans by paragraph or item slug, including removals and ID changes. | 2, 4–6 |
| `adapters` | core | Renders the local behavior spec and identifies gaps using the accepted plan and the behavior bank. Other builder templates are planned. | 4 |
| `place` | core | Maps explicit records to core, part, history or omitted with evidence. Resolves selected source labels and adapts intake to a discrepancy or missing rationale. | 3 |
| `models` | edge | The only door to a model: one fascicle engine, Ollama on the native transport for the local model, and for the frontier one the provider `STORYBOARD_FRONTIER_PROVIDER` chooses: the claude CLI on the person's login by default, run with no tools, no MCP servers and no settings files so it can only answer, or Anthropic's or OpenRouter's API on the native transport with its own key. Five calls, each a `model_step` with its own system prompt and zod schema: `classify` (local: intake's answers into the work's kind and size), `interpret` (answers into slot updates, each with its status, an answer the question offered judged against the slot's Clear line like any other), `phrase` (the scheduler's slots and their bank questions into one to four questions, their options and recommended answers written for this work from what the brief holds and the bank's kept word for word only where the brief says nothing that bears on them, no option of a menu an answer its slot's Clear line calls Partial, one raising each finding still to be raised about a slot research fills), `research` (the frame into findings on the web, five at most, each with a source, priority and slot; on the claude CLI alone so far, and the only call given tools there, its `WebSearch` and `WebFetch` and nothing that reads a file) and `draft` (the brief, the rubric and any findings or corrections into the Intent and items, optional source IDs for confirmed records, the Intent carrying what makes the work this thing from whichever slot holds it and the appetite whenever that slot holds something, a Scenario lifted from each statement of done where something checkable holds, someone doing something and then a thing a person could watch happen or a test could assert, and never from a feeling, a constraint or a scenario whose answer named its test and file held by it, or by review, and for each open slot the interview asked about, given its Clear line, what it holds and the questions asked about it with what each recommended, at most one open question, asking only for what the slot still lacks, naming the asked question its lean comes from, or none, with what the slot already holds drafted where it lands; how the work differs from a thing research found goes in the Intent's what it isn't, naming the thing and no source, and only an idea or a question drafted from a finding ends with its source). A reply that fails its schema is refused, never guessed at | 2 |
| `store` | edge | Only file writer. Session logs, pending answers, optional feedback, working brief, source tables and previews. Reads the staged plan back with its destination. Publishes approved files exclusively, checking reviewed bytes for current plans, and says whether the log is still as long as it was when a turn loaded it. | 1, 2 |
| `repo` | edge | Read-only local inventory of common project folders, docs, tests, rule IDs and package scripts. Reads up to 128 folders, four levels deep, up to 512 entries per folder and 128 selected files up to 256 KiB each. The survey shows up to 256 explicit records, seven components and twelve possible checks. | 3 |
| `keyframes` | edge | The only subprocess: `keyframes check --strict --json` on each staged plan, run from storyboard's own dependency, giving the exit code, the counts and the findings, or no verdict. It also gives keyframes' agent snippet, imported from the package's `dist/init/snippet.js` | 2 |
| `intake` | wiring | The first lens's three open questions, then their answers sent to the local model for the work's kind and size, which decide the lenses and the ceremony. So far only a tiny size changes what happens: it ends the session with no planner | 2 |
| `lens` | wiring | Loads a lens from [`lenses/`](../lenses/README.md): its slots, what makes each one Clear, its question bank and its drafting rubric, and whether research fills it, refusing a lens that doesn't read with its file and line | 2 |
| `research` | wiring | Competitive search and opt-in academic methods on the Claude CLI. One ranked findings entry includes notes for failures, skips and empty results. Only the highest remaining candidate per selected slot goes to phrasing. See [research](specs/research_lenses.md). | after 2 |
| `draft` | wiring | Drafts, stages and checks `keyframes.md`. Retries one failing check with its findings. Stores the plan separately from review prompts. A quick plan of up to 22 lines appears together. Review includes changes in either direction, unresolved check findings, selected source links, unlinked constraints and skipped topics. Previews the staged plan with its destination, check verdict and a revision that names its exact text. Checks again before publishing, verifying the staged file against the reviewed text and the revision an accept names. | 2, 7 |
| `review` | wiring | Records optional local ratings and provides read-only session status, including what the person has said so far, and the staged plan's preview once its playback has ended. Runs the separate behavior pass using answers from the person and a saved spec preview. | 4 |
| `parts` | wiring | Selects standing rules for [a part](specs/parts.md), checks its staged plan, verifies the unchanged root and compares the preview and its sources before publishing. | 3 |
| `flow` | wiring | Loads sessions without advancing them, merges pending replies when a round is submitted, calls the model steps and appends the events. The research stop shows the working brief, accepts edits and separates skipping the search from drafting. The interactive shell and `--progress` supply a progress callback. A turn adds nothing to a log another client has moved on since it loaded. A quick session goes from intake and classification to review. Acceptance gives the agent snippet. | 2 |
| `cli` | shell | Parses commands, settings and stdin. Connects terminal prompts or JSON to the same flow, prints progress at the terminal or, for a front end that asks, as JSON lines on stderr, handles inline ratings, and exposes local inspect, status, preview, rate, part and spec commands. | now, 2 |
| `prompt` | shell | Reads one terminal answer at a time. An open suggestion appears only on request. A menu accepts an option number, words or Enter for the recommended choice. Saves each complete answer through an injected callback. Supports pause, early draft and checkpoint corrections. Only an explicit yes accepts. | after 2 |
| `acp` | shell | The ACP server for Zed, over fascicle's | after the CLI |
| `index` | shell | The package's public surface | now |

Build steps are the sketch's [build order](specs/initial_sketch.md#build-order-when-its-time).
The ACP server and the remaining builder adapters are planned.

### What each ring may do

| Ring | May import | Also held to |
| --- | --- | --- |
| core | other core modules | No files, processes, network, clock, randomness, environment or fascicle: `fs`, `child_process`, `fetch`, `Date.now`, `Math.random`, `process` and `fascicle` calls all fail the gate |
| edges | the core | Its own door, below |
| wiring | the core and the edges | No door of its own: it reaches a model through `models` and writes through `store` |
| shells | everything | Thin: parse the input, call the flow, print the result or ask the person what it shows, return an exit code. Asking holds no state: every answer goes to the flow, and the files hold the session |
| tests | everything | Nothing. `src/**/__tests__/` and `test/` are a zone of their own, so a core module's tests can read fixtures |

The core is held hardest because it's where storyboard is hard to get right and cheap to test.
The sketch's first build step is "the scheduler as plain code under tests", and a pure turn means
a session replays from its files after a crash.

Every file in `src/` must belong to a ring. A file in none of them fails the gate, so a module
can't land off the map.

## The doors

| Effect | Only in | Rule |
| --- | --- | --- |
| Writing files | `store` | `writes-only-in-store` |
| Starting a process | `keyframes` | `subprocess-only-in-keyframes` |
| A model call, or the network | `models` | `model-calls-only-in-models` |

A call on the claude CLI starts a `claude` process, but fascicle starts it, behind `models`'s
engine, so it's a model call and belongs to `models`'s door, not a second door for processes.
`models` never imports `child_process` itself, so `keyframes` stays the only module that does.

Reading files is open to every ring but the core: `store`, `repo` and `lens` all read, and the
CLI reads `package.json`. fascicle's composition primitives are open to the wiring; only its
model surface (`create_engine`, `model_call`, `model_step`) is held to `models`.

Each effect has one place to look, one place to fake in a test, and one place to ration.

## Adding a module

1. Decide its ring. If it doesn't fit one, that's a question for a person, not a new ring.
2. Add its name to that zone in `fallow.toml`, which lists both forms, `src/<name>.ts` and
   `src/<name>/**`. Add its row to the table above in the same commit.
3. Start it as a file. When it grows internals worth hiding, make it a folder whose only public
   surface is `index.ts`; siblings import that, never the internals.
4. Run `pnpm check`.

If a module needs an effect its ring doesn't allow, that's a change to the map. Raise it rather
than working around a rule.

## Front ends

The CLI in `bin/storyboard.js` runs `src/cli.ts`. The [CLI guide](../README.md#running-an-interview)
describes the arguments. With stdin and stdout attached to a terminal the shell loops. The
flags `--json`, `--accept` and `--no-input` select one turn. An accept refused by the plan check
or an existing file exits 1. Other errors exit 2. A normal turn or pause exits 0.

The [Claude Code skill](../skills/storyboard/SKILL.md) asks what `storyboard turn --json`
shows. [The contract test](../test/contract/turn-json.test.ts) pins the object types. A session
can move between clients. A completed answer in a partial terminal round stays local until
the round is submitted. A JSON submission can override a saved answer by ID.

A front end that shows the plan before its accept reads
[`storyboard preview --json`](../README.md#read-the-exact-plan-before-accepting-it) and accepts
by the revision it showed. [Its contract test](../test/contract/preview-json.test.ts) pins the
fields.

[Storyboard Studio](../apps/StoryboardStudio/README.md) is that front end for the Mac. It's a Swift
package outside `src/`, so the rings and doors don't reach it and `pnpm check` doesn't build it. It
runs the CLI and reads its JSON, and touches no session file itself. Its tests run the built CLI on
scripted models, so a change to that JSON needs `apps/StoryboardStudio/scripts/test` as well.

## On disk

All working files are in `.storyboard/<slug>/` in the project.

| File | Contents |
| --- | --- |
| `answers.jsonl` | Append-only session events grouped by call. Current draft events include full text and the actual review chunks. |
| `brief.md` | Regenerated from the log. Includes evidence, gaps and research outcomes. |
| `pending.json` | Complete answers in the waiting terminal round. Used only for matching question IDs. |
| `feedback.jsonl` | Optional annoyance ratings with time, stage, round, lens if applicable and optional note. Never given to models. |
| `sources.md` | The local survey, followed by a mapping for selected records. |
| `draft/keyframes.md` | Latest staged root plan. |
| `behavior.json`, `spec.md` | Local behavior answers and spec preview. |
| `parts/<concern>/` | Reviewed part preview and source table. |

Root acceptance publishes `keyframes.md`. Separate approvals publish `spec.md` and each
part plan, beside its component or under `docs/plans/<concern>/` for a shared concern.
Existing files and decision histories stay in place. Stage checks use Keyframes in strict
mode. A draft's named test files are still marked planned. A survey alone cannot verify
which test enforces each statement.

## In this repo

| Path | Holds |
| --- | --- |
| `src/` | The modules above |
| `lenses/` | Lens content: slots, question banks, rubrics |
| `skills/`, `.claude-plugin/` | The Claude Code front end |
| `bin/` | The `storyboard` command |
| `apps/StoryboardStudio/` | The Mac front end, a Swift package with its own build and tests |
| `rules/`, `rule-tests/` | The doors, and a fixture for each proving it fires |
| `test/` | Tests across modules: `integration/`, `e2e/`, `contract/`, `helpers/`, `fixtures/` |
| `docs/specs/` | The sketch, and specs as they're written |
| `docs/research/`, `docs/diagrams/` | Research passes and diagrams |
