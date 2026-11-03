# The fixes the first interview asks for

**Phase** (your own bookkeeping while framing): plan
**Size:** medium
**Scope:** interview

*Source: [`docs/specs/initial_sketch.md`](../../../docs/specs/initial_sketch.md) as of `3c26358`, its build order's "Next, before any new lens" item under step 2, and [`docs/research/keyframes-redraft.md`](../../../docs/research/keyframes-redraft.md), the nine fixes under "What the misses suggest for the lenses" and the seven under "What else the redraft and the build log suggest", absorbed 2026-11-02. The passages this goal builds from are copied under [Source](#source). Five constraints and three decisions carry forward from [the last build](../2026-10-28-the-core-and-the-first-interview/intent.md), and its park P4 (the stale key in two test envs) folds in as hygiene.*

## Frame

- **Problem:** The first live interview redrafted keyframes' own `keyframes.md` from its owner's memory and reached 10 of the 32 hand-written items, 3 of them strictly. The record traces most of the misses to the interview, not the memory. The caps starved both lenses: intake took three of the frame's five questions, and the intent lens had five for six slots, so prior art and ideas were never asked and the playback became the asking channel. The scheduler's order put the intent lens's full round before the frame's follow-ups, as the step-14 review predicted. No question reached a testable constraint, though all five hand-written constraints are properties a test holds, and "what have you decided?" got "nothing settled" from an owner with nine decisions, every one a fork. Nothing asked what the person makes with it or what it isn't. Three Questions carried a lean that answered a different question, and three more were the slots' own prompts restated. The emitter can't write `held-by:`, `paths:` or a Scenario, so an answer naming a test has nowhere to land. And accept writes `keyframes.md` without the agent snippet the sketch's new-project path hands over.
- **Smallest thing that solves it:** The sketch's "Next, before any new lens": the sixteen fixes, each in the module it belongs to, and nothing from build order step 3 on. The scheduler waits for the frame, asks every slot once before any twice, and gets six questions a lens with intake's three uncounted. The frame lens gains two slots, what the person makes and what the work isn't. The intent lens asks for testable constraints, names concrete forks with both sides, keeps one open question for ideas, and its rubric refuses a constraint nobody can check and a Question that restates a slot's prompt. The draft writes each open Question with the lean of the question it answers, or none. The emitter learns `held-by:` with `(new)`, `paths:` and Scenarios, and the draft lifts Scenarios from the frame's "done looks like" answers and lands a named test as a `(new)` pointer. Accept prints keyframes' agent snippet. The two test envs drop the stale key. Then a second live redraft, in a fresh scratch folder, is recorded beside the first.
- **Done looks like:**
  - `pnpm check` exits 0 offline after every step ([C1 (offline-gate)](#c1)), and `test/e2e/interview.test.ts` still drives an interview from intake to an accepted `keyframes.md`.
  - A second live redraft of keyframes' own `keyframes.md`, answered from memory into a fresh scratch directory under `~/Projects/storyboard/scratch/`, on the same setup as the first and never in the first run's folder ([D14 (second-redraft)](#d14)), is recorded in `docs/research/` beside the first, and reaches what the first missed: at least one testable constraint with a `(new)` pointer, prior art and ideas asked, the frame's follow-ups before the intent lens's first round, and no lean on a question it doesn't answer.
- **Explicitly NOT doing:**
  - Existing projects (build order step 3): reading a repo, placing items, writing a split.
  - Any new lens. Scenarios are lifted from the frame's answers at draft time, not asked for; the behavior lens is step 4.
  - A Map in the draft. The emitter learns `paths:` so the grammar is whole, but nothing drafts a Map until the architecture lens ([C10 (draft-blind)](#c10)).
  - The tree inventory keyframes may grow (its I8), and any change to keyframes itself: the snippet is read from its package as published.
  - Anything in a pilot repo ([C7 (pilots-untouched)](#c7)), and the first run's scratch folder, which stays as the record left it.
  - A change to the answers log's format: no entry gains a field ([D11 (log-is-truth)](../2026-10-28-the-core-and-the-first-interview/intent.md#d11) holds as it stands).
  - Divergence sampling, the ACP front end, and the sketch's other open questions, which stay open.

## Architecture sketch

Each fix lands in the module that owns it; no module is added, so the map gains no row, and the rows it has stay true.

```text
fix                                           module                        ring
1  wait for the frame; every slot once; caps  scheduler, turn (CAPS)        core
2  makes and scope slots; prior-art impact    lenses/frame                  content
3  testable constraints; forks; ideas; rubric lenses/intent, models/phrase  content, edge
4  a lean from the question it answers        models/draft, draft           edge, wiring
5  held-by, paths, Scenarios                  emit, models/draft, draft     core, edge, wiring
6  the agent snippet on accept                keyframes, flow, cli, skill   edge, wiring, shell
P4 the stale key                              test/e2e, test/contract       tests

how a lean gets to a Question (D8)
  brief.questions ──(the ones asked about each open slot, with what they recommended)──► draft prompt
  draft prompt ──► model: open[{ slot, slug, text, from: <asked question's id> | null }]
  wiring: lean = brief.questions[from].recommended, or none ──► emitter: "… Lean: <recommended>"
  an open slot no question asked about ──► no Question; named in the playback's last chunk (D9)

how a named test gets to the plan (D10, D11)
  "how would a test show it?" ──► interpret ──► the constraints slot holds the test's name
  draft: items[{ section: constraints, heldBy: [{ file, text }] }] ──► wiring marks each (new)
  emitter: "  - held-by: file:test/x.test.ts#\"its name\" (new)" ──► check --strict: planned
  the frame's done statements of the shape "someone does X, and Y holds" ──► Scenarios items
```

## Decisions

- <a id="d1"></a>**D1 (frame-first)**: A lens after the first is asked only once every slot of each lens before it has been asked about at least once ([D18 (whole-frame-first)](#d18)) and every impact-3 slot of those lenses has reached the threshold [D15 (clear-threshold)](#d15) sets, or those lenses are at their cap; the threshold is a scheduler argument beside the caps, *because* [D13 (fixed-weights)](../2026-10-28-the-core-and-the-first-interview/intent.md#d13) named a prerequisite as the cheap next step if the live redraft showed a bad order, and a wait that can't end at the cap would hold the intent lens hostage to a frame the person can't clear.
- <a id="d2"></a>**D2 (every-slot-once)**: Among the slots worth asking about, one no question has asked about yet outranks one asked before, and only then does the score order them, with ties still broken by lens order and slot order, *because* the live run asked about the appetite twice while prior art and ideas got nothing, and broad then narrow ([C8 (broad-then-narrow)](#c8)) means every slot gets its broad question before any gets its narrow one.
- <a id="d3"></a>**D3 (six-a-lens)**: The lens cap rises from five to six, intake's three questions stop counting against the frame's, and the round cap stays four, *because* six is one question per intent slot, and for the frame it is the three slots intake never asks about plus three follow-ups on the five it does, so with [D2 (every-slot-once)](#d2) every slot, ideas included, is asked once before the cap unless the person says done. It takes [D17 (intake-counts)](../2026-10-28-the-core-and-the-first-interview/intent.md#d17)'s second option; the scheduler tells intake's questions by their recommending nothing, which [C8 (broad-then-narrow)](#c8) fixes.
- <a id="d4"></a>**D4 (makes-and-scope)**: The frame lens gains two slots that land in the Intent, `makes` (what someone writes, reads or hands over when they use it, apart from what the tool does) and `scope` (what it isn't: the nearest things it could be mistaken for), each at impact 2 with a broad and a narrower bank question, and prior-art's impact rises from 1 to 2, *because* the hand-written Intent leads with the file people write and ends with four things keyframes isn't, nothing asked for either, and a prior-art slot at impact 1 left Partial by intake scores below the floor and is never asked, which the live run showed.
- <a id="d5"></a>**D5 (testable-constraints)**: The intent lens's constraints bank gains an open question asking what the work must never write, reach or depend on, and how a test would show it; its rubric names a constraint with no way to check it among the defaults to steer away from, and has the draft turn one into a Question asking how it would be checked, *because* all five hand-written constraints are properties a test holds, the bank's two questions reached none of them, and the owner's own correction asked that a constraint be something that can be tested.
- <a id="d6"></a>**D6 (concrete-forks)**: The decisions bank's "what have you already decided?" is replaced by a menu that names a fork the work faces and offers both sides, which the phrase step rewrites for the person's work from what the brief holds, and a follow-up that asks what the side they took beat and why, *because* the open question got "nothing settled" from an owner with nine decisions, every one a fork in the file's format, and the sketch asks a new project's decisions "as forks, both sides offered".
- <a id="d7"></a>**D7 (prompts-held-back)**: The intent rubric names, among the defaults to steer away from, a Question that restates a slot's own prompt ("what might come later?", "is anything else unsettled?") and a constraint written as a value nobody could check, *because* Q6, Q8 and Q9 of the live draft were the slots' prompts, and its first draft turned "don't make it worse" into a constraint the owner then struck as vague.
- <a id="d8"></a>**D8 (lean-from-question)**: The draft prompt is given, for each open slot, the questions asked about it with what each recommended; each open Question comes back naming the asked question whose recommendation is its lean, or none, and the wiring takes the lean's words from that question in the brief, never from the model, *because* the live run's three wrong leans came from [D18 (open-becomes-question)](../2026-10-28-the-core-and-the-first-interview/intent.md#d18)'s "latest default", the recommendation of the last question about the slot, attached to a Question written afresh, and a lean is a lean only when it answers its question. This supersedes D18's "latest default"; the rest of D18 stands.
- <a id="d9"></a>**D9 (unasked-stays-open)**: An open slot no question asked about gets no Question in the draft, and the playback's last chunk names the slots the interview never reached so the person can add to them; an open slot that was asked gets a Question only when something the person said left it unsettled, *because* a Question in the plan is one the person holds, a slot nobody asked about is the interview's gap and not theirs, and the research proposed holding those back from the Questions. It sharpens [C5 (open-not-guessed)](#c5), whose heart, never a guessed Decision, is untouched.
- <a id="d10"></a>**D10 (pointers-new)**: The emitter writes `held-by:` on Constraints and Scenarios and `paths:` on Map parts, in keyframes' pointer grammar, and in this goal the wiring marks every file pointer the draft writes `(new)`, with `review` written when the person said a person checks it, *because* the staged draft is checked in the session folder, where nothing resolves, so a `(new)` pointer is planned there and `check --strict` still passes, while one without the marker is broken; the draft never reads the project ([C10 (draft-blind)](#c10)), so it can't know a target exists.
- <a id="d11"></a>**D11 (scenarios-lifted)**: At draft time the prompt lifts a Scenario from each statement in the frame's done slot that reads as "someone does X, and Y holds", ten at most, and asks nothing for them, *because* the sketch says Scenarios are already in the "done looks like" answers and the behavior lens asks only about what's still empty after that, and the live draft's Intent held two of them verbatim.
- <a id="d12"></a>**D12 (snippet-on-accept)**: On accept, the keyframes edge gives keyframes' agent snippet as [D16 (snippet-import)](#d16) reads it, the flow puts it on the accepted result, the CLI prints it after the plan's path with one line saying where to paste it, `--json` carries it as `snippet`, and the skill relays it and says where it goes, *because* the sketch's new-project path hands the snippet over so the agents read the plan from the first commit, and keyframes' own `init` prints the same text.
- <a id="d13"></a>**D13 (stale-key)**: The two test envs that still set `ANTHROPIC_API_KEY` drop it rather than set a provider, *because* the default provider never reads it, and an env should say which provider a test stands for; both tests stand for the default.
- <a id="d14"></a>**D14 (second-redraft)**: The second live redraft runs the first's setup ([D15 (redraft-keyframes)](../2026-10-28-the-core-and-the-first-interview/intent.md#d15): Rob answering as keyframes' owner from memory, storyboard never reading the repo, the `claude-cli` provider on his login with `opus`, and the mini's local model for intake) in a fresh folder, `~/Projects/storyboard/scratch/keyframes-second/`, and `docs/research/keyframes-second-redraft.md` sets its items beside the hand-written ones the way the first record did, with the two shares beside the first's, *because* the same setup is what makes the two runs comparable, and the first run's folder holds a session that would resume rather than start.
- <a id="d15"></a>**D15 (clear-threshold)**: The wait's threshold is Clear: a lens after the first is asked only once every impact-3 slot of each lens before it is Clear, or those lenses are at their cap, and the threshold stays a scheduler argument so the flow can drop it to Partial if the second live run shows the frame over-asked, *because* after intake every frame slot the person answered is already Partial, so a wait for Partial ends before it begins and the intent lens's full round comes first, as it did in the live run; settles [Q1 (wait-threshold)](#q1).
- <a id="d16"></a>**D16 (snippet-import)**: The keyframes edge imports `SNIPPET` from `@robmclarty/keyframes/dist/init/snippet.js`, a path the package reaches but doesn't promise, pinned by the version in `package.json` and by a test on the snippet's first line, and the record step notes that keyframes should export it from its index when it next publishes, *because* keyframes 0.3.0 exports only its name from its index, a copy would drift from keyframes' text, and a pointer hands nothing over; settles [Q2 (snippet-source)](#q2).
- <a id="d17"></a>**D17 (unasked-scores-missing)**: The scheduler scores a slot no question has asked about as Missing, whatever status intake's reading left it, and prior-art keeps [D4 (makes-and-scope)](#d4)'s impact 2, *because* what the person hasn't been asked is uncertain whatever the model gleaned from an aside, and a Partial slot at impact 1 scores under the floor and is otherwise never asked, which is how the live draft's one idea came from an aside; settles [Q3 (unasked-is-missing)](#q3).
- <a id="d18"></a>**D18 (whole-frame-first)**: The wait in [D1 (frame-first)](#d1) holds until every slot of each lens before it has been asked about at least once and its impact-3 slots have reached the threshold, or that lens is at its cap, *because* a strong intake that clears the impact-3 slots would otherwise send the intent lens's full round ahead of the frame's new slots, and the frame's broad pass finishing first is what broad then narrow means ([C8 (broad-then-narrow)](#c8)); settles [Q4 (whole-frame-first)](#q4).
- <a id="d19"></a>**D19 (name-without-file)**: The constraints question asks for the file as well as the test, and an answer that names a test but no file keeps the name in the constraint's text and leaves it unlinked, with no pointer invented and no `review`, *because* a path the model invents is a guess dressed as a plan, `review` means a person checks it, and the check's unlinked count shows the gap for the playback to raise; settles [Q5 (pointer-without-file)](#q5).
- <a id="d20"></a>**D20 (four-things-measure)**: The record scores the fixes on the four things the first run missed, which are about what was asked and how the draft wrote it, reports the two shares beside the first's with a one-line caveat that the owner had since read the hand-written plan, and draws no verdict from the shares alone, *because* the second run's answers come from a refreshed memory, and crediting the fixes for all of the shares' rise would be wrong; settles [Q6 (memory-confound)](#q6).

## Constraints

Five carry forward from the last build, keeping their numbers; two are new.

- <a id="c1"></a>**C1 (offline-gate)**: A step is done only when `pnpm check` exits 0 offline; no test calls a live model or reaches the network.
- <a id="c5"></a>**C5 (open-not-guessed)**: A slot still open at the draft never becomes a guessed Decision: what the person left unsettled becomes an open Question with the lean its question recommended, and the rest stays open in the brief ([D9 (unasked-stays-open)](#d9)).
- <a id="c7"></a>**C7 (pilots-untouched)**: storyboard never runs in, drafts for or writes into the pilot repos (bbc, fascicle, atis, storium, volley, runciter, checkride and plumbbob), and never writes into any repo but this one. Depending on fascicle and keyframes as libraries is fine.
- <a id="c8"></a>**C8 (broad-then-narrow)**: Early questions are open, and intake's three have no menus and recommend nothing. Later ones offer two to four options, a recommended answer and room for something else, and each bank question says which kind it is.
- <a id="c9"></a>**C9 (caps)**: At most four questions a round and six per lens, intake's three not counted, with both caps and the wait's threshold as scheduler arguments ([D3 (six-a-lens)](#d3)).
- <a id="c10"></a>**C10 (draft-blind)**: The draft reads nothing of the project: every file pointer it writes is `(new)`, and the Map isn't drafted ([D10 (pointers-new)](#d10)).
- <a id="c11"></a>**C11 (grammar-is-keyframes)**: Every form the emitter writes is keyframes' usual form, as its format page gives it, and an integration test runs the real `keyframes check --strict` on it, so a finding points at content and never at syntax.

## Steps

1. [ ] feat(scheduler): wait for the frame, ask every slot once, and lift the caps, **done when:** table-driven tests show, per [D1 (frame-first)](#d1), [D2 (every-slot-once)](#d2), [D3 (six-a-lens)](#d3), [D15 (clear-threshold)](#d15), [D17 (unasked-scores-missing)](#d17) and [D18 (whole-frame-first)](#d18): after intake the next rounds are the frame's, and the intent lens is asked only once every frame slot has been asked about at least once and the frame's impact-3 slots are Clear, or the frame is at its cap; a slot no question has asked about scores as Missing whatever its status, and outranks one asked before, whatever their scores above the floor; intake's questions, the ones that recommend nothing, don't count against the frame's cap, and the scheduler test's helper recommends an answer on the questions it logs, so only intake's go uncounted; the caps are four a round and six a lens, both still arguments, and the threshold is one too; "done" still drafts at once; `turn` and the flow carry the new caps; the e2e test still reaches accept and asserts the frame's follow-up rounds come before any intent round; `docs/architecture.md`'s scheduler row says so; and `pnpm check` exits 0
   - seam: `src/scheduler.ts`, `src/__tests__/scheduler.test.ts`, `src/turn.ts`, `src/__tests__/turn.test.ts`, `src/flow.ts`, `test/e2e/interview.test.ts`, `docs/architecture.md`
   - model: opus (strong-assertion test authoring on the core)
2. [ ] feat(lenses): ask what the person makes and what the work isn't, **done when:** per [D4 (makes-and-scope)](#d4), `lenses/frame/SKILL.md` lists `makes` and `scope` at impact 2 landing in Intent, prior-art at impact 2, and a "when Clear" line for each; `lenses/frame/questions.md` gives each new slot a broad question (such as "what does someone write, read or hand over when they use it?") and a narrower one, every one recommending an answer; the frame rubric says a good Intent names what someone makes with it and what it isn't, each only when the person said; the draft prompt's Intent line names both; `lenses/README.md`'s table lists the new slots; `src/__tests__/lens.test.ts` pins the frame's slots and sections; and `pnpm check` exits 0
   - seam: `lenses/frame/SKILL.md`, `lenses/frame/questions.md`, `lenses/frame/rubric.md`, `lenses/README.md`, `src/models/draft.ts`, `src/__tests__/lens.test.ts`
   - model: fable (question banks and a rubric are writing, in this repo's voice)
3. [ ] feat(lenses): ask for testable constraints, concrete forks and ideas, **done when:** per [D5 (testable-constraints)](#d5), [D6 (concrete-forks)](#d6) and [D7 (prompts-held-back)](#d7), `lenses/intent/questions.md` holds an open constraints question asking what the work must never write, reach or depend on, which test would hold it and where it would live ([D19 (name-without-file)](#d19)), a decisions menu naming a fork with both sides as options and a follow-up asking what the chosen side beat, and one open ideas question; `lenses/intent/rubric.md` says a constraint is one line a test or a person could check and an unverifiable no-go becomes a Question asking how it would be checked, and steers the draft away from a constraint nobody can check, a Question that restates a slot's prompt, and a lean the question's answer didn't give; `src/models/phrase.ts`'s system prompt says a decisions question names a concrete fork from what the brief holds and offers its sides, and its stub test shows the prompt carries the brief's decisions; `src/__tests__/lens.test.ts` pins the bank's new questions by id and kind; and `pnpm check` exits 0
   - seam: `lenses/intent/SKILL.md`, `lenses/intent/questions.md`, `lenses/intent/rubric.md`, `src/models/phrase.ts`, `src/models/__tests__/phrase.test.ts`, `src/__tests__/lens.test.ts`
   - model: fable (question banks and a rubric are writing, in this repo's voice)
4. [ ] feat(emit): write held-by, paths and Scenarios in keyframes' grammar, **done when:** per [D10 (pointers-new)](#d10) and [C11 (grammar-is-keyframes)](#c11), the emitter writes sections in keyframes' order (Intent, Principles, Map, Constraints, Scenarios, Decisions, Taste, Questions, Ideas), a `held-by:` line on a Constraint or a Scenario from a list of pointers (`review`, `file:<path>`, `file:<path>#"<text>"`, each with or without `(new)`, text quoted as the format page says), and a `paths:` line on a Map part; it refuses `held-by:` on any other section, `paths:` on any but Map, an empty pointer list, and an absolute or `..` path; unit tests cover each form and refusal; `test/integration/emit-check.test.ts` runs the real `keyframes check --strict` on an emitted plan holding a `(new)` file pointer, a `review` pointer, a Scenario and a Map part with `(new)` paths and gets exit 0 with the constraint counted planned, and shows the same file pointer without `(new)` fails as broken, which is why the wiring marks them; `docs/architecture.md`'s emit row says so; and `pnpm check` exits 0
   - seam: `src/emit/keyframes.ts`, `src/emit/__tests__/keyframes.test.ts`, `test/integration/emit-check.test.ts`, `docs/architecture.md`
   - model: sonnet (the format page specifies the grammar, and its check verifies it)
5. [ ] feat(draft): give a Question the lean of the question it answers, **done when:** per [D8 (lean-from-question)](#d8) and [D9 (unasked-stays-open)](#d9), the draft prompt lists, for each open slot that was asked about, the questions asked about it with what each recommended; the schema takes at most one Question per such slot, each naming the asked question its lean comes from or null, and refuses one naming a question not about that slot; the wiring puts the named question's recommendation beside the Question word for word and no lean otherwise, offers the model only the open slots that were asked, and adds a last playback chunk, "## What the interview didn't reach", naming the open slots no question asked about, or no such chunk when there are none; stub-engine tests show a lean is the named question's recommendation verbatim, a null gives no lean, and an unasked open slot yields no Question and is named in the last chunk; `test/helpers/fake-models.ts` follows the schema; the new chunk is kept out of the redraft's previous text the way the check's chunk is, and the skill's chunk section names it beside the check's; the e2e test still reaches accept; `docs/architecture.md`'s models and draft rows say so; and `pnpm check` exits 0
   - seam: `src/models/draft.ts`, `src/models/__tests__/draft.test.ts`, `src/draft.ts`, `src/__tests__/draft.test.ts`, `src/scheduler.ts`, `test/helpers/fake-models.ts`, `skills/storyboard/SKILL.md`, `docs/architecture.md`
   - model: opus (the half of the loop the person signs)
6. [ ] feat(draft): lift Scenarios from done, and land a named test as a (new) pointer, **done when:** per [D10 (pointers-new)](#d10) and [D11 (scenarios-lifted)](#d11), the draft prompt lifts a Scenario from each of the frame's done statements of the shape "someone does X, and Y holds", ten at most, and lands a constraint whose answer named a test and its file with `held-by:` on it, or `review` when the person said a person checks it, while a name with no file stays in the constraint's text with no pointer ([D19 (name-without-file)](#d19)); the schema takes a Scenario item and an optional list of pointers as data (file, optional text, or review) on a Constraint or a Scenario, and the wiring marks every file pointer `(new)` before emitting; stub-engine tests show a done statement becomes S1, and a constraint answer naming `test/writes.test.ts` and "only the sync worker writes" is staged as `held-by: file:test/writes.test.ts#"only the sync worker writes" (new)` with a clean check, and one naming a test but no file is staged unlinked with the name in its text; `test/integration/drafting.test.ts` accepts a plan with a planned pointer and `keyframes check --strict` passes in the project; `test/helpers/fake-models.ts` follows the schema; and `pnpm check` exits 0
   - seam: `src/models/draft.ts`, `src/models/__tests__/draft.test.ts`, `src/draft.ts`, `src/__tests__/draft.test.ts`, `test/integration/drafting.test.ts`, `test/helpers/fake-models.ts`, `docs/architecture.md`
   - model: opus (prompts and schemas at the model door)
7. [ ] feat(cli): hand over keyframes' agent snippet on accept, **done when:** per [D12 (snippet-on-accept)](#d12) and [D16 (snippet-import)](#d16), `src/keyframes.ts` imports the snippet from `/keyframes/dist/init/snippet.js` and gives it and its test pins that it opens with `## Keyframes` and names `keyframes.md`; the accepted result carries `snippet`; `storyboard turn --accept` prints the plan's path, then one line saying to paste the snippet into the file the agents read, such as `AGENTS.md`, then the snippet, and `--json` carries it under `snippet`; `skills/storyboard/SKILL.md`'s table and its `accepted` section say to show it and where it goes; `test/contract/turn-json.test.ts` pins the field; the e2e test asserts the accept shows it; the README's running section says so; `docs/architecture.md`'s keyframes, flow and cli rows say so; and `pnpm check` exits 0
   - seam: `src/keyframes.ts`, `src/__tests__/keyframes.test.ts`, `src/flow.ts`, `src/cli.ts`, `src/__tests__/cli.test.ts`, `skills/storyboard/SKILL.md`, `test/contract/turn-json.test.ts`, `test/e2e/interview.test.ts`, `README.md`, `docs/architecture.md`
   - model: sonnet (a thin shell change, fully specified)
8. [ ] chore(test): drop the stale key from the two test envs, **done when:** per [D13 (stale-key)](#d13), `test/e2e/interview.test.ts` and `test/contract/turn-json.test.ts` no longer set `ANTHROPIC_API_KEY`, both pass on the default provider, and `pnpm check` exits 0
   - seam: `test/e2e/interview.test.ts`, `test/contract/turn-json.test.ts`
   - model: sonnet (two lines, fully specified)
9. [ ] docs(research): record the second keyframes redraft against the original, **done when:** per [D14 (second-redraft)](#d14), `docs/research/keyframes-second-redraft.md` gives the questions the second live interview asked, round by round, sets the draft's items beside keyframes' hand-written Intent, Principles, Constraints, Scenarios, Decisions, Taste, Questions and Ideas, marking each matched, partly, missed or added, scores the fixes on the four things the first missed (a testable constraint with a `(new)` pointer, prior art and ideas asked, the frame's follow-ups before the intent lens's first round, and every lean answering its question), gives the two shares beside the first record's with the one-line caveat that the owner had since read the hand-written plan, draws no verdict from the shares alone ([D20 (four-things-measure)](#d20)), and says what the misses that remain suggest; the README's status names two live runs; the sketch's build order marks the "Next" item done; nothing is written outside this repo; and `pnpm check` exits 0
   - seam: `docs/research/keyframes-second-redraft.md`, `README.md`, `docs/specs/initial_sketch.md`
   - model: opus (matching items by meaning)

## Build order

## Build ranges

Drive the build with `/plumbbob:run`, one range per run; each one stops where the call is yours.

1. `/plumbbob:build 1-3`, **stop:** review the round order the scheduler's tests pin (the frame's follow-ups first, every slot once, six a lens) and the lenses' new questions and rubric lines, since their wording is what the person is asked, before the draft prompt and the live run lean on them
   - model: fable
   - note: [D1 (frame-first)](#d1) and [D2 (every-slot-once)](#d2) change what gets asked and when; if the order the tests pin reads wrong, this is the cheap place to say so
2. `/plumbbob:build 4-8`, **stop:** the second live redraft, which only you can run: log in to Claude, wake the mini, export the three settings, make the fresh scratch folder and answer as keyframes' owner from memory ([D14 (second-redraft)](#d14))
   - model: opus
   - note: the draft prompt's new lines (leans, Scenarios, pointers) are first drafts; the live run is what tunes them
3. `/plumbbob:build 9`, **stop:** at step 9's pause, approve the record's matched, partly, missed and added calls and its verdict on the four things, before it lands
   - model: opus

## Open questions

- <a id="q1"></a>**Q1 (wait-threshold)**: Should the intent lens wait for the frame's impact-3 slots to be Clear, rather than Partial?, *resolved:* 2026-11-02, Clear, as a scheduler argument beside the caps ([D15 (clear-threshold)](#d15))
  - *plain:* After intake, every frame slot the person answered is already Partial, so a wait for Partial ends before it begins and the order stays as the live run had it, the intent lens's full round first. A wait for Clear sends the frame's follow-ups first, and ends at the frame's cap, so a frame the person can't clear never blocks the intent lens; "the frame's follow-ups before the intent lens's first round" in Done looks like needs it.
  - *lean:* Clear, as a scheduler argument beside the caps, so the flow can drop it to Partial if the second live run shows the frame over-asked.
- <a id="q2"></a>**Q2 (snippet-source)**: Should accept import the snippet from keyframes' package, or say where to find it?, *resolved:* 2026-11-02, import it from `dist/init/snippet.js` through the keyframes edge ([D16 (snippet-import)](#d16))
  - *plain:* keyframes 0.3.0 exports only its name from its index; the snippet sits in `dist/init/snippet.js`, which a deep import reaches but the package doesn't promise. A copy would drift from keyframes' text, and a pointer ("run `keyframes init` in an empty folder, or see its agents page") hands nothing over.
  - *lean:* Import it from `dist/init/snippet.js` through the keyframes edge, pinned by the version in `package.json` and a test on its first line, and ask keyframes to export it from its index when it next publishes.

- <a id="q3"></a>**Q3 (unasked-is-missing)**: Should a slot no question has asked about score as Missing, whatever intake read into it?, *resolved:* 2026-11-02, yes: a never-asked slot scores as Missing ([D17 (unasked-scores-missing)](#d17))
  - *plain:* Intake's answers can leave ideas or prior art Partial from an aside, and a Partial slot at impact 1 scores half, under the floor, so it is never asked even with [D2 (every-slot-once)](#d2) putting unasked slots first. The live draft's one idea came from exactly such an aside, and "prior art and ideas asked" in Done looks like rides on this.
  - *lean:* Yes: the scheduler scores a never-asked slot as Missing, since what the person hasn't been asked is uncertain whatever the model gleaned, and prior-art keeps [D4 (makes-and-scope)](#d4)'s impact 2, since what the work starts from is worth more than an aside.
- <a id="q4"></a>**Q4 (whole-frame-first)**: Should the intent lens also wait until every frame slot has been asked about once?, *resolved:* 2026-11-02, yes: the wait holds until every frame slot has been asked about once ([D18 (whole-frame-first)](#d18))
  - *plain:* [D1 (frame-first)](#d1) waits on the frame's impact-3 slots alone, so a strong intake that clears them sends the intent lens's full round ahead of the frame's new slots (what it makes, what it isn't, prior art), which then come in a later round. It is rare in a live run, and it is what the fake does in every test unless scripted.
  - *lean:* Yes: the wait holds until every frame slot has been asked about at least once and its impact-3 slots have reached the threshold, or the frame is at its cap, so the frame's broad pass always finishes first, which is what broad then narrow means.
- <a id="q5"></a>**Q5 (pointer-without-file)**: Where does a pointer land when the person names a test but no file?, *resolved:* 2026-11-02, the question asks for the file too, and a name without one stays in the text, unlinked ([D19 (name-without-file)](#d19))
  - *plain:* A `held-by:` pointer needs a path, and someone answering from memory says "a test that the check writes nothing" far more often than a file. A path the model invents is a guess dressed as a plan, and `review` means a person checks it, which isn't what they said.
  - *lean:* The constraints question asks for the file too, "which test would hold it, and where would it live?", and an answer with a name but no file keeps the name in the constraint's text and stays unlinked, so the check's unlinked count shows the gap and nothing is invented.
- <a id="q6"></a>**Q6 (memory-confound)**: How does the record keep the owner's refreshed memory from passing as the fixes' gain?, *resolved:* 2026-11-02, the four things are the measure, and the shares carry a caveat ([D20 (four-things-measure)](#d20))
  - *plain:* The second run's answers come from an owner who has since read the hand-written plan beside the first draft, so the two shares will rise partly from memory, and a record that credits the fixes for all of it is wrong.
  - *lean:* The record scores the fixes on the four things, which are about what was asked and how the draft wrote it rather than what was answered, reports the shares beside the first's with that caveat in one line, and draws no verdict from the shares alone.

## Verdicts

None yet.

## Source

The passages this goal builds from, copied as they stand.

### The sketch's build order, step 2, at `3c26358`

> *Done, 2026-11-02.* Intake, the intent lens and the keyframes emitter, checked by
> `keyframes check`. Tested by redrafting keyframes' own plan from memory and comparing the two
> ([`research/keyframes-redraft.md`](../../../docs/research/keyframes-redraft.md)).
>
> - *Next, before any new lens:* the fixes that comparison asks for, the nine in the record and
>   the seven after them: the caps and the scheduler's order, a question for testable
>   constraints and one for concrete decision forks, what the person makes and what it isn't,
>   one question for ideas, a lean only where it answers its question, and the agent snippet on
>   accept.

### The sketch's two starting points, the rules that hold for both

> - **Derive the artifact sections; don't interview for them.** The Map comes from the tree: at most
>   seven parts, the folders a newcomer would name, with `paths:` that exist. For a new project it's
>   three to five concepts with no paths, which the format allows, and paths arrive with `(new)` as
>   code lands. Scenarios are already in the frame's "done looks like" answers: any "someone does X,
>   and Y holds" is lifted into one, and the behavior lens asks only about what's still empty after
>   that.
> - **`keyframes check --json` is the gap detector.** An empty count, such as `map 0 parts` or
>   `constraints 7 · 7 unlinked`, becomes one playback chunk, not one question per item: "None of
>   these can be checked yet. Which could a test hold, and what would it be called?" A
>   `broken-pointer` on a pointer the reader proposed means the claim was wrong, and the pointer
>   goes, never a guessed `(new)`.
> - **The artifact gives the what; the owner gives the why.** For an existing project, rule ids, test
>   names and gate entries are the `held-by:` candidates, and the interview asks only for the
>   `because:`. The redraft's misses were all of this kind: every hand-written constraint was a
>   property a test holds, and an interview from memory had no way to see `rules/` or `test/`.

And on a new project: "On accept, storyboard also hands over keyframes' agent snippet for `AGENTS.md`, so the agents read the plan from the first commit."

### The record's nine, "What the misses suggest for the lenses"

> 1. **The caps starved both lenses.** Intake's three questions took most of the frame's five
>    (D17 (intake-counts)), and the intent lens had five questions for six slots. It drafted with
>    prior art and ideas never asked, and the playback became the asking channel: the owner's reply
>    to the Questions chunk answered ten questions at once. Raise both caps, or don't count intake
>    against the frame's, as D17 allows.
> 2. **Constraints need a question about testable invariants.** The slot asks "where it runs, what
>    it depends on, what it costs and what it may touch", but the phrased question narrowed to
>    where it runs, with four places as options. All five hand-written constraints are properties a
>    test can hold: no writes or network, byte-identical output, no dependencies, the fresh
>    template, no named tools. A bank question like "what must it never write, reach or depend on,
>    and how would a test show it?" would reach them. The owner's own correction asked for the
>    same: a constraint must be something that can be tested.
> 3. **The rubric should refuse unverifiable no-gos.** The first draft turned "it shouldn't make
>    that vision worse" and "wasting resources" into constraints as said. The owner corrected both
>    as vague. The intent rubric's defaults to steer away from should name constraints with no way
>    to check them, and the draft should turn one into a Question asking how it would be checked,
>    as the redraft did with Q2 and Q5.
> 4. **Decisions need concrete forks, not "what have you decided?"** The open question got "nothing
>    settled", and the hand-written plan has nine decisions, every one a fork in the file's format:
>    one file or many, how items cite each other, pointer kinds, config, what warns. For a product
>    whose output people write, the decisions bank should name the forks that output faces and
>    offer both sides as options.
> 5. **The frame lens should ask what the person makes, apart from what the tool does.** Every
>    frame question followed intake's "product lint" framing, and the hand-written Intent leads
>    with the file people write. A question like "what does someone write, read or hand over when
>    they use it?" would have reached it, and the ten-minute read with it.
> 6. **"What it isn't" is a separate slot from "what it must never do".** The no-gos question drew
>    behaviours. The hand-written "Not: a spec, a code generator, a project tracker or a judge of
>    prose" is a scope, and nothing asked for one.
> 7. **Ideas should get one cheap open question before drafting.** It was never asked. The draft's
>    one idea came from an aside in a taste answer, against seven in the original.
> 8. **A Question's Lean must answer that question.** D18 (open-becomes-question) puts each open
>    slot's latest recommended default beside its Question, and the defaults landed on the wrong
>    questions:
>    - "Lean: A few weekends" on "what gives first";
>    - "Lean: Quiet: it stays out of the way" on "what should it never feel like", after the owner
>      had turned down "quiet";
>    - "Lean: On each person's own machine" on a question about other hard limits.
>
>    That belongs to the draft prompt rather than a lens: it should give a lean only when the lean
>    answers its question.
> 9. **Generic catch-all questions pad the list.** Q6 (starting-point), Q8 (other-unsettled) and
>    Q9 (later-ideas) are the slots' own prompts, not open questions the owner holds. The intent
>    rubric should name them among the defaults to steer away from, or the draft should hold them
>    back from the Questions when the slot was never asked.

### The record's seven, "What else the redraft and the build log suggest"

> 1. **Map and Scenarios are derived, not asked.** The draft has neither, as D5 intends, and the
>    reason is structural: they live in the artifact, not in the owner's head. The Map comes from
>    the tree, at most seven parts with `paths:` that exist, or three to five concepts with no
>    paths for a new project. Scenarios are already in the frame's "done looks like" answers: the
>    redraft's Intent holds two verbatim, the paired agent run and "when something unintended gets
>    through, it's recorded". The draft step lifts them, and the behavior lens asks only about
>    what's empty after that.
> 2. **`check --json` is the gap detector.** On the draft it reports `constraints 7 · 7 unlinked`.
>    That's one playback chunk, "none of these can be checked yet; which could a test hold, and
>    what would it be called?", not a round of questions. For an existing project, a
>    `broken-pointer` on a pointer the reader proposed means the claim was wrong, and the pointer
>    goes.
> 3. **For an existing project, the artifact gives the what and the owner the why.** Every
>    hand-written constraint is held by a rule id or a test name. The reader proposes "C1
>    read-only-check, held by `rules/no-network.yml`", and the interview asks only for the
>    `because:`. The emitter and the draft prompt know nothing of `held-by:`, `paths:` or `(new)`
>    today, so this is emitter work before it's lens work.
> 4. **Accept should hand over the agent snippet.** `storyboard turn --accept` writes `keyframes.md`
>    and nothing else, and `src/` and `skills/` never mention the snippet or `AGENTS.md`. For a new
>    project the plan is meant to harness the agents from the first commit, and keyframes' `init`
>    prints the snippet for exactly this. Accept should print it too, or say where it is.
> 5. **The scheduler's order starved the frame, and D13 names the fix.** The step-14 review
>    predicted it: a Partial frame slot scores half, so the intent lens's full round comes first
>    and the frame's follow-ups wait. In the live run they came in round 3, and prior art was never
>    asked. D13's cheap next step is a prerequisite: the intent lens waits until the frame's
>    impact-3 slots are at least Partial. That's a scheduler change, not a lens edit, and it goes
>    with raising the caps (the first of the nine above).
> 6. **A lean comes from the question it answers.** The eighth note's wrong leans come from D18's "latest
>    default": the recommended answer of the last question asked about the slot, attached to a
>    Question whose text the draft wrote afresh. The draft prompt should write each open Question
>    and its lean together, and give no lean when none of the slot's questions asked that.
> 7. **The existing-project test has a dependency outside this repo.** The sketch scores build
>    order step 3 on plumbbob against Rob's hand-written root plan, and C7 keeps storyboard out of
>    the pilot repos. The pilot playbook has Rob write that plan by hand first, and plumbbob's
>    `docs/keyframes-split-trial.md` runs the blind draft from a worktree into a folder outside the
>    repo. Until the hand-written plan exists, step 3 can be built but not scored.

The seventh is about build order step 3, which this goal doesn't do; it's here so the count is whole.

### The last build's park P4

> P4 · Stale key in test envs: `test/e2e/interview.test.ts` and `test/contract/turn-json.test.ts` still set `ANTHROPIC_API_KEY`, which the default claude-cli provider never reads; drop it or set `STORYBOARD_FRONTIER_PROVIDER` so the env says which provider they stand for. Classified a tangent: the extra key is ignored under the default provider, so both tests pass and mean what they did.
