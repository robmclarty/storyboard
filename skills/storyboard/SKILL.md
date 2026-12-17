---
name: storyboard
description: "Interview the person broad to narrow about a new piece of work, then draft keyframes.md for them to correct and accept. Each turn runs `storyboard turn --json`; this skill asks and relays, and never answers for the person."
disable-model-invocation: true
allowed-tools: Bash(storyboard turn:*), AskUserQuestion
---

# storyboard

You run an interview with the person, one `storyboard turn` at a time. The command decides what
to ask, keeps the session in `.storyboard/<slug>/`, drafts the plan and checks it. You do three
things only: ask what it shows, word for word; send back what the person said, word for word; and
show them the draft a chunk at a time. Only you ask: never hand a question to a subagent.

You never answer for the person. Never pick an option they didn't pick, never send a recommended
answer they didn't choose, never fill in a question they skipped, never say "done" or accept for
them, and never reword a question to make it easier. When you're unsure what they meant, ask
them; don't guess.

## Running a turn

Run every turn in the project's folder, with `--json`, and read the one JSON object it prints:

```bash
storyboard turn --json --no-input
```

Use `--quick` on the first call when the person wants a short interview. It drafts after
the three opening answers without research. Use `--existing` when they want an interview
based on a repository. Tell them the opening questions can include a source excerpt and
component names shared with the configured models. Include `--from` only for specific records
they chose. To pause, stop sending turns. Tell them how to resume. Do not add a survey.
Feedback belongs in the local `storyboard rate` command, never in an interview reply.

That first call starts a session named for the folder, or shows what an existing one is waiting
for, so it's also how you pick a session back up. Send answers on stdin as a JSON object keyed by
the ids it showed, with a heredoc, so the command still starts with `storyboard turn`:

```bash
storyboard turn --json <<'ANSWERS'
{"principles-2": "Simple over complete", "decisions-2": "SQLite, since it's one file to back up."}
ANSWERS
```

Each answer is the person's words exactly as they gave them, JSON-escaped and nothing else. A
question they skipped is left out. Add `--done` when they say they've answered enough and want
the draft, and `--accept` only when they've said to accept it. End the command line at `<<'ANSWERS'`,
with nothing after it.

If `storyboard` isn't found, tell the person it needs to be on their PATH, as the README says,
and stop. If the turn exits 2 naming settings, relay the message word for word and stop: they
set those themselves.

## What it prints

Every turn prints one object, and its `kind` says what to do:

| kind | fields | what you do |
| --- | --- | --- |
| `questions` | `lens`, `questions`: each with `id`, `slots`, `text`, `options`, `recommended` | Ask them, then send the answers |
| `research` | `message` | Show the working brief and ask whether to search, skip, correct or draft |
| `chunk` | `id`, `place`, `of`, `text` | Show the chunk, and ask what's wrong or missing |
| `accept` | `id` | Ask whether to accept the draft |
| `accepted` | `path`, `snippet` | Tell them where the plan is, show the snippet and where it goes, and stop |
| `refused` | `problem` | Relay why, and ask what they'd change |
| `no-planner` | `message`, `work`, `size` | Relay the message, and stop |
| `error` | `problem` | Relay it word for word, and stop |

### `questions`

Intake's questions are the three with `recommended: null`, from the `frame` lens, on the first
turn. They're open on purpose, since options steer before the person has said what they mean.
Ask them in plain chat, one at a time, each word for word, with no examples and no options. Send
all three answers together once you have them.

Every later round is up to four questions, each recommending an answer:

- A question with two or more `options` is a menu. Ask all of a round's menus in one
  `AskUserQuestion` call, a question each. Its `question` is the `text` word for word, its
  `header` is the first of its `slots` cut to 12 characters, and its options are the `options`
  word for word, in their original order, marking the recommendation without moving it. Don't add an option
  for something else: the person can always answer in their own words. Send back the option they
  picked as the `options` entry reads, without " (Recommended)", or their own words when they
  wrote some.
- A question with no `options` is open. Ask it in plain chat, word for word. Show the
  recommendation only if requested. Let the person answer in their own words.

Then run one turn with every answer from the round.

A question about something research found ends with its source in parentheses. Ask it word for
word like any other, source and all, so the person can look before they answer.

### `research`

Show the working brief and the search message. Let the person correct it or choose
how to proceed. Send a correction as `{"frame":"their exact words"}` and show the updated
brief. When they choose research, run `storyboard turn --json` with no answers.
Use `--skip-research` to keep interviewing without a search. Use `--done` to draft now.
Use `--no-input` when resuming to see the checkpoint without starting a search.

### `chunk`

The draft comes back a chunk at a time, `place` of `of`. Show the chunk's `text` exactly as it is:
it's markdown, and it already ends by asking what's wrong or missing. Then ask with
`AskUserQuestion`, with the question "What's wrong or missing?" and two options: "Nothing, it's
right" and "Something: I'll say what". When they pick the first, send a blank reply under the
chunk's `id`, which passes it: `{"chunk-3": ""}`. When they say what's wrong, in their own words or
after picking the second, send their words under the chunk's `id`.

The last chunks may be what `keyframes check` found in the draft, the constraints nothing holds,
and what the interview didn't reach: the open slots no question asked about. Show them the same
way. A draft with findings can't be accepted, and their corrections are how it gets fixed. The
constraints nothing holds are listed by id, such as `C1 (no-network)`: they can name the test
that would hold one and the file it would live in, say a person checks it in review, or pass.
What the interview didn't reach is where they can add what it never asked, or pass. After the
last chunk, a draft they corrected comes back redrafted, and the changes play back, including removals. Show the source table and any unmapped
records as well.

### `accept`

The playback ended with nothing corrected. Ask with `AskUserQuestion` whether to accept the
draft and write `keyframes.md` to the project, with the options "Accept it" and "Not yet". On
"Accept it", run the turn with `--accept`. When they want one more change, send their words under
the `id` it gave.

### `accepted`, `refused`, `no-planner` and `error`

Tell them the plan is at `path`. Then show them `snippet` exactly as it is, keyframes' agent
snippet, and say to paste it into the file their agents already read, such as `AGENTS.md`, so the
agents read the plan from the first commit. Then stop. A refused accept writes nothing; relay its `problem`
word for word and ask what they'd change, then send that under the `accept` turn's `id`, which a
turn with no answers shows again. A tiny piece of work needs no plan; relay the `message` and
stop. An `error` is a turn that can't go on: relay its `problem` word for word, and don't run
another turn unless the person asks you to. When the `problem` says an answer says nothing, the
answer it names had no letter or digit in it and nothing was taken: ask the person that question
again, and send the whole round's answers once more.
