# storyboard: an interactive turn at the terminal

2026-11-13. A sketch, not a plan, and a proposal: nothing here is built, and it waits on the
owner's call. It comes from the first live interview with research, run the same day, whose
log is `.storyboard/my-idea/answers.jsonl` in that run's scratch project
([its record](../research/first-research-interview.md)).

## Why

- **Placeholders went in as answers.** Line 2 of that log holds intake's three answers as
  "A … for …", "…" and "…", sent six seconds after the questions, with no updates. The first frame
  round was then asked over an empty brief.
- **An apostrophe breaks `echo '{...}'`.** The README now uses quoted heredocs, which is safer and
  still asks a person to write JSON, escape it and copy each id.
- **The session took 24 calls**, 20 of them carrying a reply as a JSON object keyed by id. Eight
  of those were `{"chunk-N": ""}`, a pass. JSON suits a front end, not a person at a terminal.

## What it does

When stdin and stdout are both a terminal and `--json` isn't given, `storyboard turn` asks what
the turn shows, reads each reply as a line, and builds the answers object itself. By kind:

| kind | What's asked | Enter on an empty line |
| --- | --- | --- |
| `questions`, intake's | Each of the three, word for word, one at a time | Asks it again: nothing is recommended, so there's nothing to take, and intake's answers come first |
| `questions`, open | The question, with its recommended answer beneath | Takes the recommended answer |
| `questions`, a menu | The question and its options numbered, the recommended one marked | Takes the recommended option |
| `research` | The message | Runs the research turn; `skip` drafts without it, as `--done` does |
| `chunk` | The chunk, as it reads today | Passes it; anything else corrects it |
| `accept` | "Accept it and write keyframes.md? y, or say what to change" | Stops, with nothing accepted |
| `accepted`, `no-planner` | Printed as today, and it stops | Not asked |
| `refused` | The problem, then what they'd change | Stops, exit 1 |

On a menu a number in range is that option, and any other text is the person's own words. Only
`y` or `yes` accepts: an accept is never a default. A round's answers go to the flow together, as
one turn, once its last question is answered.

```text
Frame, question 2 of 2 (done-4):
What would be the first sign the greeting works for you?
  1. It greets you every session and you leave it on for weeks (recommended)
  2. It makes you smile and you start work right away
  3. It runs on its own when you start a session, with no setup each time
A number, your own words, or Enter for 1: 3

Chunk 2 of 7 of the draft:
- **C1 (never-in-the-way)**: The greeting never blocks the screen or slows startup.
What's wrong or missing? Enter passes it: C1 should also say it never locks the machine.
```

## One turn or a loop

Today a call is one turn. The proposal is a loop: it keeps going, turn after turn in the one
process, until the draft is accepted, a turn can't go on, or the person stops with Ctrl-C or
Ctrl-D. Each pass of the loop is still one call of `runTurn`, and the files hold the state, so
stopping loses the replies typed for the round in hand and nothing else. The next `storyboard
turn` shows that round again. `--done` applies to the first turn only. This is the owner's
choice; one prompted turn a call is the smaller build, and still leaves 24 calls.

## Where it lives

- `bin/storyboard.js` opens the line reader, with `node:readline/promises`, as it opens stdin
  today, and only when both streams are a terminal. It passes it in on `Io` as an optional
  `ask: (prompt: string) => Promise<string | null>`, null at the end of input.
- A new module, `src/prompt.ts`, in the shells ring: given a `Shown` and `ask`, it returns the
  answers, or that the person accepted, skipped or stopped. It imports no Node API, so a test
  drives it with scripted lines. `cli` calls it and loops.
- A new module goes on the map in the same change: the shells zone in `fallow.toml`, a row in
  `docs/architecture.md`, a case in `test/integration/layout.test.ts`, and the `cli` row, the
  shells line and the Front ends section, which say "one turn" and "print the result" today.
- No door changes. Reading is open to every ring but the core, and a prompt writes no file,
  starts no process and calls no model. `src/flow.ts` and the core don't change.

## Detecting it, and turning it off

It prompts when `io.ask` is there and `--json` isn't. The bin gives `ask` only when
`process.stdin.isTTY` and `process.stdout.isTTY` both hold, so `storyboard turn | tee log` prints
as today. Piped stdin, empty or not, never prompts: empty still means "no answers", and shows
what's waiting. `--accept` runs its one turn and prints, as today.

This does change one thing: a bare `storyboard turn` at a terminal prints what's waiting and
exits today, and would prompt instead. `--no-input` keeps the print and the exit, for a script
run under a terminal and for a person who only wants to look. Exit codes are unchanged: 0, 1 for
a refused accept, 2 for the rest. Ctrl-C ends the process as it does now.

## What stays the same

- The JSON on stdin and what `--json` prints, kind by kind, pinned by
  `test/contract/turn-json.test.ts`. That test isn't touched.
- The skill, which always passes `--json` and never sees a prompt.
- The answers log. An answer taken by Enter or by number is logged as the recommendation's or the
  option's text, word for word, exactly as if it had been typed. The log doesn't say how it came.
- What a placeholder does. "…" typed at a prompt is still an answer; the prompt only removes the
  example it was copied from.

## Tests

All offline, on the scripted line reader and `test/helpers/fake-models.ts`:

- `src/__tests__/prompt.test.ts`: each kind; a number, Enter and own words on a menu; an empty
  line at intake asking again; `y` alone accepting; the end of input stopping.
- A CLI test that drives a whole interview to `accepted` through `ask`, and checks the log
  against the same answers piped as JSON.
- One test that piped stdin never prompts, and one that `--json` with `ask` present never does.

## Open questions

1. **A loop, or one prompted turn a call?** Lean: the loop.
2. **Should Enter take the recommendation?** The second keyframes redraft found twelve of twelve
   answers were the recommendation
   ([its record](../research/keyframes-second-redraft.md#what-the-misses-that-remain-suggest),
   item 3), and Enter makes that the cheapest reply there is. Lean: Enter takes it on a menu,
   where the person has read every option; on an open question the recommendation shows only
   after an empty line, and a second Enter takes it.
3. **Multi-line answers.** A pasted paragraph with line breaks would answer the next questions
   too. Lean: one line an answer at first, and a line ending in `\` carries on.
4. **Should the skill ever use it?** Lean: no. It has no terminal, and `--json` is its contract.
5. **Is this a third front end?** The sketch's open question asks which front end comes first, the
   skill or ACP in Zed. This is the CLI's own text mode grown, not a new one, but it's the owner's
   to say, and it shouldn't go ahead of ACP without that.
6. **Both streams a terminal, or stdin alone?** The request was for stdin a terminal and no
   `--json`. This page asks for stdout to be one too, so a redirected run never waits on a prompt
   nobody sees. Lean: both.
