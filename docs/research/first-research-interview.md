# The first interview with research

The third live interview, run on 2026-11-13, and the first with research in it. It's the live run
that build step 1 of [research before the draft](../specs/research_lenses.md#build-order) was
waiting for. The first two redrafted keyframes' own plan from its owner's memory
([the first record](keyframes-redraft.md), [the second](keyframes-second-redraft.md)). This one
started from a fresh idea: a funny animated avatar on the desktop that greets its owner with "hey
rob, let's get to work", with something new and weird every time, for up to a day of work.

- **When.** The log's stamps are UTC and run from `2026-11-13T15:44:10Z` to
  `2026-11-14T02:19:12Z`, which is 08:44 to 19:19 on the 13th where it ran, with a gap of six
  hours and forty minutes between calls 7 and 8.
- **Where.** `~/scratch/my-idea/`, a fresh folder outside every repo. The session is
  `.storyboard/my-idea/` there: `answers.jsonl`, 31 lines, and `brief.md`. The accepted plan is
  `keyframes.md` beside it. Every line and call number below is that log's.
- **On what.** The log doesn't record a model or a provider. Research ran, and so far it runs
  only on the default `claude-cli` provider ([the spec](../specs/research_lenses.md#provider-and-tools)), so
  that's the provider; the frontier model isn't known from the log. The README then named
  `qwen3.6:35b` as the local model, and the owner reports that it froze the 32 GB Mac it ran on.
  The log shows only that call 2 wrote the intake answers and nothing else, and that the
  classification came on call 3, five and a half minutes later.
- **The plan.** The accepted `keyframes.md` is 562 of 2,000 words, 22 items. A copy of it passes
  `keyframes check --strict` with no findings: `constraints 4 · 4 unlinked`,
  `scenarios 3 · 3 unlinked`.

There's no hand-written plan to set this one beside, so the comparison here is the first draft
against the accepted one. Nothing below is concluded past what the log, the brief and the tree
show. Where the owner remembers something the log doesn't hold, both are given.

## What the interview asked

Twenty-four `storyboard turn` calls: intake, five rounds of questions with research between the
second and the third, one draft, a playback of seven chunks with six corrections, one redraft, a
second playback with none, and accept.

The log keeps each question as it was phrased, not the bank question it came from, so the Bank
column names the one each reads as adapted from. The Answer column says how the person answered:

- **recommended** means the question's recommended answer, word for word;
- **offered** means another of a menu's options;
- **own** means the person's own words.

| Round | Call | Lens | Slot | Question | Kind | Bank | Answer |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 1 | frame | intake | What is it, and who's it for? · What would make it a success, and how much time is it worth? · What must it never do? | intake, open | `intake-1` to `intake-3` | placeholders: "A … for …", "…" and "…" (line 2) |
| 2 | 3 | frame | makes | When someone uses it, which is closest to what they end up with? | menu of four | `makes-kind` | offered: nothing, the work is in what the tool does |
| | | | scope | What's the nearest thing someone might mistake it for, and how is it not that? | open | `scope-not` | own: not a productivity tool, a widget with useful info or a virtual assistant; it does nothing useful on purpose |
| | | | prior-art | What does the work start from? | menu of four | `prior-art-start` | recommended: nothing, an empty folder |
| | | | problem | What do the people it's for do about this today without it, and what does that cost them? | open | `problem-today` | own: the screen greets me with nothing, so starting work feels flat |
| 3 | 4 | frame | no-gos | When your screen greets you at the start of a session, what's the worst thing the greeting could do? | menu of four | `no-gos-worst` | own: never lock up the system, block the screen or slow startup; the last two are the recommended option's |
| | | | done | What would be the first sign the greeting works for you? | menu of three | `done-sign` | offered: "It makes me smile and you start work right away", the second option with one pronoun changed |
| 4 | 6 | research | rivals | Momentum, a popular browser new-tab extension, already greets you by name with a line much like "hey rob, let's get to work" over a new photo each day, so how is your greeting different from it? | open, raising `competitive-1` | `rivals-differ` | own: an avatar on the desktop, not a tab; weird and wacky, not a calm picture; no weather, to-dos or quotes |
| 5 | 7 | intent | principles | If someone building the avatar while you're away had to pick between a bigger, wilder gag and a lighter one that starts instantly, what should they hold to? | open | `principles-away` | recommended: light and instant over big and wild |
| | | | decisions | Your avatar faces a fork: does it greet you and then go away on its own, or does it stay on the desktop for the whole session? | menu of three | `decisions-fork` | offered: it stays on the desktop all session |
| | | | constraints | Where must the avatar run? | menu of three | `constraints-runs` | recommended: only on my own Mac |
| | | | taste | Apart from a calm photo like Momentum's, is there a kind of weird the avatar should never be, such as creepy, mean, cringey or a nagging helper like Clippy? | open | `taste-never` | own: the recommended answer, with "like Clippy" and a sentence added |
| 6 | 8 | intent | questions | What's the biggest thing you don't know yet about your desktop avatar? | menu of four | `questions-unknown` | offered: whether the jokes stay fresh enough after weeks |
| | | | ideas | What might the avatar do someday, beyond this first version, such as new gags, moods or ways of saying "hey rob, let's get to work"? | open | `ideas-later` | own: four ideas |

Thirteen questions after intake: seven menus and six open. Of the thirteen answers, three were the
recommendation word for word, four were another offered option, and six were the person's own
words. In the second redraft all twelve were the recommendation.

How the scheduler moved, from the log and from `brief.md`'s "asked N times":

- **Intake.** Call 1 asked intake's three. Call 2 took the answers six seconds later, and
  `interpret` read no update from them (`"updates": []`). Call 3 classified the work as a medium
  product and phrased the first round.
- **The frame's six follow-ups.** With nothing read from intake, every frame slot was Missing.
  Round 2 took the three slots no question had asked about (makes, scope, prior art) and then the
  first impact-3 slot, problem. Round 3 had room for two, and took no-gos and done. That's the
  frame's cap of six. Audience and appetite got no follow-up: the brief has each "asked once", by
  intake alone. Audience was Partial by then, from an aside in the problem answer, which
  interpret read as "Just me, at the start of each work session", and appetite was Missing.
- **The research stop.** Call 5 took round 3's answers and stopped, since research was due. Call 6
  ran it, logged four findings (line 8) and asked one question, about the first (line 9).
- **The intent lens.** The answer at call 7 made rivals Clear, so the intent lens went on. It
  asked four slots in round 5 and the last two in round 6, one question a slot, which is its cap
  too.
- **The draft.** Call 9 drafted, with four slots still open: audience, decisions and questions
  Partial, and appetite Missing. Every slot had been asked about, so the playback had no chunk for
  what the interview didn't reach.

## What research found

One `researched` entry (line 8, call 6) holds four findings, all on `rivals`, with no notes:

| Finding | What it found | Source | Raised |
| --- | --- | --- | --- |
| `competitive-1` | Momentum, a browser new-tab extension that greets you by name over a new photo each day, "very close to" the idea's greeting, in a tab and with weather, a to-do list, a daily focus and quotes | a TidBITS review dated 2015-12-16 | `rivals-6`, call 6 |
| `competitive-2` | Porchlight, a paid macOS app that changes the lock-screen message with the time of day: "the nearest native Mac app to your idea", text only, shown before login | `hunted.space` | never |
| `competitive-3` | `fortune \| cowsay \| lolcat` from a shell's start-up file: free, light and built for fun, but only when a terminal opens and not addressed to you | a blog post dated 2024-03-23 | never |
| `competitive-4` | Good Morning – New Tab by cloudHQ, one of many Momentum-style extensions | the Chrome Web Store | never |

Two things to note, neither a fix:

- **Three of the four were never put to the person.** `brief.md` still lists them as "not asked
  about yet". One answer made `rivals` Clear, and a Clear slot scores 0, under the floor of 1
  (`src/scheduler.ts:30, 36, 43`), so the slot was never worth a second question. That's the spec
  as written: the scheduler asks about the slot again "while it's Partial". So the question
  `phrase` picks first is the only one a clear answer leaves room for. Porchlight, which its own
  finding calls the nearest native app, shaped nothing in the plan.
- **The one raised rests on a 2015 article.** Momentum is still the nearest well-known thing, but
  the page is nearly eleven years old. The owner settled the same day that research prefers the newest
  sources and the thing's own site
  ([Settled](../specs/research_lenses.md#settled), "Research prefers the newest sources"). This
  run's findings were made before that rule.

## How the finding flowed into the plan

This is what the build step was for. The finding became a question with its source (line 9). The
person answered in their own words (line 10): "Mine is an animated avatar on my desktop, not a
browser tab with a photo and a line of text. The point is the weird and wacky: something
unexpected and funny every time I look, not a calm nice picture. And no weather, to-dos or
quotes." `interpret` read that one answer into four slots: rivals, taste, scope and decisions.

| What the person said (line 10) | Slot, and what it held after | In the accepted plan |
| --- | --- | --- |
| "an animated avatar on my desktop, not a browser tab with a photo and a line of text" | scope: "Not a browser new-tab page with a photo and a line of text" | The Intent's "or a browser new-tab page with a photo and a line of text" |
| the same sentence | decisions, Partial: "An animated avatar on my desktop, chosen over a browser tab with a photo and a line of text" | D1 (desktop-avatar-over-tab). Its `because:`, "A browser tab only shows when I open one", came from the correction at call 15 (line 21) |
| "something unexpected and funny every time I look, not a calm nice picture" | taste: "Weird and wacky: something unexpected and funny every time I look" and "Never a calm nice picture like Momentum's daily photo" | T1 (weird-and-wacky) and T2 (no-calm-picture) |
| all three sentences | rivals, Clear: three statements, two of them starting "Unlike Momentum" | I5 (unlike-momentum), with its source, after the correction at call 16 (line 22) made two Ideas one |

The finding reached one later question too: `taste-7` opens "Apart from a calm photo like
Momentum's".

The loop held: finding, log, question, answer, draft. One thing found on the web put a line in the
Intent, a Taste item, a Decision and an Idea in the plan, each in words the person said or
confirmed, and the session never searched twice. Two notes on it:

- The first draft was written before call 10 put the heart of the idea in the brief in so many
  words. What it had of that, "something unexpected and funny every time I look", it had only from
  this answer, in taste and rivals.
- D1 is a Decision read from a difference. The person said "mine is this, not that", and
  `interpret` wrote "chosen over". The spec says a finding never lands as a Decision, since a
  person decides those. Here the person did, by saying why at call 15. It's noted because
  nothing asked them whether it was a choice.

## What the playback fixed

The first playback had seven chunks. The person passed one (Principles, call 11) and corrected
six.

| Call | Line | Chunk | The correction | What it changed in the brief | In the redraft |
| --- | --- | --- | --- | --- | --- |
| 10 | 16 | Intent | "Missing the heart of it: every time I look, it should show something new, weird and wacky that I didn't expect, not the same greeting. Also say it's up to a day of work, no more. You can drop the empty-folder line." | appetite, Missing to Partial: "Up to a day of work, no more". Taste gained "The heart of it: …" | The Intent's first paragraph ends with the heart and no longer says it starts from an empty folder. Its last gives the appetite |
| 12 | 18 | Constraints | "C1 should read: never uses so much CPU or RAM that it slows down or locks up my system." | no-gos: the first statement reworded | C1 reworded |
| 13 | 19 | Scenarios | "Make the scenarios checkable", with three written out: the greeting at the start of a session, a different thing on a second look, and no slowdown all session | done: the one feeling replaced by the three | S1 to S3, and the Intent's "Done is when …" rewritten from them |
| 14 | 20 | Taste | "Drop T1: S1 covers the greeting. Merge T2 and T3 into one …" | taste: eight statements to six | Seven Taste items to five |
| 15 | 21 | Questions | "Q1: I said up to a day; what gives first is the scope: fewer gags, never more time. Q2: it stays all session because I want something new whenever I look at it, not just once at startup; a browser tab only shows when I open one. Keep Q3." | appetite, Partial to Clear. Decisions, Partial to Clear, each with its why | Q1 and Q2 are gone. The appetite is in the Intent. A Decisions section appears, D1 and D2 with a `because:` each |
| 16 | 22 | Ideas | "I5 and I6 aren't ideas, they're how mine differs from Momentum, which the Intent and T4 already say. Merge them into one short line with the source, or drop them if the Intent covers it." | rivals: three statements to one, with the URL | I5 and I6 merged into one I5 |

The two drafts, section by section:

| Section | First draft (line 15) | Accepted (line 23) |
| --- | --- | --- |
| Intent | Three paragraphs. No heart, no appetite. "it starts from nothing: an empty folder". "Done is when it makes me smile and I start work right away." | Three paragraphs. The heart closes the first, done is two things to see, and the appetite closes the third |
| Principles | P1, P2 | The same |
| Constraints | C1 to C4, none with a `held-by:` | C1 reworded. Still none with a `held-by:` |
| Scenarios | S1 (smile-then-work): "It makes me smile and I start work right away." | S1 (greets-at-start), S2 (different-second-look), S3 (no-slowdown-all-session) |
| Decisions | None: the slot was Partial, so it was Q2 | D1 (desktop-avatar-over-tab), D2 (stays-all-session) |
| Taste | T1 to T7 | T1 to T5 |
| Questions | Q1 (time-worth), Q2 (why-avatar-stays), Q3 (jokes-stay-fresh) | Q1 (jokes-stay-fresh) |
| Ideas | I1 to I4 from the ideas answer, and I5, I6 from rivals | I1 to I4, and one I5 (unlike-momentum) |
| Items | 23 | 22 |

Of the first draft's 23 items the owner kept 13 as drafted (P1, P2, C2 to C4, T4 to T7, I1 to
I4) and 6 reworded or merged (C1, T2 with T3, Q3, I5 with I6). T1 was dropped, S1 was replaced,
and Q1 and Q2 were answered. The second redraft's owner kept 14 of 14, with no correction.

The redraft had eight chunks. The second playback played the seven whose text had changed, and
the person passed each (calls 17 to 23) and accepted at call 24. Principles wasn't played again:
it was passed at call 11 and the redraft left it as it was.

## The misses

Each has its evidence, its cause as far as it's known, and what was done on this branch, by the
commit's subject, or what's proposed. Misses 1 to 7 are the ones the owner named. The rest are
observations from the log, and none of them is fixed here.

### 0. Intake's answers were placeholders

- **Evidence.** Line 2: intake-1 "A … for …", intake-2 "…", intake-3 "…", stamped six seconds
  after the questions, with `"updates": []`. Line 3: the work was classified "product, medium"
  from those three answers.
- **What followed.** The brief was empty until call 4. The first frame round was phrased over
  nothing (miss 5). The frame's six follow-ups went to rebuilding what intake should have given,
  so audience and appetite were never asked again (misses 4 and 9).
- **The owner's memory and the log.** The owner recalls giving the heart of the idea ("something
  new, weird and wacky every time I look") and the appetite ("up to a day of work") at intake-2.
  The log doesn't hold that. Its first words about either are at line 10 (the answer to
  `rivals-6`) and line 16 (the correction at call 10).
- **Cause.** Not known. The CLI's hint prints each id with `"…"` as its value
  (`src/cli.ts:141`), and the README's example then had `"…"` for intake-2 and intake-3, so a
  copied shape sent as it stood would look like this. "A … for …" is nowhere in the tree.
- **Not fixed.** Proposed, for the owner: storyboard asks intake again when an answer says
  nothing. `interpret` did its part by reading no update; nothing acted on that. A small check
  that an answer holds no letter or digit, or is only a shape such as "A … for …", could sit in
  `flow`, which takes what the person said. Whether asking again changes the turn's JSON is the
  owner's call. The interactive turn proposed in
  [its spec](../specs/interactive_turn.md) would close the same gap at a terminal, by asking
  intake again on an empty line.
- **Also.** `classify` gave a kind and a size with nothing to read. Whether it should refuse is
  the same question.
- **2026-11-13: built**, as "fix(flow): refuse an answer that says nothing, before it's logged".
  An answer to a question says nothing when it has no letter and no digit in any script, which
  is a test the brief owns. The flow refuses the round before any of it reaches a model or the
  log, as it refuses any turn that can't go on: exit 2, and `{"kind": "error"}` under `--json`,
  with no new kind. The same questions are still waiting. At a terminal the prompt asks that
  question again instead of sending it. This run's intake-2 and intake-3 would have been
  refused.
- **What it doesn't catch.** "A … for …" has letters, and no rule tells an unfilled shape from a
  short real answer, so intake-1 would have passed alone. A blank answer is still a question
  skipped, not a refusal, and a reply to a chunk is never held to the test: blank passes it.
  `classify` still gives a kind and a size to whatever it's sent.

### 1. What the work isn't landed in Ideas

- **Evidence.** Line 15: I5 (unlike-momentum-desktop) and I6 (unlike-momentum-wacky), each
  starting "Unlike Momentum" and ending with the source. Line 22: "I5 and I6 aren't ideas,
  they're how mine differs from Momentum, which the Intent and T4 already say."
- **Cause.** The `rivals` slot landed in Ideas, and each of a slot's statements becomes an item
  where it lands.
- **Fixed** by "fix(research): land rivals in the Intent, as what the work isn't". A difference
  goes in the Intent's what it isn't, names the thing once and carries no source.
- **Still in the plan.** The accepted plan keeps one such line, I5 (unlike-momentum), because the
  correction offered "one short line with the source". Under the new rule it wouldn't be drafted.

### 2. The Intent left out the heart and the appetite

- **Evidence.** Line 15: the first Intent says what it is, who it's for, the problem, done and
  what it isn't. It has no "new every time I look" and no time. Line 16: "Missing the heart of
  it … Also say it's up to a day of work, no more."
- **What the brief held at that draft.** The heart, only as taste ("Weird and wacky: something
  unexpected and funny every time I look") and in rivals, both from line 10. The appetite slot
  was Missing: nothing had been said about time. So the request's "the brief held both" is true
  of the heart in other words and other slots, and not of the appetite.
- **Cause.** The draft prompt drew the Intent from the slots that land there. What makes the work
  this thing sat in a slot that lands in Taste, so it became T2 and never reached the Intent.
- **Fixed** by "fix(draft): carry what makes the work this thing, and the appetite, in the
  Intent". For the appetite, the fix is the rule itself: the Intent gives it whenever the slot
  holds something.

### 3. The Scenario from done was a feeling, and done was marked Clear

- **Evidence.** Line 6: `done-4` offered "It makes you smile and you start work right away" as
  its second option. Line 7: the person answered "It makes me smile and you start work right
  away", and `interpret` marked done Clear with "It makes me smile and I start work right away".
  Line 15: that was S1 (smile-then-work), and the Intent's "Done is when". Line 19: "Make the
  scenarios checkable", with three written by hand.
- **Cause, one call after another.** The log records no model's reasoning, so how much was the
  prompts' wording and how much the model's judgment is inferred.
  1. `phrase` wrote the feeling. The bank's `done-sign` offers four things someone could see. The
     option was new, and by then taste held "It should make me smile". `phrase` was sent the
     slot's Clear line, and its prompt never said an option should meet it.
  2. `interpret` had the Clear line, which calls a feeling Partial, and marked it Clear. Its one
     sentence on menus was "Picking a recommended answer confirms it", which doesn't keep
     confirming a value apart from judging its status. The line's one example of a feeling, "it
     works well", isn't much like "it makes me smile".
  3. `draft` lifted it. Its rule asked for someone doing something and something holding, and the
     slot arrived Clear.
- **Fixed** by "fix(draft): lift a Scenario only where something checkable holds, never from a
  feeling", which tightens all three calls and the frame's Clear line for done.

### 4. Q1 asked for the whole appetite

- **Evidence.** Line 15: "Q1 (time-worth): How much time is it worth, and what gives first when
  time runs short: the scope, the polish or the date?" Line 16, earlier in the same playback:
  "it's up to a day of work, no more". Line 21: "Q1: I said up to a day; what gives first is the
  scope".
- **What the log shows.** When Q1 was drafted the slot was Missing, so asking both halves matched
  the brief. The question was the slot's own prompt joined to its Clear line, which is the second
  record's item 6 again. By the time its chunk was played, the person had given one half, and had
  to say so.
- **Cause.** The draft was told to ask at most one Question for an open slot, and not to ask only
  for what the slot lacks. The slot counted as asked about because intake-2 had asked it, though
  the answer was a placeholder.
- **Fixed** by "fix(draft): ask an open Question only for what its slot still lacks". The fix
  covers a slot that holds one half. A playback is not redrafted between chunks, so this run's
  Q1 would have read the same.

### 5. The first frame round's recommendations were the bank's

- **Evidence.** Line 4: all four recommendations are the bank's, word for word: "A file they
  write and keep editing", "Nothing close enough to be mistaken for it.", "Nothing: an empty
  folder" and "They work around it by hand each time, and it costs them time and mistakes."
  `makes-3` and `prior-art-3` keep the bank's options unchanged, and `scope-3` keeps its text.
- **Cause.** The brief was empty (miss 0), so there was nothing to adapt to. `phrase` didn't
  ignore a brief it had: from round 3 on, every question is worded for this work.
- **Fixed** by "fix(phrase): write each recommendation for this work, not hand back the bank's".
  Over an empty brief it now prefers the slot's open question to a menu of guesses.
- **Still open.** Three of the bank's open questions recommend an answer that commits to nothing,
  which is the second record's item 2. The first Intent's "it starts from nothing: an empty
  folder" was a bank default of that kind, from the `prior-art-start` menu, taken and drafted,
  and the person dropped it (line 16).

### 6. No constraint got a `held-by:` line

- **Evidence.** Line 11: `constraints-7` was "Where must the avatar run?", a menu from
  `constraints-runs`. The question that asks which test would hold each constraint,
  `constraints-never`, was not asked. Lines 15 and 23: four Constraints, none with a pointer. The
  check on the accepted plan reads `constraints 4 · 4 unlinked`, and `scenarios 3 · 3 unlinked`.
- **The same miss as before.** The second record's first of four things: "the question that asks
  for a test … was never put to the person". There it was `constraints-limits`.
- **Not fixed.** The owner asked to be asked before the scheduler changes or a question becomes
  mandatory. Why it keeps happening, and what's proposed, is
  [its own section](#why-the-constraints-question-keeps-being-the-wrong-one) below.

### 7. The README's local model and its `echo` examples

- **Evidence.** The README named `qwen3.6:35b`, about 23 GB, which the owner reports froze a
  32 GB Mac. Its example sent answers as `echo '{...}' | storyboard turn`, which an apostrophe in
  an answer breaks, and showed `"…"` as two of the three answers (miss 0).
- **Fixed** by "docs(readme): name a small local model, and send answers by heredoc". The local
  model only runs `classify`, so a small one is enough.
- **Still there.** `src/cli.ts:52` and `src/models/open.ts:78` give `qwen3.6:35b` as their
  example, and the CLI's hints still print `"…"`.
- **2026-11-13: both gone**, by "fix(cli): name a small local model, and stop showing "…" as an
  answer". The help and the missing-setting message name `qwen3:4b-instruct`. The hints for a
  round, a chunk and the accept, and the two errors for stdin that isn't a JSON object, say the
  shape in words and name the ids, with no value to copy: "Answer on stdin as a JSON object
  keyed by these ids: intake-1, intake-2, intake-3, each value your answer in your own words."
  What `--json` prints is as it was.

### 8. Three findings were never raised

See [What research found](#what-research-found). One clear answer closes the slot, whatever else
was found. Whether a slot with several findings should stay open until more of them are raised is
the owner's call, and it bears on the spec's second open question, whether six searches a lens is
enough: here the findings didn't run out, the asking did.

### 9. Audience stayed Partial and was never asked about

Line 5 read "Just me, at the start of each work session" into audience from the problem answer,
as Partial: its Clear line also asks whether anyone else reads or runs what the work makes. No
question after intake asked about it, the frame being at its cap, and the first draft raised no
Question for it. It's Partial in the final brief. For a tool with one user that's a small loss,
but an impact-3 frame slot went to the draft open and unnoticed.

### 10. The questions slot stayed Partial, and the draft asked for the lean itself

Line 14: the person took "Whether the jokes stay fresh enough …" from the menu, and the slot was
Partial, since it had no lean. `questions-lean` was never asked: the intent lens had one question
a slot. Line 15: the draft wrote Q3 as "Will the jokes stay fresh enough that it still makes me
smile after weeks, and which way do you lean on it?", which puts storyboard's own question to the
person inside the plan. The person said "Keep Q3" (line 21), and the redraft dropped the clause
anyway. The slot is Partial in the final brief.

### 11. One answer became several items that say the same thing

Line 20: "Drop T1: S1 covers the greeting. Merge T2 and T3 into one". T2 and T3 were both "weird
and wacky", read as two statements from two answers (lines 10 and 12), and T1 repeated the
Intent's first sentence. The same happened across sections: the answer at line 10 went into four
slots, which is how I5 and I6 came to repeat what "the Intent and T4 already say". In the final
brief, taste still holds "The heart of it: every time I look …" beside "Weird and wacky:
something unexpected and funny every time I look …". The intent rubric already steers away from
one thing said twice; the draft didn't hold to it.

### 12. A correction that names a Scenario records no items

Line 19's correction names S1, S2 and S3, and its `"items"` is empty. The flow finds item ids
with a pattern that has no `S` in it (`itemsIn`, `src/flow.ts:110`). Scenarios came after that
pattern was written.

**2026-11-13: fixed**, by "fix(flow): record the Scenarios a correction names". The pattern has
`S` now, so that correction's text records `["S1", "S2", "S3"]`. The items go to the redraft
beside the correction's words and are checked nowhere else: the log reads any token there, so
the old line still replays. `M` isn't in the pattern, since the draft call writes no Map part
yet; it joins when one does.

## Why the constraints question keeps being the wrong one

Two live runs have now asked a constraints question, and neither asked `constraints-never`, the
one that asks which test would hold each constraint and where it would live. The second redraft
got `constraints-limits` and this run got `constraints-runs`. Nothing is built here. This section
says why it happens, as far as the tree and the two logs show, and what could be done. The logs
record no model's reasoning, so the account of what `phrase` did is inferred from what it was
sent and what it wrote.

### Four causes, stacked

None of them is in the scheduler or the draft.

1. **Only `phrase` picks the bank question, and nothing tells it broad comes first.**
   - The scheduler returns a lens and its slots, and no question (`src/scheduler.ts:109-133`).
   - The flow hands `phrase` every bank question about the round's slots, intake's apart
     (`src/flow.ts:204`). They arrive in the bank's order, and nothing says the order matters.
   - The prompt says to "adapt the one that fits best" (`src/models/phrase.ts:35`).
   - A question's id is its slot and the call (`src/flow.ts:194`), and what `phrase` is told has
     been asked is each question's text (`src/flow.ts:209`). So nothing, the log included, knows
     which bank question a slot has had.
2. **`constraints-never` opens with a question the frame has already asked.**
   - Its first sentence is "What must it never write, reach or depend on?"
     (`lenses/intent/questions.md:31`). Intake's third is "What must it never do?"
     (`lenses/frame/questions.md:22`), and `no-gos-worst` asks it again.
   - At call 7 the brief held three Clear no-gos (line 7), and `phrase` is sent every slot. Its
     prompt says "Never ask for what the brief already holds, and never ask a question already
     asked" (`src/models/phrase.ts:36-37`), which rules that first sentence out.
   - What's new in the question is its second sentence: "For each, which test would hold the
     line, and where would that test live?" That makes it two sentences asking three things,
     against "A question asks one thing, in one sentence" (`src/models/phrase.ts:66`).
   - `constraints-limits` opens "Besides what it must never do". `constraints-runs`, "Where must
     it run?", is the only one of the three the brief didn't already answer here, and the slot's
     Holds lists "where it runs" (`lenses/intent/SKILL.md:18`).
   - The second redraft had the same shape: three no-gos from intake in the brief, and `phrase`
     took `constraints-limits`.
3. **Nothing tells `phrase`, or `interpret`, that a constraint needs its test.**
   - The slot's Clear line (`lenses/intent/SKILL.md:32-36`) asks for a rule "that a test or a
     person could check", or "none beyond the no-gos". Only the Holds cell says "how a test would
     show each".
   - So "Runs only on my own Mac" was Clear by the line (line 12). The slot's score went to 0,
     and the intent lens was at its cap of six after call 8, so no second question could come.
   - The commit that wrote these bank questions, "feat(lenses): ask for testable constraints,
     concrete forks and ideas", gave the fork a bank entry and a rule in the `phrase` prompt. It
     gave the testable constraint a bank entry alone. The fork rule held in both live runs:
     `decisions-4` there and `decisions-7` here each name a real fork. The constraints entry was
     asked in neither.
4. **Three of this plan's four constraints never pass through the constraints slot.**
   - C1 to C3 come from no-gos, a frame slot. Its bank questions (`no-gos-worst`, `no-gos-line`)
     and its Clear line (`lenses/frame/SKILL.md:47`) never ask for a test.
   - The draft gives a constraint its `held-by:` only when an answer named its test
     (`src/models/draft.ts:84-89`), and no answer in the log names one.
   - A playback chunk is made for what the check finds and for slots nobody asked about
     (`src/draft.ts:122-133`). An unlinked count is neither, so `constraints 4 · 4 unlinked`
     raised nothing. Correction 12 only reworded C1.

### Which kind `phrase` chose, where a slot's bank has both

Every slot whose bank holds an open question and a menu, across both runs. "1st" and "2nd" are
the chosen question's place among the slot's bank questions.

| Run | Slot | Bank, in order | Chosen | What the brief held |
| --- | --- | --- | --- | --- |
| This run, call 3 | makes | what (open), kind (menu) | menu, 2nd | nothing |
| | scope | not (open), near (menu) | open, 1st | nothing |
| | prior-art | start (menu), borrow (open) | menu, 1st | nothing |
| | problem | today (open), shape (menu) | open, 1st | nothing |
| This run, call 6 | rivals | differ (open), weight (menu) | open, 1st | the finding `competitive-1` |
| This run, call 7 | principles | wins (menu), away (open) | open, 2nd | "Delight over usefulness" |
| | constraints | never (open), runs (menu), limits (menu) | menu `runs`, 2nd | constraints empty; no-gos held three nevers |
| | decisions | fork (menu), beat (open) | menu, 1st | the fork rule asks for it |
| | taste | feel (menu), never (open) | open, 2nd | how it should feel |
| This run, call 8 | questions | unknown (menu), lean (open) | menu, 1st | nothing |
| Second redraft, call 2 | makes | | menu, 2nd | "the page", Partial |
| | scope | | menu, 2nd | nothing |
| | prior-art | | menu, 1st | nothing |
| Second redraft, call 3 | problem | | open, 1st | the problem, with no "today" |
| Second redraft, call 4 | principles | | menu, 1st | two values, no side picked |
| | constraints | | menu `limits`, 3rd | constraints empty; no-gos held three nevers |
| | decisions | | menu, 1st | the fork rule asks for it |
| | taste | | menu, 1st | nothing |
| Second redraft, call 5 | questions | | open `lean`, 2nd | a fork just left open, with no lean |

What the table shows, and doesn't:

- **"A menu every time" is wrong for both runs.** This run chose the open question five times in
  ten. The second redraft chose it for problem and for questions.
- **The second record overstates it.** Its item 1 says `phrase` "chose the menu every time a slot
  had both". That holds for the five slots it lists, and not for problem or questions in its own
  table.
- **"A menu when the brief says a lot" is wrong too.** Here principles and taste went to the open
  question when the brief already held what their menus ask.
- **What fits the rows where the brief held something:** `phrase` takes the bank question whose
  opening the brief doesn't already answer, and passes over one whose opening it holds. That's
  what its prompt tells it to do. Where the brief held nothing, the rows show no pattern.
- **Four slots went to a menu in both runs:** makes, prior-art, decisions and constraints.
  Constraints is the only one of them whose open question opens with something another slot has
  already been asked.

### What could be done, smallest first

**(a) The `phrase` prompt alone.** One rule beside the decisions rule: a question about
constraints asks which test would hold the lines the brief already holds, its no-gos and its
constraints, and where that test would live; it's open, and it recommends a likely test, or "a
person checks it in review".

- Touches `src/models/phrase.ts` (the prompt and the header comment),
  `src/models/__tests__/phrase.test.ts`, and the `models` row of `docs/architecture.md`.
- Risks: the schema can't enforce it, so it only raises the odds. It puts a second slot's name in
  the edge's prompt.
- It changes no scheduler code, but it steers one slot to one question, which is close to making
  that question mandatory. **The owner's call.**

**(b) The bank alone.** Rewrite `constraints-never` as one sentence that asks only for what's
missing, such as "Which test would hold each thing it must never do, and where would that test
live?", with a recommendation that names a test or says a person checks it.

- Touches `lenses/intent/questions.md` and `lenses/intent/SKILL.md`. The offline fake asks each
  slot the bank's first question (`test/helpers/fake-models.ts:72`), so tests that hold the
  constraints question's text change with it; `src/__tests__/lens.test.ts` names it.
- Risks: the new wording presumes there are no-gos. It still leaves the choice to `phrase`.
- An optional second half: tighten the constraints Clear line, so a constraint with neither a
  named test nor "a person checks it" is Partial. The draft would then carry it as an open
  Question. That also touches `lenses/intent/rubric.md`, and it changes what `interpret` marks
  Clear. At the lens's cap it means one more Question in the plan, not another round.
- The rewording needs nobody's leave. **The Clear line is the owner's call.**

**(c) The wiring names the bank question.** `flow` would hand `phrase` one bank question a slot:
the next in the bank's order that the slot hasn't had, counted from the follow-ups the brief
holds about it. This is the second record's item 1.

- Touches `src/flow.ts`, `src/models/phrase.ts` ("adapt the one given"), the `flow` and `models`
  rows of `docs/architecture.md`, `lenses/README.md` and the fake's comment.
- Risks: the bank's order becomes load-bearing. This run would have got `principles-wins` and
  `taste-feel` when the brief already held those halves, where `phrase`'s own choices,
  `principles-away` and `taste-never`, were the better ones. With six questions a lens, an intent
  slot's second bank question is still never reached. And it would not have linked C1 to C3
  unless (b) rewords the question.
- It needs no change to `src/scheduler.ts`, but it changes what a turn asks and makes the bank's
  first question the one asked. **The owner's call.**

**(d) A playback chunk for constraints nothing holds.** `draft`, the wiring module, would add one
chunk beside the two it makes now: it lists each Constraint with no `held-by:` and asks which a
test could hold, what the test would be called and where it would live. A reply is a correction,
so the path that exists, through `interpret` and the redraft, gives the item its pointer, marked
`(new)`. A blank reply passes it.

- Touches `src/draft.ts` and its tests, the `draft` row of `docs/architecture.md`, and
  `skills/storyboard/SKILL.md`, which names the chunks that can come last.
- Risks: it's a prompt and no gate, and it adds a chunk to every plan with constraints. It must
  not come back once it's passed. Not looked into: whether the list should come from the drafted
  items or from the check's counts, and whether Scenarios, `3 · 3 unlinked` here, should get the
  same.
- It isn't new: the sketch already says an unlinked count "becomes one playback chunk", and the
  first record and the second record's item 7 both asked for it. It changes no scheduler code
  and makes no question mandatory. It is new behaviour in the playback, so **the owner's call.**

### The one recommended

(b)'s rewording and (d) together, with (a) as an optional one-line companion, and (c) left for
the owner.

- (d) is the only one that doesn't rest on `phrase`'s choice, and the only one that reaches the
  constraints that come from no-gos, which were three of the four here.
- (b) removes the reason `phrase` passes the question over, for a few lines of lens content.
- (c) costs the most, and this run's evidence cuts against it.

One gap none of them closes on its own: no-gos land in Constraints but belong to the frame lens,
so no bank asks for their test. Only (d), or (b)'s wording about "each thing it must never do",
reaches them. And with no repo to read, the interview is the only source of a `held-by:`: the
sketch's resolved question gives the candidates to a repo reading, which a new project doesn't
have.

The question for the owner: should storyboard reword `constraints-never` and add a playback chunk
that asks what holds each unlinked constraint, leaving the scheduler and `phrase`'s choice of
question as they are, or do you want the wiring to name the bank question?

**2026-11-13.** The owner approved (b)'s rewording and (d), and both are built. (a), (c) and
(b)'s Clear line are not, and the scheduler is as it was.

## What's next

- **Another live run.** The fixes on this branch are prompt wording, and their tests pin the
  wording and what is sent, not what a model writes. Only a live run shows whether they hold.
- **Three proposals wait on the owner.** The interactive turn at the terminal, written up in
  [its spec](../specs/interactive_turn.md); asking intake again when an answer says nothing
  (miss 0); and the constraints question, in the section above.
- **2026-11-13: the constraints question is answered.** The owner approved (b)'s rewording and
  (d), and both are built, so two proposals wait. Only a live run shows whether they hold.
- **2026-11-13: the interactive turn is approved and built.** The owner took every lean of
  [its spec](../specs/interactive_turn.md): at a terminal `storyboard turn` asks, turn after turn,
  and builds the answers itself. One proposal waits, asking intake again when an answer says
  nothing. No live run has used the prompts yet.
- **2026-11-13: an answer that says nothing is refused.** The last of the three proposals is
  built (miss 0): an answer to a question with no letter or digit refuses the turn before it's
  logged, and the terminal's prompt asks again. It doesn't catch a placeholder with words in
  it, such as "A … for …". No proposal waits.
- **One of the sketch's open questions is in play.** With `rivals` in the Intent, a difference
  names the thing and carries no source, so until `research.md` exists (build step 4) only the
  log and `brief.md` trace it back to its finding. That runs into "How does an item drawn from a
  log keep its trace back to the entry without spending the plan's word budget?", which stays
  open.
- **Build step 2**, the academic lens and the `methods` slot, is next in
  [the spec's build order](../specs/research_lenses.md#build-order). Its slot is still planned
  to land in Ideas, which nothing has tested.
