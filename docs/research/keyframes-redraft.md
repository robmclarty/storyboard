# The keyframes redraft against the original

The first live interview, run on 2026-11-02 for step 13 of
`.plumbbob/builds/2026-10-28-the-core-and-the-first-interview/`. Rob answered as keyframes'
owner, from memory, and storyboard never read keyframes' repo
([D15 (redraft-keyframes)](../../.plumbbob/builds/2026-10-28-the-core-and-the-first-interview/intent.md#d15)).
The session ran in `~/Projects/storyboard/scratch/keyframes/`, outside every repo, on the
default `claude-cli` provider with `opus`, and `qwen3.8:27b-32k` on the mini for intake. The
accepted draft passes `keyframes check --strict` with no findings, at 899 of 2,000 words.

This page sets that draft beside keyframes' hand-written `keyframes.md` (at
`~/Projects/keyframes/code/keyframes/keyframes.md`), section by section, for the Intent and the
P, C, D, T, Q and I items. Map and Scenarios are left out, since this goal's draft has neither
([D5 (intent-sections)](../../.plumbbob/builds/2026-10-28-the-core-and-the-first-interview/intent.md#d5)).

## What the interview asked

Nineteen `storyboard turn` calls: four rounds of questions, one draft, a playback with three
corrections, one redraft, a second playback with none, and accept. Intake classified the work as
a medium product.

| Round | Call | Lens | Questions | Kind |
| --- | --- | --- | --- | --- |
| 1 | 1 | frame | What is it, and who's it for? · What would make it a success, and how much time is it worth? · What must it never do? | intake, open |
| 2 | 2 | intent | What have you already decided about how the product lint works, such as AGENTS.md over MCP, ACP or A2A, and what did you pick each choice over? | open |
| | | | Where must the product-lint checks run? | menu of four |
| | | | How should it feel when a product-lint check flags drift from the team's intent? | menu of four |
| | | | What's the biggest thing you don't know yet about the product lint? | menu of four |
| 3 | 3 | frame | How much time is a first working product lint worth before you'd stop and rethink it? | menu of four |
| | | | When an agent's code drifts from the team's intent today, how does your team catch it, and what does that cost them? | open |
| 4 | 4 | intent | When two good things pull against each other in the product lint, which one usually wins? | menu of four |

After round 4 both lenses had asked five questions, their cap
([C9 (caps)](../../.plumbbob/builds/2026-10-28-the-core-and-the-first-interview/intent.md#c9)),
so call 5 drafted. Three slots were still Partial (no-gos, constraints, questions), prior art was
Partial and never asked, and ideas was Missing and never asked. The first playback came in five
chunks. The owner corrected three of them:

- **Constraints:** "don't make it worse" and "never waste resources" are vague and can't be
  checked.
- **Taste:** "not 'quiet' but 'unopinionated'".
- **Questions:** the owner answered all ten open Questions in one reply.

The redraft came back in eight chunks, all passed, and the owner accepted it at call 19.

## The two plans, item by item

Each hand-written item is marked against the draft:

- **matched** means the draft says the same thing;
- **partly** means the same direction, in a narrower or different scope or section;
- **missed** means the draft has nothing like it.

A draft item with no hand-written counterpart is **added**.

### Intent

| Hand-written | Draft | Call |
| --- | --- | --- |
| One short markdown file where people write down a project's intent, so others, human or agent, can work from it and refine it | A product lint that checks the team's understanding of intent against what's built; "everyone sees the same keyframes and iterates on them" | partly: the shared page is there, the one short file isn't, and the lint leads |
| For solo builders and small teams who work alongside coding agents | Developers, product owners, anyone touching the codebase and their agents; also PMs, designers, a RAG source for CS and the C-suite | partly: teams with agents match, solo builders are gone, and the readers are wider |
| Good looks like: a newcomer explains the project back after ten minutes; an agent cites the items it relied on and stops before crossing a constraint | Done: the same checks for many people and agents; drift recorded as a decision or a change in intent; an A/B run where the agent with keyframes takes a non-obvious decision closer to the intent | partly: the agent following the intent matches; the ten-minute read and citing items are missed |
| Not a spec for every feature, a code generator, a project tracker or a judge of prose | Nothing | missed |

### Principles

| Hand-written | Draft | Call |
| --- | --- | --- |
| P1 (people-own-it): people decide, agents propose, a person accepts | | missed |
| P2 (expression-first): writing wins over checking | C1 (never-prevent-creativity) | partly: the same value, as a Constraint |
| P3 (same-answer-everywhere) | | missed |
| P4 (narrow-words): the report claims only what it checked | | missed |
| P5 (easy-to-get-right): one usual form, variants with a note, only the unclear is an error | P4 (constrain-over-block): it should be easy to satisfy intent | partly: easy to satisfy, aimed at agents rather than writers |

### Constraints

| Hand-written | Draft | Call |
| --- | --- | --- |
| C1 (read-only-check): no writes, no network, no process | | missed |
| C2 (byte-identical) | | missed |
| C3 (no-runtime-deps) | | missed |
| C4 (fresh-template): exactly one finding on a fresh template | | missed |
| C5 (stands-alone): no rule names a language, toolchain or product | | missed (D1 (standalone-cli) is tool-neutral in spirit, about checkride alone) |

### Decisions

| Hand-written | Draft | Call |
| --- | --- | --- |
| D1 (one-file), superseded by D8 | | missed, as it should be: the draft leans the way D8 went |
| D2 (bracket-citations) | | missed |
| D3 (file-pointers) | | missed |
| D4 (no-config) | | missed |
| D5 (counts-not-nags) | | missed (T4 (like-spock) brushes it) |
| D6 (map-is-a-picture) | | missed |
| D7 (section-names) | | missed |
| D8 (grow-by-scope): split by scope, a plan per part | Q4 (keyframes-storage): lean short files in folders, loaded on demand | matched, but as an open Question |
| D9 (log-apart): history lives outside the plan | Intent: drift is recorded "as a decision or a change in intent" | partly: changes are recorded, but not apart from the plan |

### Taste

| Hand-written | Draft | Call |
| --- | --- | --- |
| T1 (fixable-messages): what's wrong and how to fix it | T2 (facts-and-optimal-solution) | partly |
| T2 (quiet-when-fine): a clean report is short | T3 (concise-voice), T4 (like-spock) | matched: the owner turned down the word "quiet" but kept the meaning |
| T3 (warm-template): reads like a note from a teammate | | missed (T1 (unopinionated) and T4 lean the other way, for the tool's voice) |

### Questions

| Hand-written | Draft | Call |
| --- | --- | --- |
| Q1 (section-names), resolved by D7 | | missed |
| Q2 (unlinked-warns) | | missed |
| Q3 (map-vs-code): check the Map against the code next? | Q1 (agents-judge-intent) | partly: both ask whether the plan can be checked against the code |

### Ideas

| Hand-written | Draft | Call |
| --- | --- | --- |
| I1 (formatter) | | missed |
| I2 (scoped-slice): give an agent only the part of the plan it needs | Q4 (keyframes-storage) | matched, as an open Question |
| I3 (code-citations) | | missed |
| I4 (skill-form): the snippet in AGENTS.md, a guide as a skill | Q3 (agent-interface): lean at least something in AGENTS.md | partly |
| I5 (scoped-plans), resolved by D8 | Q4 (keyframes-storage) | partly |
| I6 (drafting-interview) | | missed, though storyboard is that idea |
| I7 (brownfield-split) | | missed |

### What the draft added

Eighteen of the draft's 26 items have no hand-written counterpart. The owner accepted all of them
in the playback, and at step 13's pause kept all of them as a consideration, not yet the plan.
The whole draft is in `~/Projects/keyframes/docs/storyboard-redraft.md`, outside keyframes'
repo, until the owner decides what goes into keyframes' `keyframes.md`.

| Draft item | What it says | Keeps |
| --- | --- | --- |
| P1 (save-resources) | Save resources by working from a common guide-rail | kept, as a consideration |
| P2 (focus-on-common-vision) | Help the team focus on the agreed vision | kept, as a consideration |
| P3 (simple-over-complete) | Simple over complete | kept, as a consideration |
| C2 (intent-changes-first) | If the intent changed, the keyframes reflect that first | kept, as a consideration |
| C3 (no-redoing-obvious) | Never burn tokens redoing something obvious | kept, as a consideration |
| C4 (never-block-progress) | Never so strict an agent can't satisfy it | kept, as a consideration |
| C5 (stop-after-five-revisions) | After five failed revisions, a way to stop and adjust | kept, as a consideration |
| C6 (runs-locally) | Checks run on each person's machine | kept, as a consideration |
| C7 (runs-on-shared-server) | Checks also run in CI | kept, as a consideration |
| D1 (standalone-cli) | A standalone CLI; checkride isn't a dependency | kept, as a consideration |
| T1 (unopinionated) | Doesn't just tell the user what they want to hear | kept, as a consideration |
| Q2 (what-counts-as-waste) | What's a resource, and what's waste? | kept, as a consideration |
| Q5 (verifiable-no-gos) | How would someone check each no-go? | kept, as a consideration |
| Q6 (starting-point) | What does it start from or learn from? | kept, as a consideration |
| Q7 (other-hard-limits) | Is CI a hard limit, and what else is? | kept, as a consideration |
| Q8 (other-unsettled) | Is anything else unsettled? | kept, as a consideration |
| Q9 (later-ideas) | What might come later? | kept, as a consideration |
| I1 (checkride-intent-check) | Expose it in checkride as an "intent" check | kept, as a consideration |

## The two shares

- **Of the hand-written items, how many the draft also has:** 10 of 32 (31%), counting partly as
  had: 3 matched (D8, T2, I2) and 7 partly (P2, P5, D9, T1, Q3, I4, I5). Strictly matched, 3 of
  32 (9%). By section: principles 2 of 5, constraints 0 of 5, decisions 2 of 9, taste 2 of 3,
  questions 1 of 3, ideas 3 of 7. The Intent's four parts match in part three times and miss
  once.
- **Of the draft's items, how many the owner keeps:** 26 of 26 (100%), as a consideration rather
  than the plan. That's 8 with a hand-written counterpart (P4, C1, T2, T3, T4, Q1, Q3, Q4) and the
  18 added above. The playback kept all 26 after three corrections, and the owner kept them all
  again at step 13's pause.

Some of the misses are the owner's memory, not the interview: the hand-written plan describes a
format and its checker as built, and the owner, answering from memory, described where the tool
is going (a product lint that checkride runs). The interview followed the owner's framing, as it
should. The section below is about what it could have asked to reach the rest.

## What the misses suggest for the lenses

1. **The caps starved both lenses.** Intake's three questions took most of the frame's five
   ([D17 (intake-counts)](../../.plumbbob/builds/2026-10-28-the-core-and-the-first-interview/intent.md#d17)),
   and the intent lens had five questions for six slots. It drafted with prior art and ideas never
   asked, and the playback became the asking channel: the owner's reply to the Questions chunk
   answered ten questions at once. Raise both caps, or don't count intake against the frame's,
   as D17 allows.
2. **Constraints need a question about testable invariants.** The slot asks "where it runs, what
   it depends on, what it costs and what it may touch", but the phrased question narrowed to
   where it runs, with four places as options. All five hand-written constraints are properties a
   test can hold: no writes or network, byte-identical output, no dependencies, the fresh
   template, no named tools. A bank question like "what must it never write, reach or depend on,
   and how would a test show it?" would reach them. The owner's own correction asked for the
   same: a constraint must be something that can be tested.
3. **The rubric should refuse unverifiable no-gos.** The first draft turned "it shouldn't make
   that vision worse" and "wasting resources" into constraints as said. The owner corrected both
   as vague. The intent rubric's defaults to steer away from should name constraints with no way
   to check them, and the draft should turn one into a Question asking how it would be checked,
   as the redraft did with Q2 and Q5.
4. **Decisions need concrete forks, not "what have you decided?"** The open question got "nothing
   settled", and the hand-written plan has nine decisions, every one a fork in the file's format:
   one file or many, how items cite each other, pointer kinds, config, what warns. For a product
   whose output people write, the decisions bank should name the forks that output faces and
   offer both sides as options.
5. **The frame lens should ask what the person makes, apart from what the tool does.** Every
   frame question followed intake's "product lint" framing, and the hand-written Intent leads
   with the file people write. A question like "what does someone write, read or hand over when
   they use it?" would have reached it, and the ten-minute read with it.
6. **"What it isn't" is a separate slot from "what it must never do".** The no-gos question drew
   behaviours. The hand-written "Not: a spec, a code generator, a project tracker or a judge of
   prose" is a scope, and nothing asked for one.
7. **Ideas should get one cheap open question before drafting.** It was never asked. The draft's
   one idea came from an aside in a taste answer, against seven in the original.
8. **A Question's Lean must answer that question.**
   [D18 (open-becomes-question)](../../.plumbbob/builds/2026-10-28-the-core-and-the-first-interview/intent.md#d18)
   puts each open slot's latest recommended default beside its Question, and the defaults landed
   on the wrong questions:
   - "Lean: A few weekends" on "what gives first";
   - "Lean: Quiet: it stays out of the way" on "what should it never feel like", after the owner
     had turned down "quiet";
   - "Lean: On each person's own machine" on a question about other hard limits.

   That belongs to the draft prompt rather than a lens: it should give a lean only when the lean
   answers its question.
9. **Generic catch-all questions pad the list.** Q6 (starting-point), Q8 (other-unsettled) and
   Q9 (later-ideas) are the slots' own prompts, not open questions the owner holds. The intent
   rubric should name them among the defaults to steer away from, or the draft should hold them
   back from the Questions when the slot was never asked.

## What else the redraft and the build log suggest

Added 2026-11-02, after the owner kept the nine above and set storyboard's
[two starting points](../specs/initial_sketch.md#two-starting-points). These came from setting
the draft beside the repo rather than beside the hand-written plan, and from the build log's own
open follow-ups.

1. **Map and Scenarios are derived, not asked.** The draft has neither, as D5 intends, and the
   reason is structural: they live in the artifact, not in the owner's head. The Map comes from
   the tree, at most seven parts with `paths:` that exist, or three to five concepts with no
   paths for a new project. Scenarios are already in the frame's "done looks like" answers: the
   redraft's Intent holds two verbatim, the paired agent run and "when something unintended gets
   through, it's recorded". The draft step lifts them, and the behavior lens asks only about
   what's empty after that.
2. **`check --json` is the gap detector.** On the draft it reports `constraints 7 · 7 unlinked`.
   That's one playback chunk, "none of these can be checked yet; which could a test hold, and
   what would it be called?", not a round of questions. For an existing project, a
   `broken-pointer` on a pointer the reader proposed means the claim was wrong, and the pointer
   goes.
3. **For an existing project, the artifact gives the what and the owner the why.** Every
   hand-written constraint is held by a rule id or a test name. The reader proposes "C1
   read-only-check, held by `rules/no-network.yml`", and the interview asks only for the
   `because:`. The emitter and the draft prompt know nothing of `held-by:`, `paths:` or `(new)`
   today, so this is emitter work before it's lens work.
4. **Accept should hand over the agent snippet.** `storyboard turn --accept` writes `keyframes.md`
   and nothing else, and `src/` and `skills/` never mention the snippet or `AGENTS.md`. For a new
   project the plan is meant to harness the agents from the first commit, and keyframes' `init`
   prints the snippet for exactly this. Accept should print it too, or say where it is.
5. **The scheduler's order starved the frame, and D13 names the fix.** The step-14 review
   predicted it: a Partial frame slot scores half, so the intent lens's full round comes first
   and the frame's follow-ups wait. In the live run they came in round 3, and prior art was never
   asked. D13's cheap next step is a prerequisite: the intent lens waits until the frame's
   impact-3 slots are at least Partial. That's a scheduler change, not a lens edit, and it goes
   with raising the caps (the first of the nine above).
6. **A lean comes from the question it answers.** The eighth note's wrong leans come from D18's "latest
   default": the recommended answer of the last question asked about the slot, attached to a
   Question whose text the draft wrote afresh. The draft prompt should write each open Question
   and its lean together, and give no lean when none of the slot's questions asked that.
7. **The existing-project test has a dependency outside this repo.** The sketch scores build
   order step 3 on plumbbob against Rob's hand-written root plan, and C7 keeps storyboard out of
   the pilot repos. The pilot playbook has Rob write that plan by hand first, and plumbbob's
   `docs/keyframes-split-trial.md` runs the blind draft from a worktree into a folder outside the
   repo. Until the hand-written plan exists, step 3 can be built but not scored.
