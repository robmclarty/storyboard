# storyboard

storyboard interviews a person the way 20 questions works: open and broad first, then narrow,
each question chosen to cut the most uncertainty, until it knows enough to draft. Then it drafts
first versions of what the rest of the toolchain builds from:

- `keyframes.md` for intent;
- `spec.md` for behavior;
- design tiles and tokens for how it looks;
- a map of the parts.

A person corrects them; nothing is signed blind. The drafts feed volley, plumbbob, runciter,
ridgeline or a person.

In animation, storyboards come before keyframes, and they're drawn broad before they're tight.

Where storyboard ends and keyframes begins, in one line: keyframes reads the tree, storyboard
reads the prose, and a person writes the why.

## Status

The first interview runs end to end, from the command line, for a new project: intake's three
open questions, the frame lens, research on the web into what already does the same thing (on
the claude CLI only, so far), the intent lens, a drafted `keyframes.md` played back a chunk at a
time, and an accept that writes it only when `keyframes check --strict` passes. Existing
projects, the behavior, design and architecture lenses, and `spec.md` come later. Three live
interviews have run. Two redrafted keyframes' own plan from its owner's memory: the first
([its record](docs/research/keyframes-redraft.md)), and a second after the fixes it asked for
([its record](docs/research/keyframes-second-redraft.md)). The third was the first with research,
on a fresh idea ([its record](docs/research/first-research-interview.md)). The system prompts are
still first drafts.

- [The sketch](docs/specs/initial_sketch.md) is the idea, the reasoning behind it, and the build
  order.
- [The architecture](docs/architecture.md) is the map the build fills.

## Running an interview

The easiest way is from Claude Code. Put `storyboard` on your PATH (from this repo, `pnpm build`
then `pnpm link --global`), load the plugin with `claude --plugin-dir <this repo>`, set the
settings below, and in the project's folder type `/storyboard:storyboard`. The skill asks each
question as it's given, with `AskUserQuestion` for the menus and intake's open questions in plain
chat, sends your answers back word for word, and plays the draft back a chunk at a time. It never
answers for you. Typing the command again picks the session up where it stopped.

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
- **Research.** Once the frame is through, it says it's about to look on the web for what
  already does this. Enter runs that, which takes a few minutes, and `skip` drafts without it.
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

While a model works it prints one line saying so, such as `Thinking…`, and nothing more until
the next prompt.

Ctrl-D stops it. The session is in its files, so stopping loses only the replies typed for the
round in hand, and the next `storyboard turn` shows that round again. `--done` stops the asking
and drafts on the first turn.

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

Once the frame is through, a call stops to say storyboard is about to look on the web for what
already does this. The next call, with no answers, runs that research, which takes a few minutes,
and then asks about what it found, each question with its source. On the other providers research
doesn't run yet, and the interview goes on without it.

When nothing is worth asking, or you pass `--done`, it drafts `keyframes.md` and plays it back a
chunk at a time. Reply under the chunk's id: a blank reply passes it, and anything else corrects
it. Corrections are redrafted after the last chunk, and only the chunks that changed come back:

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
`--json` prints each turn as JSON, for a front end, the snippet under `snippet`.

## How it will work

- **One planner, one loop.** Every turn is one pure step: the brief and an answer go in, an
  updated brief and the next questions come out. The brief lives in files, in
  `.storyboard/<slug>/`, so a session survives a crash and moves between front ends.
- **Lenses instead of agents.** Frame, research, intent, behavior, design and architecture are lenses: each
  owns some slots, a question bank and a drafting rubric. The scheduler asks next about the slot
  with the highest impact × uncertainty, and loads that slot's lens.
- **Broad, then narrow.** Early questions are open. Later ones offer two to four options, with a
  recommended answer. It stops when the person says "done", or when no question is worth its
  cost. Anything still open becomes an open question with a default beside it, never a guess.
- **Existing projects too.** It reads a project's docs and code, proposes where each decision
  belongs (the root plan, a part's plan, or the log), and writes nothing until the person
  accepts.
- **Two front ends.** A Claude Code plugin, and a CLI that also serves ACP for Zed. Both are thin
  over the same loop.
- **Local first.** A local model classifies and samples; a frontier model asks and drafts. No
  telemetry.

## Layout

```text
src/            the modules, in rings: core, edges, wiring, shells
lenses/         lens content: slots, question banks, rubrics
skills/         the Claude Code skill
.claude-plugin/ the Claude Code plugin manifest
bin/            the storyboard command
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
layout rules, dead code, tests, markdown, links and spelling. [AGENTS.md](AGENTS.md) is the
contract every agent in this repo follows.

## License

[Apache-2.0](LICENSE)
