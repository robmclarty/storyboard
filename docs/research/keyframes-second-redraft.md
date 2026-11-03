# The second keyframes redraft against the original

The second live interview, run on 2026-11-02 for step 9 of
`.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/`, once the fixes
[the first record](keyframes-redraft.md) asked for had landed. It ran the first run's setup
([D14 (second-redraft)](../../.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/intent.md#d14)):
Rob answered as keyframes' owner from memory, storyboard never read keyframes' repo, the frontier
model was `opus` on the default `claude-cli` provider, and intake ran on the mini's local model.
The session ran in `~/Projects/storyboard/scratch/keyframes-second/`, a fresh folder outside every
repo, and the first run's folder stays as its record left it. The accepted draft passes
`keyframes check --strict` with no findings, at 534 of 2,000 words.

This page sets that draft beside keyframes' hand-written `keyframes.md` (at
`~/Projects/keyframes/code/keyframes/keyframes.md`, commit `3fd1ae3`), section by section, for the
Intent and the P, C, S, D, T, Q and I items, with the first record's marks. Scenarios are in this
time, since the draft now lifts them from the frame's done answers
([D11 (scenarios-lifted)](../../.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/intent.md#d11)).
The Map is still left out, since nothing drafts one
([C10 (draft-blind)](../../.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/intent.md#c10)).
The fixes are scored on the four things the first run missed, and the two shares sit beside the
first's with no verdict drawn from them alone
([D20 (four-things-measure)](../../.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/intent.md#d20)).

The hand-written plan changed between the runs. After reading the first draft beside it, the owner
took two of its items into keyframes at `3fd1ae3`: a sentence in the Intent on what unwritten
intent costs, and P6 (constrain-not-block), the first draft's never-block-progress written as a
principle. The same commit added I8 (tree-inventory).

## What the interview asked

Thirteen `storyboard turn` calls: intake, four rounds of questions, one draft, a playback of six
chunks with no correction, and accept. Intake classified the work as a medium product, as it did
the first time.

The owner's three intake answers are the first run's, word for word, so the two runs start from
the same free text and differ in what was asked after it. Every answer after intake is the
question's recommended answer, word for word: twelve of twelve, the three open questions among
them, against four of seven in the first run. The log keeps each question as it was phrased, not
the bank question it came from, so the Bank column names the one each reads as adapted from.

| Round | Call | Lens | Slot | Question | Kind | Bank | Answer |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 1 | frame | intake | What is it, and who's it for? · What would make it a success, and how much time is it worth? · What must it never do? | intake, open | `intake-1` to `intake-3` | the owner's own, the first run's word for word |
| 2 | 2 | frame | makes | Which is closest to what "the page" of intent is for the people and agents using it? | menu of three | `makes-kind` | recommended: a file in the repo they write and keep editing, like AGENTS.md |
| | | | scope | It isn't any of these, but which is the product lint most likely to be mistaken for? | menu of four | `scope-near` | recommended: a spec or PRD that says what to build |
| | | | prior-art | What does this work start from? | menu of four | `prior-art-start` | recommended: an earlier try that didn't work out |
| | | | appetite | How much time is the product lint worth before you'd stop and rethink it? | menu of four | `appetite-size` | recommended: a few weekends |
| 3 | 3 | frame | problem | When an agent drifts from the vision or a design decision gets lost in what's built, what do you and your team do about it today, and what does that cost you? | open | `problem-today` | recommended: caught by hand in review or after it ships, then re-explained and redone, at a cost in time, tokens and sometimes the vision |
| | | | audience | Who will run the product lint against their codebase most? | menu of four | `audience-who` | recommended: a small team building one product together, each with their agents |
| 4 | 4 | intent | principles | When the shared vision and an agent's creativity pull against each other in the product lint, which usually wins? | menu of four | `principles-wins` | recommended: flag the drift over blocking it |
| | | | decisions | Recorded changes in intent need a home: do they live inside the one shared page, or each in its own file beside it? | menu of three | `decisions-fork` | recommended: leave it open |
| | | | constraints | Besides what the product lint must never do, which limit must always hold when the team runs it against their codebase? | menu of four | `constraints-limits` | recommended: none beyond the no-gos |
| | | | taste | How should the product lint's findings feel to the people and agents who read them? | menu of four | `taste-feel` | recommended: quiet, it stays out of the way |
| 5 | 5 | intent | questions | Which way do you lean for now on whether recorded changes in intent live inside the one shared page or each in its own file beside it, and on anything else still open? | open | `questions-lean` | recommended: inside the one shared page for now, until it grows too long to read |
| | | | ideas | Beyond this first version, what might the product lint do someday for your team and their agents, settled or not, with as many ideas as you like? | open | `ideas-later` | recommended: nothing for now |

After round 3 the frame had asked its six follow-ups, its cap
([C9 (caps)](../../.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/intent.md#c9)),
so the intent lens came next with done and no-gos still Partial: the wait ended at the cap, not at
Clear ([D15 (clear-threshold)](../../.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/intent.md#d15)).
The frame's six went to the three slots intake never reaches, then appetite, which intake had read
nothing into, then problem and audience. After round 5 the intent lens had asked one question about
each of its six slots, its cap too, so call 6 drafted. Decisions was still Missing, and appetite,
no-gos, done, prior-art and taste were Partial. Every slot had been asked about, so the playback
had no chunk naming what the interview didn't reach
([D9 (unasked-stays-open)](../../.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/intent.md#d9)),
and the check found nothing, so it added no chunk either. The draft came back on its first turn;
no misnamed `from` failed it. The owner passed all six chunks and accepted it as first drafted.

## The two plans, item by item

Each hand-written item is marked against the draft, as in the first record:

- **matched** means the draft says the same thing;
- **partly** means the same direction, in a narrower or different scope or section;
- **missed** means the draft has nothing like it.

A draft item with no hand-written counterpart is **added**. The First column gives the first
record's mark for the same item. An item marked "since" was added to the hand-written plan after
the first run, and "left out" means the first record didn't compare that section.

### Intent

| Hand-written | Draft | Call | First |
| --- | --- | --- | --- |
| Left unwritten, intent drifts: each agent fills the gap its own way, and someone catches it late, in review, after the rework and the tokens are spent | The team catches the drift by hand in review or after it ships, then re-explains the intent and redoes the work, at a cost in time, tokens and sometimes the vision | matched, though it's the sentence keyframes took from the first draft, and here it's a recommended answer the owner took | since |
| One short markdown file where people write down a project's intent, so others, human or agent, can work from it and refine it | A product lint that checks a team's understanding of intent against what's built; what people make with it is "the page": a file in the repo they write and keep editing, like AGENTS.md | partly: the file people write and keep editing is there now, from the makes question, but as what people make with a lint, which still leads, and nothing says it's short | partly |
| For solo builders and small teams who work alongside coding agents | Mostly a small team building one product together, each with their own agents, who read and use it too | partly: small teams with agents match and the wider readers are gone; solo builders are still missing, and "you alone" was offered and not taken | partly |
| Good looks like: a newcomer explains the project back after ten minutes; an agent cites the items it relied on and stops before crossing a constraint | Done: many people and agents trigger the lint; agents are caught on high-level intent; what gets through is recorded as a decision or a change in intent | partly: the agent kept to the intent matches; the ten-minute read and citing items are missed | partly |
| Not a spec for every feature, a code generator, a project tracker or a judge of prose | It isn't a spec or PRD that says what to build | partly: the nearest of the four, from the new scope question | missed |

### Principles

| Hand-written | Draft | Call | First |
| --- | --- | --- | --- |
| P1 (people-own-it): people decide, agents propose, a person accepts | | missed | missed |
| P2 (expression-first): writing wins over checking | C1 (never-prevent-creativity), P1 (vision-with-room) | partly: the same value, about the work's creativity rather than writing the file | partly |
| P3 (same-answer-everywhere) | | missed | missed |
| P4 (narrow-words): the report claims only what it checked | | missed | missed |
| P5 (easy-to-get-right): one usual form, variants with a note, only the unclear is an error | | missed | partly |
| P6 (constrain-not-block): a finding narrows the next step and never leaves someone stuck | P3 (flag-over-block): flag the drift over blocking it | matched: a finding flags and never blocks; the words are a menu option the owner took | since |

### Constraints

| Hand-written | Draft | Call | First |
| --- | --- | --- | --- |
| C1 (read-only-check): no writes, no network, no process | | missed ("nothing leaves the machine" was offered and not taken) | missed |
| C2 (byte-identical) | | missed | missed |
| C3 (no-runtime-deps) | | missed ("no dependencies beyond what's already in the repo" was offered and not taken) | missed |
| C4 (fresh-template): exactly one finding on a fresh template | | missed | missed |
| C5 (stands-alone): no rule names a language, toolchain or product | | missed | missed |

### Scenarios

| Hand-written | Draft | Call | First |
| --- | --- | --- | --- |
| S1 (first-plan): someone runs `init`, writes a little intent, runs `check`, and gets a clean report or a finding that says how to fix it | S1 (team-triggers-product-lint): people with agents trigger checks that validate the plan against what's built | partly: someone runs the check against what's built, but not a first plan from `init` to a clean or fixable report | left out |
| S2 (second-editor): a second person replaces a decision, marks the old one superseded, cites the new one, and `check` passes | S2 (unintended-change-recorded): what gets through is recorded as a decision or a change in intent | partly: a changed decision is recorded in the plan's form, but not by a second person superseding one with the check passing | left out |
| S3 (agent-cites): an agent working with the snippet cites the items it relied on | S3 (agent-caught-on-intent): an agent that strays from the intent is caught | partly: an agent kept to the plan, by being caught rather than by citing what it relied on | left out |

### Decisions

| Hand-written | Draft | Call | First |
| --- | --- | --- | --- |
| D1 (one-file), superseded by D8 | | missed: no Decision is drafted, though Q1 presumes one shared page | missed |
| D2 (bracket-citations) | | missed | missed |
| D3 (file-pointers) | | missed | missed |
| D4 (no-config) | | missed | missed |
| D5 (counts-not-nags) | | missed | missed |
| D6 (map-is-a-picture) | | missed | missed |
| D7 (section-names) | | missed | missed |
| D8 (grow-by-scope): split by scope, a plan per part | | missed: Q1's "until it grows too long to read" brushes when it applies, not what it does | matched, as an open Question |
| D9 (log-apart): history lives outside the plan | Q1 (where-changes-live): inside the one shared page, or each in its own file beside it? | partly: Q1 is D9's own fork, named by the new fork menu, but its lean keeps the changes in the page, where D9 keeps only what's in force | partly |

### Taste

| Hand-written | Draft | Call | First |
| --- | --- | --- | --- |
| T1 (fixable-messages): what's wrong and how to fix it | | missed | partly |
| T2 (quiet-when-fine): a clean report is short | T1 (quiet-findings): findings feel quiet, it stays out of the way | matched: the owner turned "quiet" down in the first run and took it this time | matched |
| T3 (warm-template): reads like a note from a teammate | | missed ("warm: it reads as if a person wrote it" was offered, about the findings, and not taken) | missed |

### Questions

| Hand-written | Draft | Call | First |
| --- | --- | --- | --- |
| Q1 (section-names), resolved by D7 | | missed | missed |
| Q2 (unlinked-warns) | | missed | missed |
| Q3 (map-vs-code): check the Map against the code next? | The Intent's lead: checks that validate intent against what's built | partly: checking the plan against the code, said as what it does rather than asked as what's next | partly |

### Ideas

The ideas question was asked this time, in round 5, and its answer was its recommendation,
"nothing for now", so the draft has no Ideas.

| Hand-written | Draft | Call | First |
| --- | --- | --- | --- |
| I1 (formatter) | | missed | missed |
| I2 (scoped-slice): give an agent only the part of the plan it needs | | missed | matched, as an open Question |
| I3 (code-citations) | | missed | missed |
| I4 (skill-form): the snippet in AGENTS.md, a guide as a skill | The Intent: agents coordinated through AGENTS.md, MCP, ACP or A2A | partly: AGENTS.md as where agents meet the plan, with no skill | partly |
| I5 (scoped-plans), resolved by D8 | | missed | partly |
| I6 (drafting-interview) | | missed, though storyboard is that idea | missed |
| I7 (brownfield-split) | | missed | missed |
| I8 (tree-inventory) | | missed | since |

### What the draft added

Six of the draft's 14 items have no hand-written counterpart. Five are Questions, and none carries
a lean.

| Draft item | What it says | Where it came from |
| --- | --- | --- |
| P2 (common-guide-rail) | Save resources by working on a common guide-rail | intake, as the first draft's P1 (save-resources) did |
| Q2 (what-gives-first) | If a few weekends run short, what gives first: the scope, the polish or the date? | appetite's prompt, unasked; the first draft gave it "Lean: A few weekends" |
| Q3 (checking-worse-or-wasteful) | How would someone check the lint never made the vision worse, and never burned tokens redoing the obvious? | two no-gos nobody could check, turned into a Question as the rubric now asks |
| Q4 (seeing-drift-caught) | What check or number would show the lint caught an agent straying from the intent? | done's Clear line, asked of the work |
| Q5 (earlier-try-lessons) | What was the earlier try, and what does this keep, replace or avoid from it? | prior-art's Clear line, asked of the work |
| Q6 (never-feel-like) | What should the lint's findings never feel like? | taste's prompt, unasked; the first draft gave it "Lean: Quiet" |

## The two shares

The owner had since read the hand-written plan and taken two of the first draft's items into it,
so part of any rise in either share could be memory, not the fixes.

- **Of the hand-written items, how many the draft also has:** 9 of 37 (24%), counting partly as
  had: 2 matched (P6, T2) and 7 partly (P2, S1, S2, S3, D9, Q3, I4). Strictly matched, 2 of 37
  (5%). By section: principles 2 of 6, constraints 0 of 5, scenarios 3 of 3, decisions 1 of 9,
  taste 1 of 3, questions 1 of 3, ideas 1 of 8. The Intent's five parts match once and in part four
  times. The 37 hold five items the first record didn't count: P6 and I8, added since, and S1 to
  S3, left out then. On the first record's 32 alone it's 5 of 32 (16%), and strictly 1 of 32 (3%),
  against the first's 10 of 32 (31%) and 3 of 32 (9%). On the first record's four Intent parts,
  four match in part, against three and one missed.
- **Of the draft's items, how many the owner keeps:** 14 of 14 (100%), against the first's 26 of
  26. The playback passed all six chunks with no correction: 8 items with a hand-written
  counterpart (P1, P3, C1, S1, S2, S3, T1, Q1) and the 6 added above.

The first share fell and the second held at all of them, and nothing here is concluded from
that alone. Three things sit under the numbers:

- **The same free text, and different asking.** The intake answers are the first run's word for
  word, so what moved is what the interview asked after them and how the draft wrote it, which is
  what the four things below measure.
- **The first run's draft was a redraft.** It had 21 items before its playback and 26 after three
  corrections, one of them a reply that answered ten Questions at once, and two of its ten matches
  (P5 and T1) rest on items the corrections brought in. This draft was accepted as first drafted,
  at 534 words against 899.
- **What memory could move.** With every answer after intake the one recommended, the refreshed
  memory shows only in which offered answer was taken: "quiet", turned down the first time, and
  "flag the drift over blocking it", which reads as the P6 the owner had just written.

## The four things

| The thing the first run missed | This run | What shows it |
| --- | --- | --- |
| A testable constraint with a `(new)` pointer | missed | The one Constraint, "never prevent creativity", names no test and no person could check it, so it carries no pointer: `constraints 1 · 1 unlinked`. The question that asks for a test and its file, `constraints-never`, was never put to the person: the phrase step adapted the `constraints-limits` menu, and its recommendation, "none beyond the no-gos", was taken. |
| Prior art and ideas asked | met | Prior art was asked in round 2, from `prior-art-start`, and ideas in round 5, from `ideas-later`, the one open question the lens keeps for it. What someone makes and what the work isn't were asked in round 2 too. The answers were the recommendations: "an earlier try that didn't work out" and "nothing for now". |
| The frame's follow-ups before the intent lens's first round | met | Rounds 2 and 3 were the frame's six follow-ups and round 4 the intent lens's first. The wait ended at the frame's cap, with done and no-gos Partial. |
| Every lean answering its question | met | One Question carries a lean, Q1, and it answers Q1, word for word from the answer to the question that asked it. Q2 and Q6 are two of the three Questions the first draft gave a wrong lean, "A few weekends" and "Quiet", and they carry none. |

Three of the four are met. The fourth didn't fail in the emitter or the draft prompt: the question
that asks for a test was never put to the person. So the pointer path steps 4 and 6 built, from a
named test and its file to `held-by: … (new)`, is checked offline and has still not run live.

Beyond the four, the fixes reached the draft in four other places. The makes question reached the
file people write and keep editing, and the scope question reached "not a spec". Three Scenarios
were lifted from the three done statements, each a partial match for one of the hand-written
three. Two of the three no-gos nobody could check became Q3, a Question asking how they'd be
checked, where the first draft made them constraints the owner struck as vague. And the fork menu
named a fork keyframes' own plan settles, D9's.

## What the misses that remain suggest

1. **The wiring should pick the bank question, broad first.** The phrase step chooses which of a
   slot's bank questions to adapt, and this run it chose the menu every time a slot had both:
   `makes-kind` over `makes-what`, `scope-near` over `scope-not`, `constraints-limits` over
   `constraints-never`, `principles-wins` over `principles-away`, and `taste-feel` over
   `taste-never`. The three open questions this build wrote for the first run's misses were never
   asked. If the turn named the bank question, the first one the slot hasn't had in the bank's
   order, the phrase step would only adapt it, and broad then narrow
   ([C8 (broad-then-narrow)](../../.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/intent.md#c8))
   would hold slot by slot.
2. **A recommendation that commits to nothing leaves the slot empty when it's taken.**
   Constraints, decisions and ideas recommended "none beyond the no-gos", "leave it open" and
   "nothing for now", and those three sections hold 22 of the hand-written 37 items. The bank's
   rule, that the safest default commits the plan to the least, fits a call. A question about the
   person's world, such as which limits hold or what might come later, could recommend the likeliest
   answer from the brief, and a fork could recommend the side the brief leans to, as range 1's
   review of the fork menu's default already flagged.
3. **Twelve of twelve answers were the recommendation.** When every answer is the one offered,
   the draft is the phrase model's reading signed by the person, and a playback with no correction
   can't tell agreement from speed. In the first run, three answers in the owner's own words and
   three corrections in the playback moved the draft; here nothing did. The skill shows a menu's
   recommendation first and an open question's beneath it, as the one to take. Showing an open
   question's only after the person has answered, and a menu's not first, is worth weighing
   before the next run.
4. **Six a lens is one pass over the intent lens's six slots.** Each got one question and none a
   second, so decisions, left Missing by "leave it open", never got `decisions-beat` or a second
   fork. A seventh question for a slot the first pass left Missing would leave room for it.
5. **The frame wasn't over-asked, so nothing here asks to drop the threshold to Partial.** Its wait ended at the cap,
   and done and no-gos, both impact 3, stayed Partial behind appetite: a Missing slot at impact 2
   scores 2, above a Partial one at impact 3, which scores 1½. That's the score order working as
   written ([D2 (every-slot-once)](../../.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/intent.md#d2)),
   and whether it's the right order is the question.
6. **The Questions are still the slots' unasked halves.** Q2, Q4, Q5 and Q6 each ask what the
   slot's own prompt or Clear line asks, about a half of it no question put to the person: what
   gives first, what would show it works, what it keeps from the earlier try, what it should never
   feel like. Each is about the work, unlike the first draft's catch-alls, but none is a question
   the owner holds. The bank has a question for each (`appetite-gives`, `done-sign`,
   `prior-art-borrow`, `taste-never`); asked, they'd be answers, and unasked, they belong with what
   the interview didn't reach.
7. **An unlinked count is still not a chunk.** `constraints 1 · 1 unlinked` raised nothing, since
   only findings make a playback chunk. The first record's gap detector, one chunk asking "none of
   these can be checked yet; which could a test hold, and what would it be called?", would have
   asked in the playback what round 4 didn't.
8. **One no-go nobody can check is still a Constraint.** "Never prevent creativity" is C1, while
   the other two became Q3, as the rubric asks. The rubric's line held for two of the three.
9. **keyframes should export its snippet.** storyboard imports the agent snippet from
   `@robmclarty/keyframes/dist/init/snippet.js`, a path the package reaches but doesn't promise
   ([D16 (snippet-import)](../../.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/intent.md#d16)).
   keyframes should export `SNIPPET` from its index when it next publishes. That's noted here, not
   filed in keyframes' repo
   ([C7 (pilots-untouched)](../../.plumbbob/builds/2026-11-02-the-fixes-the-first-interview-asks-for/intent.md#c7)).

As in the first run, the owner's intake described a product lint, and the interview followed that
framing, as it should. The items about the format and its checker (the five constraints, D2 to D7,
T1) follow from the file people write, which the makes question now reaches. The fork menu named
one of that file's forks; reaching the rest would take the fork question asked more than once.
