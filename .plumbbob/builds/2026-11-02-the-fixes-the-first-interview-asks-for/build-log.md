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

**Current step:** 3 — feat(lenses): ask for testable constraints, concrete forks and ideas
**Heavy check:** checkride (set a "check" key in .plumbbob/settings.json to override)

## Steps

*(Mirror of intent.md's Steps, with live status; CLI-maintained, not hand-edited.
`build`/`checkpoint`/`revert` re-render this from intent.md, and set the Current step
line above. Only ONE step is in flight; a step is done only after a checkpoint:
check green + checkpoint taken, via `/plumbbob:verify` or `/plumbbob:build`.)*

- ☑ 1. feat(scheduler): wait for the frame, ask every slot once, and lift the caps
- ☑ 2. feat(lenses): ask what the person makes and what the work isn't
- ☐ 3. feat(lenses): ask for testable constraints, concrete forks and ideas
- ☐ 4. feat(emit): write held-by, paths and Scenarios in keyframes' grammar
- ☐ 5. feat(draft): give a Question the lean of the question it answers
- ☐ 6. feat(draft): lift Scenarios from done, and land a named test as a (new) pointer
- ☐ 7. feat(cli): hand over keyframes' agent snippet on accept
- ☐ 8. chore(test): drop the stale key from the two test envs
- ☐ 9. docs(research): record the second keyframes redraft against the original

## Park list

> Mid-step, every new problem / idea / "ooh what if" lands HERE, untouched, and you
> go straight back to the step. Acting the instant an idea arrives is the disease.
> Capture is one line (`/plumbbob:park` composes it). Harvest happens only at the boundary.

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

- (none yet)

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
