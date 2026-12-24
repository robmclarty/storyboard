# storyboard

Turn an idea or an existing project into a small, reviewed plan. Start with three answers.
Storyboard shows what it understood, drafts `keyframes.md`, and checks the file before it
can be accepted. A second pass can turn the accepted scenarios into `spec.md`.

## Choose a starting point

| What you need | Command |
| --- | --- |
| A first draft after three answers | `storyboard turn --quick` |
| Time to explore decisions, trade-offs and alternatives | `storyboard turn` |
| A local review of an existing project's evidence | `storyboard inspect` |
| Questions grounded in that project | `storyboard turn --existing` |
| A look at a session without advancing it | `storyboard status` |
| The exact plan an accept would write | `storyboard preview` |

At a terminal, **/pause** saves your place. Run `storyboard turn` again to pick up at the
next question. **/draft** uses the answers so far, including completed answers in the
current round. Give at least one intake answer first. Quick interviews skip web research.
A very small change may need no plan at all.

## Status

The CLI, the Claude Code skill and a Mac app share one interview. Intake, project inspection,
optional web research, intent, review, scoped plans and a follow-up behavior spec are available.
Design tiles, a full architecture map and a Zed server remain planned.

- [The sketch](docs/specs/initial_sketch.md) explains the idea and build order.
- [The architecture](docs/architecture.md) maps the modules.
- [Storyboard Studio](apps/StoryboardStudio/README.md) is the Mac app: how to build and use it.
- [The interview benchmark](docs/research/benchmark.md) covers accuracy, speed and annoyance.
- [The first interview with research](docs/research/first-research-interview.md) records
  the earlier live work and links to the two Keyframes interviews.

## Running an interview

The easiest way is from Claude Code. Put `storyboard` on your PATH (from this repo, `pnpm build`
then `pnpm link --global`), load the plugin with `claude --plugin-dir <this repo>`, set the
settings below, and in the project's folder type `/storyboard:storyboard`. The skill asks each
question as it's given, with `AskUserQuestion` for the menus and intake's open questions in plain
chat, sends your answers back word for word, and plays the draft back a chunk at a time. It never
answers for you. Typing the command again picks the session up where it stopped.

To talk an idea through instead of typing it, use [the Mac app](apps/StoryboardStudio/README.md).

From a terminal, run `storyboard turn` and answer what it asks. It goes on turn after turn until
you accept the draft or stop. Run it in the project's folder, or name one with `--dir`. The
session's files go in `.storyboard/<slug>/`, and the slug is the folder's name unless you give
one.

It needs a local model on Ollama, and a frontier model. By default it reaches the frontier model
through the `claude` command on your Claude login, so it needs no key. It runs `claude` with no
tools, so the model can only answer and never reads the project. The one exception is research,
whose calls get the CLI's `WebSearch` and `WebFetch` and nothing that reads a file:

```bash
export STORYBOARD_LOCAL_MODEL=qwen3:4b-instruct
export OLLAMA_HOST=127.0.0.1:11434
export STORYBOARD_FRONTIER_MODEL=opus
```

The local model can be small. So far it does one small job: it reads intake's three answers into
the work's kind and size, a pick from two short lists. Every question and the draft come from the
frontier model. A local model that fills most of the machine's memory buys nothing here and can
lock the machine up: `qwen3.6:35b`, about 23 GB, froze a 32 GB Mac.

`OLLAMA_HOST` is always needed, since storyboard assumes no host. `127.0.0.1:11434` is Ollama on
this machine. When Ollama runs on another one, name it, such as `mini.local`; the port is 11434
unless you give one.

`STORYBOARD_FRONTIER_PROVIDER` chooses another provider, and `STORYBOARD_FRONTIER_MODEL` then
takes that provider's ids:

| `STORYBOARD_FRONTIER_PROVIDER` | Reaches | Model, for example | Key |
| --- | --- | --- | --- |
| `claude-cli` (the default) | The `claude` command, on your login | `opus` | None |
| `anthropic` | Anthropic's API | `claude-opus-5-5` | `ANTHROPIC_API_KEY` |
| `openrouter` | OpenRouter's API | `anthropic/claude-opus-5.5` | `OPENROUTER_API_KEY` |

### At a terminal

```bash
storyboard turn
```

It asks intake's three questions one at a time, then each round's, and reads each reply as a
line:

- **A menu.** Type a number for that option, press Enter for the recommended one, or type your
  own words when no option fits.
- **An open question.** Type your answer. An empty line shows the recommended answer, and a
  second one takes it. Intake's questions recommend nothing, so an empty line asks again.
- **An answer with no words.** An answer to a question with no letter or digit in it, such as
  `…` or `?`, is asked again.
- **The working brief.** After intake you see what Storyboard understood. At the research
  break, type a correction to update it, press Enter to search, type `skip` to keep interviewing
  without web research, or use `/draft`. A correction shows the revised brief before a search.
  The Claude CLI searches for alternatives by default. Set `STORYBOARD_METHODS=1` to include
  academic methods in the same pass. Only the strongest remaining finding per topic goes to
  the next round. Other providers record that research is unavailable.
- **A chunk of the draft.** Enter passes it, and anything else corrects it.
- **The accept.** Only `y` or `yes` accepts. An empty line, or `no`, stops with nothing
  accepted, and anything else corrects the last chunk.

```text
Frame, question 2 of 2 (done-4):
What would be the first sign the greeting works for you?
  1. It greets you every session and you leave it on for weeks (recommended)
  2. It makes you smile and you start work right away
  3. It runs on its own when you start a session, with no setup each time
A number, your own words, or Enter for 1: 3
```

An answer is one line. End a line with `\` to carry on to the next: the lines are joined with
one space. An answer taken by Enter or by number goes into the log as the recommendation's or
the option's text, word for word.

At a terminal, each complete answer is saved in `pending.json` until its round is submitted.
Ctrl-D and `/pause` stop here. An unfinished line is lost. During a break, `storyboard status`
shows the last saved answer and what comes next. Resume in the terminal or with JSON to finish
a partial round. A saved round that failed during interpretation can be retried without
retyping it. The log records the complete round once. Playback compares revisions and shows
removed items alongside edits. A short quick draft fits in a single review chunk, followed
by any gaps. Only an explicit acceptance publishes it.

### Optional feedback

Type `/rate 4 Too many choices` at an interview prompt or run the following between sessions.
Use **1 for frictionless** through **5 for very annoying**. The note is optional.

```bash
storyboard rate 4 --note "The second round repeated my first answer."
storyboard status --json
```

The rating records the stage and time. It stays in the session's `feedback.jsonl`, separate
from model input and project artifacts. There is no survey to dismiss. No rating means
unknown. The report also counts questions, responses, recommendations matched, rounds with no
updates, corrections and drafts. Elapsed time includes breaks. Checklist coverage and
acceptance alone cannot measure correctness. The [benchmark](docs/research/benchmark.md)
describes how to compare drafts with their original answers.

### Existing projects

```bash
storyboard inspect
storyboard turn --existing --from docs/decisions.md:12 --from C3
```

`inspect` reads a bounded sample of local project documents, component folders, tests,
rules and package scripts. It needs no model and writes nothing. Review its proposed
placements and evidence. Explicit contradictions such as a missing file can set an item
aside. The survey cannot prove that every other statement is true.

`--existing` uses a few component names and a relevant excerpt in intake. Each optional
`--from` selects a standing core item using a unique label or the printed path and line.
Selected text and the intake questions go to the configured models along with your answers.
The full table stays in `.storyboard/<slug>/sources.md`. Playback lists the item IDs
linked to confirmed records and flags any selected sources the draft missed. Existing
decision logs are preserved. A root plan already on disk is never overwritten.

After accepting a root, [preview and publish plans for parts](docs/specs/parts.md).
A component plan goes beside the component. A concern spanning folders goes under
`docs/plans/<concern>/keyframes.md`. Each has a local source table in the session.

### From an accepted plan to a behavior spec

```bash
storyboard spec
storyboard spec --ask
storyboard spec --accept
```

The first command previews a local draft. The optional second command asks only for
missing details, such as what should happen on failure. Enter leaves a gap open and
`/pause` saves your place. Accepted Scenarios supply the acceptance criteria. Review the
preview before publishing with `--accept`. The root plan must still match the accepted text
in the session, apart from [part entries](docs/specs/parts.md) in its Map. These commands work without a model, never run
a check command you supply and refuse to overwrite an existing `spec.md`.

All session commands take the same optional slug and `--dir`. For example, use
`storyboard rate 2 notes` and `storyboard status notes` for the session `notes`.
Treat the session folder as private working notes when sharing a project.

It asks only when stdin and stdout are both a terminal. Piped or redirected, or with `--json`,
`--accept` or `--no-input`, it runs one turn, prints what's waiting and exits. `--no-input` is
for a script run under a terminal, and for looking at what's waiting without answering.

### One turn a call, with JSON on stdin

This is what a script or a front end sends, and what the Claude Code skill does with `--json`.
The first call asks intake's three questions. Each later call takes your answers on stdin, as a
JSON object keyed by the ids it showed, and shows the next round:

```bash
storyboard turn --no-input
storyboard turn <<'ANSWERS'
{"intake-1": "A notes app, for me alone.", "intake-2": "I've stopped losing notes, and it's worth a week.", "intake-3": "It mustn't send a note off my machine."}
ANSWERS
```

At a terminal a call with nothing piped in asks, so `--no-input` is what shows what's waiting
and exits. Answer in your own words. An answer to a question with no letter or digit in it,
such as `…`, refuses the turn with exit 2: nothing is taken, and the same questions are still
waiting. Anything else you send is taken as your answer, so a placeholder with words in it, such
as `A … for …`, goes into the interview as it stands, and the questions that follow are asked
about nothing. The heredoc is quoted, as `'ANSWERS'`, so the shell leaves the text alone: an apostrophe in an answer
would end a single-quoted `echo '{...}'` early. Inside the JSON, only a double quote or a
backslash in an answer needs a backslash before it.

A later round's questions have ids such as `done-4`. A menu's answer is the option's text, or
your own words when no option fits. A question left out is one you skipped:

```bash
storyboard turn <<'ANSWERS'
{"done-4": "It runs on its own when I start a session, with no setup each time"}
ANSWERS
```

At the research checkpoint, send a correction under `frame`, such as
`{"frame":"This is for the whole team."}`, or run `turn --skip-research` to continue
without searching. A plain next call with no answers starts the search, which takes a few minutes,
and then asks about what it found, each question with its source. On the other providers research
doesn't run yet, and the interview goes on without it.

When nothing is worth asking, or you pass `--done`, it drafts `keyframes.md` and plays it back a
chunk at a time. Reply under the chunk's id: a blank reply passes it, and anything else corrects
it. Corrections are redrafted after the last chunk, and the next review shows additions, removals and edits. For example,

```bash
storyboard turn <<'ANSWERS'
{"chunk-1": ""}
ANSWERS

storyboard turn <<'ANSWERS'
{"chunk-2": "C1 should read: it never slows my machine down or locks it up."}
ANSWERS
```

Once a playback ends with nothing corrected, `storyboard turn --accept`, or `y` at the terminal's
prompt, writes `keyframes.md` to the project, and never over one that's there. Then it prints
keyframes' agent snippet, to paste
into `AGENTS.md` or whatever file your agents read, so they read the plan from the first commit.
`--json` prints each turn as JSON, for a front end, the snippet under `snippet`. Adding
`--progress` writes what the turn is doing to stderr while it runs, as one
`{"kind":"progress","text":"Drafting keyframes.md…"}` a line, and stdout still holds the one
object the turn prints.

### Read the exact plan before accepting it

The chunks are a review. They can show only what changed, and `accept` names no text. Once the
playback has ended with nothing corrected, `storyboard preview` shows the staged file itself. It
needs no model and no settings, and writes nothing:

```bash
storyboard preview --json
storyboard turn --accept --revision <revision>
```

| Field | Holds |
| --- | --- |
| `kind` | `preview`, or `error` with a `problem` when there's no reviewed draft or accepted plan to show |
| `text` | The staged Markdown, word for word as an accept would write it |
| `path` | Where an accept would write it |
| `exists` | Whether something is already at `path`, which an accept never writes over |
| `revision` | Names this exact text |
| `check.verdict` | `passed`, `failed`, or `unavailable` when `keyframes check` gave no verdict. Only a plan that passed can be accepted |
| `check.problem` | Why it didn't pass, or `null` |
| `check.findings` | What the check found, each with its `line`, `severity`, `code` and `message` |

An accept sent with `--revision` publishes the text that revision names or refuses. If another
client corrected the plan or the staged file changed in between, nothing is written: preview it
and review it again. An accept without `--revision` works as it always has.

Once the plan is accepted, `storyboard preview` shows it again in the same form, with `exists`
true, so a front end can come back to a finished plan the next day. As text, it says that this
is the accepted plan and whether `keyframes check` still passes it. It does this only while
`keyframes.md` is still exactly the bytes that were accepted, and the staged copy its check reads
is too. Otherwise it refuses and says which: `keyframes.md has changed since it was accepted.`,
`keyframes.md is no longer in the project.`, that the staged copy has changed, or, for a session an older version accepted without
keeping the plan's text, that there's nothing to compare it with. It still writes nothing, never
moves the session on, and accepting again writes nothing either.

Two clients can share a session. A turn that waited on a model while another client moved the
session on adds nothing and says so. `storyboard status --json` shows where the session is and,
under `answers`, what the person has said so far: each answer with its question, and `sent` false
while its round still waits.

## How it works

- **One planner, one loop.** Every turn is one pure step: the brief and an answer go in, an
  updated brief and the next questions come out. The brief lives in files, in
  `.storyboard/<slug>/`, so a session survives a crash and moves between front ends.
- **Lenses instead of agents.** Frame, research, intent, behavior, design and architecture are lenses: each
  owns some slots, a question bank and a drafting rubric. The scheduler asks next about the slot
  with the highest impact × uncertainty, and loads that slot's lens.
- **Broad, then narrow.** Early questions are open. Later ones offer two to four options, with a
  recommended answer. It stops when the person says "done", or when no question is worth its
  cost. Anything still open becomes an open question with a default beside it, never a guess.
- **Existing projects too.** It proposes where each decision belongs and publishes only
  reviewed plans.
- **Three front ends.** A Claude Code plugin, a CLI and a Mac app. All are thin
  over the same loop.
- **Local first.** A local model classifies intake and a frontier model asks and drafts. No
  telemetry.

## Layout

```text
src/            the modules, in rings: core, edges, wiring, shells
lenses/         lens content: slots, question banks, rubrics
skills/         the Claude Code skill
.claude-plugin/ the Claude Code plugin manifest
bin/            the storyboard command
apps/           the Mac app, a Swift package of its own
rules/          the doors: which module owns each effect
rule-tests/     a fixture for each rule
test/           integration, e2e and contract tests, helpers, fixtures
docs/           the sketch, the architecture, research and diagrams
```

The rings and the doors are enforced, not just described. See
[the architecture](docs/architecture.md) for what each module owns and why.

## Development

Needs Node 24 or later and pnpm.

```bash
pnpm install
pnpm check        # the whole pipeline; exit 0 means done
pnpm test         # the tests alone
```

`pnpm check` is [checkride](https://github.com/robmclarty/checkride). It runs types, lint, the
layout rules, dead code, tests, markdown, links and spelling. It doesn't build the Mac app, which
has [its own build and tests](apps/StoryboardStudio/README.md#check-it). [AGENTS.md](AGENTS.md) is
the contract every agent in this repo follows.

## License

[Apache-2.0](LICENSE)
