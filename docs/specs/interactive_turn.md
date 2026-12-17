# storyboard: an interactive turn at the terminal

2026-11-13. It began as a proposal, the owner approved it the same day with every lean taken, and
it's built: [Built](#built) says where the build differs from this page. It comes from the first
live interview with research, run the same day, whose log is `.storyboard/my-idea/answers.jsonl`
in that run's scratch project ([its record](../research/first-research-interview.md)).

## Current behavior

The original design below records the first build. The [CLI guide](../../README.md#running-an-interview)
covers the current commands. Completed answers survive a pause inside a round. Use `/draft`
to draft early and `/rate` to record optional feedback. The working brief appears after
intake and at the research stop. A correction there updates the brief before searching.
At that stop `skip` continues to intent without searching. Model steps name the work in
progress and local review actions stay quiet.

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

## Settled

The owner settled all six on 2026-11-13, each by its lean.

1. **A loop, or one prompted turn a call?** The loop.
2. **Should Enter take the recommendation?** The second keyframes redraft found twelve of twelve
   answers were the recommendation
   ([its record](../research/keyframes-second-redraft.md#what-the-misses-that-remain-suggest),
   item 3), and Enter makes that the cheapest reply there is. Enter takes it on a menu, where
   the person has read every option; on an open question the recommendation shows only after an
   empty line, and a second Enter takes it. This overrides the table above, which shows an open
   question's recommendation beneath it.
3. **Multi-line answers.** A pasted paragraph with line breaks would answer the next questions
   too. One line an answer, and a line ending in `\` carries on.
4. **Should the skill ever use it?** No. It has no terminal, and `--json` is its contract.
5. **Is this a third front end?** No: it's the CLI's own text mode grown.
   [The architecture](../architecture.md#front-ends) says so.
6. **Both streams a terminal, or stdin alone?** Both, so a redirected run never waits on a
   prompt nobody sees.

## Built

2026-11-13. Approved by the owner with every lean taken, and built as this page says:
`src/prompt.ts` asks, `src/cli.ts` loops, and `bin/storyboard.js` opens the line reader at the
first line asked for. `src/flow.ts` and the core didn't change. The build differs from the page,
or settles what it left open, in these places:

- **A bare number out of range on a menu is asked again**, with a note, where the page says any
  other text is the person's own words. `7` on a menu of three is almost surely a slip, and
  taken as words it would go to the model as the answer. A number with words beside it, such as
  `7 of them`, is still their own words.
- **`n` or `no` at the accept stops**, as an empty line does, where the page says anything but
  `y` or `yes` is a correction. `no` sent as a correction would cost a redraft and say nothing.
- **A question with nothing recommended asks again on an empty line**, whether it's intake's or
  not, and a menu's recommendation that isn't one of its options shows beneath them and is what
  Enter takes. The page covers neither.
- **At research, anything but Enter or `skip` is asked again.** The page names only those two.
- **After a refused accept**, what they'd change is a correction of the last chunk played, sent
  under its id as the JSON path takes it at an accept. Stopping there exits 1.
- **A line ending in `\` is joined to the next with one space**, each trimmed, which the page
  leaves open.
- **Stopping exits 0**, or 1 after a refused accept, and prints one line saying nothing was sent
  for the round and that `storyboard turn` picks it up.
- **`ask` being there is the whole test for a terminal.** The CLI asks when `io.ask` is there
  and `--json`, `--accept` and `--no-input` aren't, and then never reads stdin.
- **The models are opened once a call and let go once**, however many turns the loop runs.
- **The log is the same as the JSON path's**, `call` numbers included, since each pass of the
  loop is one call of `runTurn`: `test/e2e/interview.test.ts` drives one interview both ways and
  compares the two logs whole.
- **A typed answer that says nothing is asked again.** The page's "What stays the same" says
  "…" typed at a prompt is still an answer. Since 2026-11-13 the flow refuses a round in which
  an answer to a question has no letter or digit, so the prompt asks that question again with
  the note "That says nothing, and an answer needs words." rather than send it. Enter is as it
  was, and a reply to a chunk is never held to it.
- **It says what it's doing while a turn runs.** The page shows nothing between a reply and
  the next prompt, and research takes minutes. Before each turn the loop prints one plain line:
  "Thinking…", or "Looking on the web, which takes a few minutes…" after Enter at the research
  stop, or "Checking the draft…" after an accept. That's as much as the shell can know without
  asking the flow, so the first turn of a session picked up at the research stop says
  "Thinking…" too. No spinner, timer or cursor control, and never under `--json`, `--no-input`,
  `--accept` or piped stdin, whose output is as it was.
- **Not tried at a real terminal by a person yet.** The tests drive `prompt` and the CLI on
  scripted lines. The bin's line reader, with Ctrl-C and Ctrl-D, is checked by hand.
