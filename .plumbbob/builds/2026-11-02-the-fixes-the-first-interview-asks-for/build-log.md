<!--
build-log.md: your live ledger for execution. Append constantly; reorganize at
step boundaries. The antidote to "my plan got lost in the noise."

  Steps     : where you are. One step in flight at a time. CLI-maintained: `build`,
              `checkpoint`, and `revert` keep this mirror and the Current step line
              in sync with intent.md; you never hand-edit them.
  Park list : where ideas go so you do not chase them. CAPTURE, never act inline.
  Harvest   : the boundary ritual that keeps you on one branch.
  Log       : the build's history. `plumbbob checkpoint` appends a line per step as it
              lands; feeds the /plumbbob:finish report, which rides the branch into the PR.
-->

# Build log: The fixes the first interview asks for

**Current step:** none (at the boundary)
**Heavy check:** checkride (set a "check" key in .plumbbob/settings.json to override)

## Steps

*(Mirror of intent.md's Steps, with live status; CLI-maintained, not hand-edited.
`build`/`checkpoint`/`revert` re-render this from intent.md, and set the Current step
line above. Only ONE step is in flight; a step is done only after a checkpoint:
check green + checkpoint taken, via `/plumbbob:verify` or `/plumbbob:build`.)*

- ☑ 1. feat(scheduler): wait for the frame, ask every slot once, and lift the caps
- ☑ 2. feat(lenses): ask what the person makes and what the work isn't
- ☑ 3. feat(lenses): ask for testable constraints, concrete forks and ideas
- ☑ 4. feat(emit): write held-by, paths and Scenarios in keyframes' grammar
- ☑ 5. feat(draft): give a Question the lean of the question it answers
- ☑ 6. feat(draft): lift Scenarios from done, and land a named test as a (new) pointer
- ☑ 7. feat(cli): hand over keyframes' agent snippet on accept
- ☑ 8. chore(test): drop the stale key from the two test envs
- ☑ 9. docs(research): record the second keyframes redraft against the original

## Park list

> Mid-step, every new problem / idea / "ooh what if" lands HERE, untouched, and you
> go straight back to the step. Acting the instant an idea arrives is the disease.
> Capture is one line (`/plumbbob:park` composes it). Harvest happens only at the boundary.

- [x] plumbbob's stop record copies a stop's (#d14) link into the build log unaimed, which fails markdownlint MD051; step 9 re-aimed the one line at intent.md#d14 by hand

## Harvest  *(run `/plumbbob:harvest` at each step boundary, after green)*

Classify each parked item as exactly ONE. Naming it before acting is what keeps you
from sprawling across branches.

| Class            | Meaning                                   | Action                               |
| ---------------- | ----------------------------------------- | ------------------------------------ |
| **blocker**      | Plan was wrong/incomplete; can't proceed  | `/plumbbob:revert`, fold into intent |
| **tangent**      | A different path, not clearly better      | Defer or kill. Default here.         |
| **pivot signal** | Evidence the whole approach is wrong      | Stop. Replan deliberately.           |

> Reality check: almost everything that *feels* like a pivot is a tangent. Require a
> failed assumption, not a shinier idea, before you pivot.

Harvest results this boundary:

- 2026-11-03, at the step 9 boundary: 1 parked idea, classified.
- **tangent**: park 1 · plumbbob's stop record copies a stop's (#d14) link into the build log unaimed, which fails markdownlint MD051; step 9 re-aimed the one line at intent.md#d14 by hand → the bug is in plumbbob's stop record, not in storyboard's plan, and the one broken line is already fixed

## Log

*(The build's history, oldest first. `plumbbob checkpoint` appends an entry here
every time a step lands (via `/plumbbob:build` or `/plumbbob:verify`): the dated line,
and beneath it the pause as you approved it, so this fills in as you go, not at the
end, and an older step's detail is a scroll away. Add your own decision/event lines too: this is what
you point at to say "I did that: the LLM helped, but those were my calls."
`/plumbbob:finish` reads this for the report; `plumbbob finish` commits it with the build
folder, so it rides the branch into the PR.)*

- 2026-11-03 — plan committed · 165d3efb2

  **Recommendation**: Approve it. Every question is resolved on its lean and recorded as a Decision, the three repairs are written, the plan parses with no range warning and zero open questions, and the docs and links checks pass on it; the two cold-read notes are now inside steps 1 and 5 where the builder reads them.

  **1.** What the refine pass found, and where each finding went

  The attack pass read the Frame, the Decisions and the sketch against the scheduler, the two lenses, the draft prompt and wiring, the emitter, the flow, the CLI, the skill and the two test envs. It found four holes and three lines of drift. The holes went in as Q3 to Q6 and are resolved on their leans: a never-asked slot scores as Missing ([D17 (unasked-scores-missing)](intent.md#d17)), the wait holds until every frame slot has been asked about once ([D18 (whole-frame-first)](intent.md#d18)), a test named without a file stays in the text and unlinked ([D19 (name-without-file)](intent.md#d19)), and the four things are the record's measure with the shares carrying a caveat ([D20 (four-things-measure)](intent.md#d20)). The drift was repaired: D3's because now says what six covers, step 1's done-when has the scheduler test's helper recommend on the questions it logs so only intake's go uncounted, and step 5 keeps the new playback chunk out of the redraft's previous text and names it in the skill.

  **2.** What the plan still leaves to the live run

  The draft prompt's new lines, the lean named from an asked question, the Scenarios lifted from done, and the pointer built from a named test and file, are first drafts that no offline test can judge for wording; range 2's stop is the live redraft, and that is where they get tuned. The fork menu in the decisions bank leans on the phrase step naming a concrete fork from a thin brief, which the same run tests.

- 2026-11-03 — step 1 checkpointed · 7c380cd2a — feat(scheduler): wait for the frame, ask every slot once, and lift the caps (1 drift, 15m)
- 2026-11-03 — step 2 checkpointed · 46355a5d6 — feat(lenses): ask what the person makes and what the work isn't (1 drift, <1m)
- 2026-11-03 — step 3 checkpointed · 7c18173d0 — feat(lenses): ask for testable constraints, concrete forks and ideas (1m)
- 2026-11-03 — range 1 of 3's stop recorded — review the round order the scheduler's tests pin (the frame's follow-ups first, every slot once, six a lens) and the lenses' new questions and rubric lines, since their wording is what the person is asked, before the draft prompt and the live run lean on them

  **Summary**: The interview now asks in the order the first live run wanted and reaches what it missed. The scheduler holds the intent lens until every frame slot has been asked about once and the frame's impact-3 slots are Clear, or the frame is at its cap; a slot nobody has asked about scores as Missing and is asked before any slot is asked twice; the caps are four a round and six a lens with intake's three uncounted, and the caps and the Clear threshold travel together as a Pacing the flow names in one place. The frame lens gains makes (what someone writes, reads or hands over) and scope (what it isn't) at impact 2, prior-art rises to 2, and the Intent names both only when the person said. The intent lens asks what the work must never write, reach or depend on and which test would hold it and where, names a fork with both sides instead of asking what was decided and follows up with what the side beat, keeps one open question for ideas, and its rubric refuses a constraint nobody could check, a Question that restates a slot's prompt, and a lean the question's answer didn't give.

  1. Steps 1 and 2 reached past their seams into the tests that pinned the old round order
  2. The round order the tests pin: intake, the frame's follow-ups, then the intent lens's two rounds
  3. The frame's new questions, and what each recommends
  4. The intent lens's new questions: the testable constraint, the fork and what it beat, and ideas
  5. The rubric lines that hold the draft back

  **Readout**:

  ```text
  steps        3 of 3 landed
               - 1 7c380cd · 2 46355a5 · 3 7c18173
  check        green: 10 of 10 checks, 3 landings
  done-when    met
  decisions    honored:
               - D1 (frame-first)
               - D2 (every-slot-once)
               - D3 (six-a-lens)
               - D4 (makes-and-scope)
               - D5 (testable-constraints)
               - D6 (concrete-forks)
               - D7 (prompts-held-back)
               - D15 (clear-threshold)
               - D17 (unasked-scores-missing)
               - D18 (whole-frame-first)
               - D19 (name-without-file)
  constraints  7 of 7 honored
  seam         strayed: 4 paths outside 2 steps' seams
               - step 1: src/__tests__/draft.test.ts and 2 others
               - step 2: test/integration/asking.test.ts
  diff         +650 -261 across 21 files
               - docs/architecture.md +1 -1
               - lenses/README.md +1 -1
               - lenses/frame/SKILL.md +22 -10
               - lenses/frame/questions.md +31 -0
               - lenses/frame/rubric.md +4 -1
               - lenses/intent/SKILL.md +13 -10
               - lenses/intent/questions.md +24 -11
               - and 14 more
  spent        20 min · green first run at every landing · 2 drift warnings
  ```

  **Verdict**: ◐ A hair off (seam strayed)

  **Recommendation**: Approve the order and the wording as they stand, and type `/plumbbob:run` for range 2. The order is what D1, D2 and D3 asked for and every test that walks a session pins it the same way; the two wordings worth a second look are the fork menu's default, which recommends leaving the fork open rather than a side, and the constraints question's long recommendation, which the phrase step adapts to the brief, and both are cheaper to change here than after the live run.

  **1.** Steps 1 and 2 reached past their seams into the tests that pinned the old round order

  Step 1's seam named the scheduler, the turn, the flow, the e2e test and the architecture row, but
  the asking and drafting integration tests and the draft unit test pinned the order the live run
  had, the intent lens's full round first and the frame's last slot in round three, or the old call
  shape, and `pnpm check` can't pass with them as they were. They now pin the new order: intake, the
  frame's round about the slots intake never reaches, then the intent lens's two rounds. Step 2
  added makes and scope to the frame, so the asking test's round after intake went from prior-art
  alone to the three slots intake never asks about, in slot order. Both checkpoints carry the
  strays and say why; nothing else moved outside a seam, and step 3 stayed inside its own.

  **2.** The round order the tests pin: intake, the frame's follow-ups, then the intent lens's two rounds

  With the real lenses and every answer Clear, the scheduler's whole-session test and the e2e both
  walk: intake's three questions; a frame round about makes, scope and prior-art, the slots intake
  never asks about, with any impact-3 slot intake left Partial beside them; a frame slot left
  Partial after that asked again before the intent lens; then the intent lens's full round,
  principles and decisions first, then constraints and taste; then questions and ideas; then the
  draft. When nothing is ever answered, the frame is asked to its six and its wait ends at the cap,
  so the intent lens is never held hostage. The threshold is an argument beside the caps, pinned at
  Clear by the turn's test and droppable to Partial in the flow, where a comment names the knob.

  **3.** The frame's new questions, and what each recommends

  makes-what asks, apart from what the tool does, what someone writes, reads or hands over when
  they use it, and recommends "nothing of their own: they run it, and the work is in what it does";
  makes-kind narrows to a menu, a file they write, something they read, something they hand over,
  or nothing, recommending the file. scope-not asks for the nearest thing someone might mistake it
  for and how it isn't that, recommending "nothing close enough"; scope-near offers a tool that
  does the whole job, a guide, a record or a check, recommending the tool. The Clear lines tell an
  "it helps with X" from a thing made, and a no-go from a scope. The frame's SKILL.md and the README
  now describe the six follow-ups with intake's uncounted, where they said five with two left.

  **4.** The intent lens's new questions: the testable constraint, the fork and what it beat, and ideas

  constraints-never is open and asks what the work must never write, reach or depend on, and for
  each which test would hold the line and where that test would live, so a name without a file is
  the person's omission and not the model's invention. decisions-fork is a menu whose bank text is
  one place or one for each part, with a third option to leave it open, which it recommends; the
  phrase prompt is told to rewrite it as a concrete fork from what the brief holds, offer the sides,
  and recommend the side the brief leans to, and its stub test shows the prompt carries the brief's
  decisions. decisions-beat asks what the side taken beat and why. decisions-made and decisions-why
  are gone. ideas-later now asks for as many as come to mind.

  **5.** The rubric lines that hold the draft back

  The intent rubric says a constraint is one line a test or a person could check, naming the test
  when the person did, and that a no-go nobody could check becomes a Question asking how it would
  be checked. Its defaults to steer away from gain three: a constraint nobody could check, a
  Question that restates a slot's own prompt, and a lean the question's answer didn't give. The
  frame rubric names what someone makes and what it isn't, each only when the person said. These
  lines are what step 5's draft prompt and the live run lean on, so their wording is what this stop
  is for.

- 2026-11-03 — step 4 checkpointed · fb263ecb4 — feat(emit): write held-by, paths and Scenarios in keyframes' grammar (1 drift, 4m)
- 2026-11-03 — step 5 checkpointed · 8799b8844 — feat(draft): give a Question the lean of the question it answers (1 drift, 3m)
- 2026-11-03 — step 6 checkpointed · 2cbfc8761 — feat(draft): lift Scenarios from done, and land a named test as a (new) pointer (2m)
- 2026-11-03 — step 7 checkpointed · 4a03b931b — feat(cli): hand over keyframes' agent snippet on accept (2m)
- 2026-11-03 — step 8 checkpointed · dd88ae1d4 — chore(test): drop the stale key from the two test envs (<1m)
- 2026-11-03 — range 2 of 3's stop recorded — the second live redraft, which only you can run: log in to Claude, wake the mini, export the three settings, make the fresh scratch folder and answer as keyframes' owner from memory ([D14 (second-redraft)](intent.md#d14))

  **Summary**: The draft half of the interview now writes what the first live run had nowhere to put. The emitter writes all nine sections in keyframes' order, a `held-by:` line of pointers on a Constraint or a Scenario and a `paths:` line on a Map part, and the real `keyframes check --strict` passes a plan holding `(new)` pointers with its constraints counted planned. A Question's lean is now the recommendation of the asked question the model names, word for word, or none; the model is offered only the open slots a question asked about, and the rest are named in a last chunk, "What the interview didn't reach". The draft prompt lifts Scenarios from the done slot and lands a named test and file as a pointer the wiring marks `(new)`, while a test named without a file stays in the text. Accept prints keyframes' agent snippet after the plan's path, and `--json` carries it as `snippet`. The two test envs dropped the stale key.

  1. Steps 4 and 5 reached past their seams, each for a reason the step made
  2. `review` takes no `(new)`, though step 4's done-when listed every pointer form with or without it
  3. The model must now name a question by its id, and a wrong id fails the draft
  4. An early "done" now shows what the interview skipped
  5. The draft prompt's new lines are first drafts, as range 2's note expected

  **Readout**:

  ```text
  steps        5 of 5 landed
               - 4 fb263ec · 5 8799b88 · 6 2cbfc87 · 7 4a03b93 · 8 dd88ae1
  check        green: 10 of 10 checks, 5 landings
  done-when    met
  decisions    honored:
               - D8 (lean-from-question)
               - D9 (unasked-stays-open)
               - D10 (pointers-new)
               - D11 (scenarios-lifted)
               - D12 (snippet-on-accept)
               - D13 (stale-key)
               - D16 (snippet-import)
               - D19 (name-without-file)
  constraints  7 of 7 honored
  seam         strayed: 5 paths outside 2 steps' seams
               - step 4: src/emit/wrap.ts
               - step 5: src/__tests__/scheduler.test.ts and 3 others
  diff         +923 -165 across 22 files
               - README.md +3 -1
               - docs/architecture.md +8 -8
               - skills/storyboard/SKILL.md +9 -5
               - src/__tests__/draft.test.ts +141 -18
               - src/__tests__/keyframes.test.ts +9 -1
               - src/__tests__/scheduler.test.ts +10 -14
               - src/__tests__/turn.test.ts +1 -1
               - and 15 more
  spent        16 min · green first run at every landing · 2 drift warnings
  ```

  **Verdict**: ◐ A hair off (seam strayed)

  **Recommendation**: Run the second live redraft now, as D14 (second-redraft) sets it, then type `/plumbbob:run` for range 3. The linked `storyboard` runs `dist/`, so rebuild it first, then make the fresh folder and set the three settings:

  ```sh
  pnpm build
  mkdir -p ~/Projects/storyboard/scratch/keyframes-second
  export STORYBOARD_LOCAL_MODEL=qwen3.8:27b-32k
  export OLLAMA_HOST=mini.local
  export STORYBOARD_FRONTIER_MODEL=opus
  ```

  In that folder, with `claude` logged in and the mini awake, start Claude Code with this repo's plugin and type `/storyboard:storyboard`, answering as keyframes' owner from memory and never in the first run's folder. Watch for a draft turn that fails on a misnamed `from`, and for the frame over-asking, which D15 (clear-threshold) lets the flow ease to Partial.

  **1.** Steps 4 and 5 reached past their seams, each for a reason the step made

  Step 4 exported `WIDTH` from `src/emit/wrap.ts`, one word, so the emitter's list wrapping uses the same 100 columns as the rest of the file. Step 5 replaced the scheduler's open-slot `recommended` (the "latest default" D8 supersedes) with the questions asked about each slot, which broke the two tests that pinned the old field: `src/__tests__/scheduler.test.ts` and `src/__tests__/turn.test.ts` now pin the asked questions instead. The same step's new last chunk moved the check's chunk off the end, so `test/integration/drafting.test.ts` now finds it by heading and pins the order, and the emitter's comment on `lean` now says where a lean comes from. Steps 6, 7 and 8 stayed inside their seams.

  **2.** `review` takes no `(new)`, though step 4's done-when listed every pointer form with or without it

  keyframes' parser reads `review (new)` as a bad pointer ("can't be planned, since review always resolves"), so under C11 (grammar-is-keyframes) only a file pointer carries the marker, and the type has no `planned` on `review`. The emitter also refuses more than the done-when named, each a path keyframes would read as something else: a backslash, a comma, a line break, a `#` or a trailing `/` in a pointer's path, and quoted text that's blank or breaks across lines. A list wraps only between its entries, since keyframes reads each line's pointers apart, and the integration test proves a wrapped list of quoted names with quotes, commas and a backslash reads back as written.

  **3.** The model must now name a question by its id, and a wrong id fails the draft

  The schema refuses a `from` that wasn't asked about its slot. The model call gets one schema repair, so a model that keeps naming a question about another slot turns into a turn that can't go on, rather than a wrong lean. The offline tests can't say how often that happens; the live run will.

  **4.** An early "done" now shows what the interview skipped

  When the person says done right after intake, the new chunk lists every slot no question reached: the drafting integration test shows nine of them, from what someone makes to ideas. That's D9 working, and in the live run it's where the owner can add what the interview never asked, or pass.

  **5.** The draft prompt's new lines are first drafts, as range 2's note expected

  The lean named from an asked question, the Scenarios lifted from "someone does X, and Y holds", and the pointer built from a named test and file are tested for their wiring and schema, never their wording. The snippet is imported from keyframes' `dist/`, which the package reaches but doesn't promise; step 9's record is where D16 asks to note that keyframes should export it from its index.

- 2026-11-03 — step 9 checkpointed · 5b5b980c2 — docs(research): record the second keyframes redraft against the original (20m)

  **Summary**: `docs/research/keyframes-second-redraft.md` records the second live run against keyframes' hand-written plan, and the fixes meet three of the four things the first run missed. Prior art and ideas were asked, the frame's six follow-ups came before the intent lens, and every lean answers its question. The testable constraint was missed because its question was never asked: the phrase step adapted the `constraints-limits` menu over the new open `constraints-never`, and the owner took its "none beyond the no-gos". The draft has 9 of the 37 hand-written items, 2 of them strictly. On the first record's 32 that's 5, down from 10. The record draws no verdict from that, per D20 (four-things-measure). The README now names two live runs, and the sketch marks the "Next" item done.

  1. Three of the four things are met, and the missed one was never asked
  2. The calls that depend on how they're read: D9, P6, the drift sentence and the three Scenarios
  3. Every answer after intake was the recommendation, and intake was the first run's word for word
  4. The shares are counted two ways, because the hand-written plan grew
  5. The build log's range 2 stop line needed its link fixed, outside the seam

  **Readout**:

  ```text
  check        green: 10 of 10 checks
  done-when    met
  decisions    honored:
               - D14 (second-redraft)
               - D16 (snippet-import)
               - D20 (four-things-measure)
  constraints  7 of 7 honored
  seam         held: 3 of 3 declared, no strays
  diff         +299 -6 across 3 files
               - README.md +5 -3
               - docs/research/keyframes-second-redraft.md +288 -0
               - docs/specs/initial_sketch.md +6 -3
  spent        20 min · 2 turns · 4s gate · green first run
  ```

  **Verdict**: ● Plumb

  **Recommendation**: Approve the matched, partly, missed and added calls and the three-of-four verdict, and say at the pause if D9 should read missed rather than partly. D9 is the only call that changes a count. The verdict stands on the round order and the leans in the log, whichever way D9 is read.

  **1.** Three of the four things are met, and the missed one was never asked

  Round 2 asked makes, scope, prior-art and appetite, and round 3 asked problem and audience: that's the frame's cap of six, and the intent lens's first round came at round 4. Ideas was asked in round 5 with `ideas-later`. Only one Question carries a lean, Q1, and it answers Q1. The first draft put wrong leans on three Questions, and two of those come back here without one: Q2 (what-gives-first), which last time leaned "A few weekends", and Q6 (never-feel-like), which leaned "Quiet". The constraint failed earlier than the emitter or the draft prompt: no question asked for a test. So steps 4 and 6's pointer path is tested offline but still hasn't run live. The record's first suggestion follows from that. Let the wiring pick each slot's bank question, broad first, instead of letting the phrase model choose. It chose the menu over the open question for every slot that had both, so `makes-what`, `scope-not` and `constraints-never` never reached the person.

  **2.** The calls that depend on how they're read: D9, P6, the drift sentence and the three Scenarios

  D9 (log-apart) is marked partly. Q1 asks D9's own fork, where recorded changes live, but its lean keeps them in the page, the other side from D9. Missed would be just as defensible. It would take the shares to 8 of 37 and 4 of 32 and change none of the four things. P6 (constrain-not-block) is marked matched by P3 (flag-over-block), and the Intent's drift sentence is marked matched too. Both are confounded. keyframes took each of them from the first draft, and in the second run each came back as a recommended answer the owner took. The three Scenarios are each marked partly. S2 is the weakest: "a changed decision is recorded" against "a second person supersedes a decision and the check passes".

  **3.** Every answer after intake was the recommendation, and intake was the first run's word for word

  All three intake answers match the first run's, character for character. That makes intake a controlled input, so the two runs differ only in what was asked after it. All twelve answers after intake match the question's recommended answer word for word, including the three open questions. The first run's figure was four of seven. Two things the log can't tell, and only you know them. First, whether the three open answers were typed out or given as a short confirming word that the front end filled in with the recommendation. The skill says to send a bare "yes" exactly as it was said. Second, the setup line: the log records no models, so the record gives D14 (second-redraft)'s setup, `opus` on `claude-cli` with the mini's local model for intake, as the plan set it.

  **4.** The shares are counted two ways, because the hand-written plan grew

  keyframes' plan at `3fd1ae3` has 37 items. That's the first record's 32, plus P6 and I8, which were added after the first run, plus S1 to S3, which the first record left out because its draft couldn't have Scenarios. The record gives 9 of 37, and 5 of 32 like for like against the first's 10 of 32. The keep share is 14 of 14, the items the playback passed. The record gives it beside the first's 26 of 26 without saying whether you keep these as a consideration the way the first draft's were kept. Say so at the pause if they go further than that.

  **5.** The build log's range 2 stop line needed its link fixed, outside the seam

  `plumbbob check` failed on markdownlint MD051 in the build log, not in the record. The range 2 stop line that plumbbob recorded copies `[D14 (second-redraft)](#d14)` from `intent.md`, and that anchor doesn't exist in the build log. I pointed that one line at `intent.md#d14`, and the full check went green. The plumbbob bug is parked as P1, because the next stop record would write the same unaimed link again.
