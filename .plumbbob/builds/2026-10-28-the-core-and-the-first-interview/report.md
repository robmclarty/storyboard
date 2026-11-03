# Report: The core and the first interview

## What shipped

storyboard can now run an interview from start to finish. A person answers intake's three open
questions, then rounds of the frame and intent lenses. The scheduler picks each round by
impact × uncertainty. The frontier model drafts a `keyframes.md` that keyframes' own
`check --strict` passes, and the person corrects it a chunk at a time and accepts it.

The build came in three parts:

- **The pure core:** the brief, its slot board and answers log, the scheduler, the turn and the
  emitter. All of it is plain code under tests, with no I/O.
- **The edges:** the store, the keyframes check, the lenses and the models door through fascicle.
- **The wiring and the front ends:** the flow, `storyboard turn`, and the Claude Code skill.

Two steps joined the plan from the parks:

- **Step 14:** each log entry carries the call that wrote it.
- **Step 15:** the frontier provider is a setting, and defaults to the claude CLI on the owner's
  login.

Both were blockers at a range's stop. The goal closed on the first live interview, which
redrafted keyframes' own plan in a scratch folder outside every repo. The record is
[`docs/research/keyframes-redraft.md`](../../../docs/research/keyframes-redraft.md): the draft
has 10 of the 32 hand-written items (3 strictly), and the owner kept all 26 of the draft's items
as a consideration. The draft now sits in `~/Projects/keyframes/docs/storyboard-redraft.md`.
`pnpm check` exited 0 offline at every landing.

## Decisions and why

- **D1 (interpreted-answers)** and **D16 (model-sets-status)**: the models edge reads the
  person's words into slot values and statuses, and the core only decides what to ask. That kept
  the scheduler plain code under tests, and lets the log replay without a model.
- **D2 (draft-as-data)** and **D5 (intent-sections)**: the model drafts items as data, and the
  core emitter writes the markdown. Every draft is in keyframes' usual form by construction, so
  `check`'s findings point at content, never at syntax.
- **D3 (staged-draft)**, **D4 (clean-to-accept)** and **D10 (one-turn-command)**: a draft is
  staged and checked in the session folder. Only `--accept` writes outside it, and only on a
  clean check. That held C4 (write-on-accept) and C7 (pilots-untouched) at every step.
- **D11 (log-is-truth)**, amended by step 14: one line per event, each stamped with its call.
  The log is the truth and `brief.md` is only rendered from it, so a session survives a crash
  and moves between front ends.
- **D13 (fixed-weights)** and **D17 (intake-counts)**: plain impact × uncertainty, with caps of
  four a round and five a lens. These were the calls the live redraft would test, and it found
  both lenses starved.
- **D18 (open-becomes-question)**: every slot still open at draft time becomes a Question, never
  a guessed Decision. The redraft showed the lean it attaches doesn't always answer its question.
- **D9 (models-injected)**: one seam for the models, so no test reaches a live model, held by
  C1 (offline-gate).
- **D21 (frontier-provider)**, which supersedes the frontier half of D7 (native-transports): the
  claude CLI is the default, run with no tools, settings or MCP servers, so the live redraft ran
  on the owner's subscription and the model couldn't read the project.
- **D15 (redraft-keyframes)**: the live test was keyframes' own plan, answered from memory. It
  was the only hand-written plan that kept the run out of the pilots.

## Parked & harvested

| Park | Why it matters | Settled |
| --- | --- | --- |
| **P1**: [call number on each log entry](build-log.md#L48) | without it, one line per event can't be grouped back into exchanges | blocker: D11 was bent as landed, so step 14 stamped the log before the store and the flow wrote it |
| **P2**: [keyframes' budgets for the drafter](build-log.md#L49) | an over-budget draft fails `--strict`, and the emitter doesn't trim | tangent: steps 7 and 8 carried the budgets in the rubrics and the draft prompt |
| **P3**: [frontier calls through the claude CLI](build-log.md#L50) | the live redraft had to run on the owner's subscription, not an API key | blocker: became D21 (frontier-provider) and step 15, before the live run |
| **P4**: [stale key in the test envs](build-log.md#L51) | the tests' env reads as if they stand for the anthropic provider | tangent: the key is ignored under the default provider, so both tests mean what they did |
| **P5**: [lens fixes from the redraft](build-log.md#L52) | the next interview repeats the redraft's misses until the lenses change | tangent: the plan wasn't wrong, so the fixes belong to the next goal |

## Final status

Done. All 15 steps landed, and all 5 ranges and their stops are recorded. The sketch's build
order steps 1 and 2 are built, and tested live once. Nothing in the pilot repos was touched.

## Deferred tangents

- **The redraft's lens fixes (P5):** raise the caps or stop counting intake against the frame's,
  ask for testable constraints and concrete decision forks, ask what the person makes and what
  it isn't, ask for ideas before drafting, give a Question a lean only when it answers it, and
  drop the catch-all Questions. The full list is in the record's last section.
- **The test envs (P4):** `test/e2e/interview.test.ts` and `test/contract/turn-json.test.ts`
  still set `ANTHROPIC_API_KEY`. Dropping it, or setting `STORYBOARD_FRONTIER_PROVIDER`, is a
  one-line tidy.
- **The rest of the sketch's build order (steps 3 to 7):** existing projects and the split,
  the behavior, design and architecture lenses, and divergence sampling are later goals, as this
  goal's frame set out.

## Checkpoints

- baseline c1e5c0f4f2236285f8440837d9481b507237c28c
- step 1 a960a56fa7fa7841b6421bd7c1c0f43d56fcd0a6
- step 2 eb19e785f745998acf5174887dc187368f503742
- step 3 7759c48c1d4dccf670583c5961185a8c1982c963
- step 14 159a9ab93dc6c34b29cc2c43d32150aa48852511
- step 4 ebc5512f86e6632d48872014138422e3d112dea3
- step 5 e5bf98718f345607435c05da5da1c31a984d63d3
- step 6 e711f3ddd82b0836213e629f922fc543ad769d6c
- step 7 4d14778b2ceada6357d32de987da5735ec0d00ef
- step 8 2a6042b7c8fadd9f65f3e348ef3638607f58c873
- step 9 efd6be9f576d118b16f4582618a6511ea64753e7
- step 10 d3b3606ab626ad1aa9673c48b49500b892f05ecf
- step 11 8149f04b66f177e82e0cbc236042da0544227afc
- step 12 057bdf6f37722d94ddc851dceb417c614df7a8eb
- step 15 2df89db1c2ac86605522f6ef3d5637849abc32a1
- step 13 f5006451a787da24ec2e9e713972708eff045a0a

## Stats

| step | red checks | drift warnings | reverts | wall-clock |
| ---- | ---------- | -------------- | ------- | ---------- |
| 1 | 0 | 0 | 0 | 9m |
| 2 | 0 | 0 | 0 | 2m |
| 3 | 0 | 1 | 0 | 4m |
| 4 | 0 | 0 | 0 | 3m |
| 5 | 0 | 0 | 0 | 829m |
| 6 | 0 | 0 | 0 | 2m |
| 7 | 0 | 0 | 0 | 13m |
| 8 | 0 | 0 | 0 | 9m |
| 9 | 0 | 0 | 0 | 5m |
| 10 | 0 | 1 | 0 | 6m |
| 11 | 0 | 0 | 0 | 3m |
| 12 | 0 | 0 | 0 | 3m |
| 13 | 0 | 0 | 0 | 4697m |
| 14 | 0 | 1 | 0 | 3m |
| 15 | 0 | 1 | 0 | 12m |
| **total** | 0 | 4 | 0 | 5602m |
