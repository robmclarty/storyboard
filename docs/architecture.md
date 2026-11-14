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
  end
  subgraph sb[storyboard]
    F[flow: the loop]
    C[core: brief, scheduler, turn,<br/>emit, adapters, place]
  end
  P <--> CC
  P <--> CLI
  CC -->|one turn at a time| CLI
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
- **Local first.** The local model classifies intake and samples drafts; the frontier model asks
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
| `brief` | core | The record: each lens's slots as typed slots, the answers log's entries, their replay into the slot board (Clear, Partial, Missing), and `brief.md` rendered from it. Research's findings are one entry, each with its source; a slot research fills joins the board only once a finding bears on it, and a question raises each finding once. Whether an answer to a question says nothing: it has no letter and no digit, in any script. The log still reads one, so an old session replays | 1 |
| `scheduler` | core | The next lens and its questions. A lens after the first waits until every slot of the lenses before it has been asked about once and their impact-3 slots are Clear, or they're at their cap; among the slots worth asking about, one never asked about outranks one asked before, then impact × uncertainty orders them, a never-asked slot scoring as Missing; the caps, four a round and six a lens with intake's three uncounted, and the wait's threshold, all arguments; a slot research fills is worth asking about only while a finding about it is still to be raised; the stopping rule | 1 |
| `turn` | core | One step: the session and one event go in; the log entry it adds, the brief after it and what comes next come out, from intake to accepted. Research comes due once, when the scheduler moves past the lenses before the one research fills, unless the person has said done | 1, 2 |
| `emit` | core | The emitters: `keyframes.md` from a draft's Intent and items, in keyframes' usual form and section order, so far, with a `held-by:` line of pointers (`review`, a file, or text in a file) on a Constraint or a Scenario and a `paths:` line on a Map part, each pointer or path marked `(new)` when the draft says it's planned, and either one refused on any other section, empty, or with an absolute or `..` path; then `spec.md`, design tokens and tiles, `architecture.md`; the Constraints of a draft that nothing holds, each by the ID and slug it's written under; drafts cut into playback chunks of one section and 30 lines at most | 2, 4–6 |
| `adapters` | core | Templates over the brief for volley, plumbbob, runciter and ridgeline. Not model calls | 4 |
| `place` | core | For an existing project, each item's placement (core, part or log) and a reason; the plan's budgets | 3 |
| `models` | edge | The only door to a model: one fascicle engine, Ollama on the native transport for the local model, and for the frontier one the provider `STORYBOARD_FRONTIER_PROVIDER` chooses: the claude CLI on the person's login by default, run with no tools, no MCP servers and no settings files so it can only answer, or Anthropic's or OpenRouter's API on the native transport with its own key. Five calls, each a `model_step` with its own system prompt and zod schema: `classify` (local: intake's answers into the work's kind and size), `interpret` (answers into slot updates, each with its status, an answer the question offered judged against the slot's Clear line like any other), `phrase` (the scheduler's slots and their bank questions into one to four questions, their options and recommended answers written for this work from what the brief holds and the bank's kept word for word only where the brief says nothing that bears on them, no option of a menu an answer its slot's Clear line calls Partial, one raising each finding still to be raised about a slot research fills), `research` (the frame into findings on the web, five at most, each with its URL and the slot it bears on; on the claude CLI alone so far, and the only call given tools there, its `WebSearch` and `WebFetch` and nothing that reads a file) and `draft` (the brief, the rubric and any findings or corrections into the Intent and items, the Intent carrying what makes the work this thing from whichever slot holds it and the appetite whenever that slot holds something, a Scenario lifted from each statement of done where something checkable holds, someone doing something and then a thing a person could watch happen or a test could assert, and never from a feeling, a constraint or a scenario whose answer named its test and file held by it, or by review, and for each open slot the interview asked about, given its Clear line, what it holds and the questions asked about it with what each recommended, at most one open question, asking only for what the slot still lacks, naming the asked question its lean comes from, or none, with what the slot already holds drafted where it lands; how the work differs from a thing research found goes in the Intent's what it isn't, naming the thing and no source, and only an idea or a question drafted from a finding ends with its source). A reply that fails its schema is refused, never guessed at | 2 |
| `store` | edge | The only writer: `.storyboard/<slug>/` during the interview, and the accepted files after it | 1, 2 |
| `repo` | edge | Reads a project, its docs, its decisions and the shape of its code, into a summary with sources | 3 |
| `keyframes` | edge | The only subprocess: `keyframes check --strict --json` on each staged plan, run from storyboard's own dependency, giving the exit code, the counts and the findings, or no verdict. It also gives keyframes' agent snippet, imported from the package's `dist/init/snippet.js` | 2 |
| `intake` | wiring | The first lens's three open questions, then their answers sent to the local model for the work's kind and size, which decide the lenses and the ceremony. So far only a tiny size changes what happens: it ends the session with no planner | 2 |
| `lens` | wiring | Loads a lens from [`lenses/`](../lenses/README.md): its slots, what makes each one Clear, its question bank and its drafting rubric, and whether research fills it, refusing a lens that doesn't read with its file and line | 2 |
| `research` | wiring | Research before the draft ([its spec](specs/research_lenses.md)): each lens of research through `models`, in parallel, so far the competitive lens alone, its findings given ids and made one `researched` entry, with a note for a lens that found nothing or couldn't run. A lens that fails never stops the interview | after 2 |
| `draft` | wiring | Drafts every artifact from the brief: so far `keyframes.md`, drafted through `models`, emitted, staged and checked, sent back once with what the check found when it fails, and cut into playback chunks with whatever still fails as a chunk of its own. After that, a chunk lists each drafted Constraint with no `held-by:`, by its ID and slug, and asks which test could hold it, what the test would be called and where it would live, or whether a person checks it; a reply is a correction like any other, and since the chunk's text is only the list, it plays again after a redraft only when the list changed. It offers the model only the open slots a question asked about, puts beside each open question what the question it names recommended, word for word, or no lean, and names the open slots no question asked about in a last chunk, "What the interview didn't reach". It marks every file a draft points at `(new)`, since the draft reads nothing of the project and its check runs in the session folder, where nothing resolves. On accept it checks the staged draft again and copies it only when it's clean. Later, it samples competing drafts to find what to ask | 2, 7 |
| `flow` | wiring | One `storyboard turn` call: it loads the session, takes what the person said (answers, read into slot updates through `interpret`, or a reply to a chunk of the draft, which passes it when blank and otherwise is a correction read the same way), refusing a round in which an answer to a question says nothing, such as "…", before any of it reaches a model or the log, so the same questions still wait, then carries out what a model can (intake's questions, the classification, research, the next round phrased, the draft) until it's the person's turn. Research takes minutes, so a call that reaches it stops and says so, and the next call runs it. A question that raises a finding carries its source after its text. Each entry is appended as the core takes it, and `brief.md` is rendered at the end. An accept writes `keyframes.md` only when the playback ended with nothing corrected and the check is clean, and its result carries keyframes' agent snippet. A call is a straight line, so it awaits each step rather than composing fascicle's primitives, and a session spans calls through its files, not fascicle's `suspend` | 2 |
| `cli` | shell | The `storyboard` command, which the bin runs: `storyboard turn [slug] [--dir <project>] [--json] [--done] [--accept] [--no-input]`. With no terminal, or under `--json`, `--accept` or `--no-input`, it runs one turn of the interview, its answers on stdin as JSON keyed by id, and prints what comes next as text or JSON; on accept, the plan's path, a line saying to paste the agent snippet into the file the agents read, such as `AGENTS.md`, and the snippet, which `--json` carries as `snippet`. At a terminal, which is when the bin gives it a line reader as `ask`, it loops: a turn, what it shows asked through `prompt`, and the reply sent with the next turn, each pass one call of the flow, until the draft is accepted, no planner is needed, a turn can't go on or the person stops, with one plain line before each turn saying what it's doing, since a model can take minutes, which no other path prints; `--done` goes with the first turn only. It reads the model settings from the environment, only those the chosen provider needs, and takes the models as an argument, which the bin gives as the real ones, opened once a call and let go once | now, 2 |
| `prompt` | shell | The interactive turn's asking ([its spec](specs/interactive_turn.md)): given what a turn shows, a way to ask for a line and a way to print, it asks the person and gives the answers keyed by id, or that they accepted, skipped the research or stopped. A round's questions one at a time; on a menu a number in range is that option, Enter the recommended one and any other text their own words; on an open question an empty line shows the recommendation and a second takes it; where nothing is recommended, as at intake, an empty line asks again; a typed answer to a question that says nothing, by the brief's test, is asked again with a note, since the flow would refuse it; Enter passes a chunk; only `y` or `yes` accepts. An answer taken by Enter or by number is the recommendation's or the option's text, word for word. A line ending in `\` carries on to the next. It imports no Node API | after 2 |
| `acp` | shell | The ACP server for Zed, over fascicle's | after the CLI |
| `index` | shell | The package's public surface | now |

Build steps are the sketch's [build order](specs/initial_sketch.md#build-order-when-its-time).
Only `cli`, `prompt`, `index`, `brief`, `scheduler`, `turn`, `emit`, `keyframes`, `store`, `lens`, `models`, `intake`, `research`, `draft` and `flow` exist so far; every other module is created by the step that needs it.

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

Both stay thin, and neither holds state of its own. There are two: the CLI and the Claude Code
plugin.

- **The CLI** is `bin/storyboard.js`, which runs `src/cli.ts`. That returns an exit code and
  never exits the process itself: 0 for a turn that ran, 1 for an accept the check refused, and 2
  for a usage problem, a missing setting or a turn that can't go on. With stdin or stdout piped,
  or under `--json`, `--accept` or `--no-input`, each `storyboard turn` is one turn, so both
  front ends drive the same command and a session moves between them by its files alone. The ACP
  server for Zed will be `src/acp.ts`, over fascicle's.
- **At a terminal, the CLI asks.** When stdin and stdout are both a terminal, the bin opens a
  line reader and hands it to the CLI, and `storyboard turn` asks what each turn shows through
  `src/prompt.ts`, turn after turn in the one process, until the draft is accepted, a turn can't
  go on or the person stops. This is the CLI's own text mode grown, not a third front end: each
  pass of the loop is the same one turn of the flow, with the same answers by id, so the log
  reads the same however it was driven. Stopping at a prompt exits 0, or 1 when the prompt
  followed a refused accept, and loses only the replies typed for the round in hand.
- **The Claude Code plugin** is `.claude-plugin/plugin.json` and
  [`skills/storyboard/`](../skills/storyboard/SKILL.md). The skill runs `storyboard turn
  --json` for each turn and asks what it shows: `AskUserQuestion` for the menus, plain chat for
  intake's open questions, every question word for word and every answer sent back the same way.
  Design questions will carry previews. Its table of the JSON's kinds is pinned by
  `test/contract/turn-json.test.ts`, which drives real turns and holds each object to it. It
  ships in the same npm package, as plumbbob's does.

## On disk

In the project being planned, during the interview:

```text
.storyboard/<slug>/
  answers.jsonl  one JSON line per event of the core: what was asked, the answers word for word,
                 the slot updates read from them, what research found, and the draft's playback; appended, never
                 rewritten. Each line carries `call`, the number of the `storyboard turn` call
                 that wrote it, counting from 1, so the lines group into one exchange per call
  brief.md       every slot, its status and its value, rendered from the log every turn and never
                 read back
  draft/
    keyframes.md the latest draft, staged here because `keyframes check` reads a folder; each
                 draft is written over the one before
```

On acceptance, the emitted files go where their readers expect them: `keyframes.md` at the root,
`spec.md`, `design/` and `architecture.md`, plus whatever the chosen adapters need. Nothing is
written until the person accepts, and accepting never writes over a file that's already there:
`keyframes.md` is copied from the staged draft, and refused if the project has one.

## In this repo

| Path | Holds |
| --- | --- |
| `src/` | The modules above |
| `lenses/` | Lens content: slots, question banks, rubrics |
| `skills/`, `.claude-plugin/` | The Claude Code front end |
| `bin/` | The `storyboard` command |
| `rules/`, `rule-tests/` | The doors, and a fixture for each proving it fires |
| `test/` | Tests across modules: `integration/`, `e2e/`, `contract/`, `helpers/`, `fixtures/` |
| `docs/specs/` | The sketch, and specs as they're written |
| `docs/research/`, `docs/diagrams/` | Research passes and diagrams |
