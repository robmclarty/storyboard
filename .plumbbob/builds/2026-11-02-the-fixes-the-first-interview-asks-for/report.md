# Report: The fixes the first interview asks for

## What shipped

The fixes the [first live redraft](../../../docs/research/keyframes-redraft.md) asked for, each in
the module that owns it, in three ranges ([the Log](build-log.md#log) has every step).

- **Range 1 (steps 1 to 3), how the interview asks.** The scheduler waits for the frame, asks
  every slot once before any twice, and paces at four a round and six a lens, with intake's three
  not counted. The frame lens asks what the person makes and what the work isn't. The intent lens
  asks for testable constraints and concrete forks, and keeps an open question for ideas.
- **Range 2 (steps 4 to 8), what the draft can write.** The emitter writes `held-by:`, `paths:`
  and Scenarios in keyframes' grammar. A Question's lean comes from the question it answers, or it
  has none. Scenarios are lifted from the done answers, and a named test and its file land as a
  `(new)` pointer. Accept hands over keyframes' agent snippet. The two test envs dropped the stale
  key.
- **Range 3 (step 9), the second live redraft.** The second live redraft is recorded in
  [`docs/research/keyframes-second-redraft.md`](../../../docs/research/keyframes-second-redraft.md).
  The fixes met three of the four things the first run missed: prior art and ideas were asked, the
  frame's follow-ups came before the intent lens, and every lean answers its question. The fourth,
  a testable constraint with a `(new)` pointer, was missed because its question was never asked.

`pnpm check` was green at every landing.

## Decisions and why

- **The order of asking.** [D1 (frame-first)](intent.md#d1), [D18 (whole-frame-first)](intent.md#d18)
  and [D15 (clear-threshold)](intent.md#d15) hold the intent lens until every frame slot has been
  asked once and the frame's impact-3 slots are Clear, or the frame is at its cap. Under a Partial
  threshold the wait would have ended before it began. [D2 (every-slot-once)](intent.md#d2) and
  [D17 (unasked-scores-missing)](intent.md#d17) put a slot nobody has asked about ahead of one
  asked before. [D3 (six-a-lens)](intent.md#d3) allows six questions a lens, one for each intent
  slot.
- **What gets asked.** [D4 (makes-and-scope)](intent.md#d4) adds two frame slots, what the person
  makes and what the work isn't. [D5 (testable-constraints)](intent.md#d5) and
  [D19 (name-without-file)](intent.md#d19) ask which test holds a constraint and where it lives,
  and a test named without a file gets no invented path. [D6 (concrete-forks)](intent.md#d6)
  replaces "what have you decided?" with a fork that offers both sides.
  [D7 (prompts-held-back)](intent.md#d7) steers the draft away from Questions that restate a slot's
  own prompt.
- **What the draft writes.** [D8 (lean-from-question)](intent.md#d8) takes a lean's words from the
  asked question the model names, never from the model, and supersedes the last build's "latest
  default". [D9 (unasked-stays-open)](intent.md#d9) leaves a slot nobody asked about out of the
  Questions and names it in a last chunk. [D10 (pointers-new)](intent.md#d10) and
  [D11 (scenarios-lifted)](intent.md#d11) mark every file pointer `(new)`, since the draft never
  reads the project, and lift Scenarios rather than ask for them.
- **Accept and the record.** [D12 (snippet-on-accept)](intent.md#d12) and
  [D16 (snippet-import)](intent.md#d16) import the snippet from keyframes' `dist/`, because a copy
  would drift. [D14 (second-redraft)](intent.md#d14) ran the second redraft on the first run's setup
  in a fresh folder. [D20 (four-things-measure)](intent.md#d20) scored it on the four things rather
  than on the shares, since the owner had read the hand-written plan in between.

## Parked & harvested

| Park | Why it matters | Settled |
| --- | --- | --- |
| **P1**: [Unaimed stop link](build-log.md#L42) | the next stop record that cites a Decision would write the same broken link and fail markdownlint's MD051 again | tangent: the bug is in plumbbob's stop record, not in storyboard's plan, and the one broken line is already fixed |

## Final status

Done: all nine steps landed and every done-when was met. Done looks like had two goals. The first,
`pnpm check` green offline with the e2e still reaching accept, holds. The second was reached only
in part: the second redraft hit three of the four things. Nothing this build asked a person reached
the testable constraint. The phrase step chose the `constraints-limits` menu over the open
`constraints-never`, and the owner took its "none beyond the no-gos". So the pointer path from a
named test to `held-by: … (new)` is tested offline but hasn't run live.

The record's "What the misses that remain suggest" lists what that run points to next. The first
three items carry the most weight. Let the wiring, not the phrase model, pick each slot's bank
question, broad first. Stop recommending answers that commit to nothing on questions about the
person's world. And weigh the fact that all twelve answers after intake were the recommendation,
word for word. None of these is settled. They're material for the next goal's plan. The record
also notes, per D16, that keyframes should export its snippet from its index when it next
publishes.

## Deferred tangents

- **P1, the unaimed stop link**, belongs to plumbbob. Its stop record copies a stop's `(#dN)` link
  from `intent.md` into the build log without pointing it at `intent.md#dN`. Fix it in plumbbob's
  repo, since storyboard never writes outside its own
  ([C7 (pilots-untouched)](intent.md#c7)).

## Checkpoints

- baseline 3c26358226c9a0117f7abfb84b75cacd0a68afa4
- plan 165d3efb2882cfdabca3a402e4351a509ef5e9db
- step 1 7c380cd2a0e28ceb776c4e8990c5afce2746e5c8
- step 2 46355a5d6fe17346e55ff9868ed6392c182d410f
- step 3 7c18173d010622e62e9c480f80dc9561e577e809
- step 4 fb263ecb49064c3bdc4e7b45057fdc0394ae5ef5
- step 5 8799b8844a56ec49a212f68d2f427b54dd705b25
- step 6 2cbfc8761324e6623706f44ee4f044c906370902
- step 7 4a03b931bf7bba5956a9e0ab4c260049b35d830a
- step 8 dd88ae1d428806d5a96806b0340832f38b722c60
- step 9 5b5b980c28346896ba87eb63f9e9aa0c449960ba

## Stats

| step | red checks | drift warnings | reverts | wall-clock |
| ---- | ---------- | -------------- | ------- | ---------- |
| 1 | 0 | 1 | 0 | 15m |
| 2 | 0 | 1 | 0 | <1m |
| 3 | 0 | 0 | 0 | 1m |
| 4 | 0 | 1 | 0 | 4m |
| 5 | 0 | 1 | 0 | 3m |
| 6 | 0 | 0 | 0 | 2m |
| 7 | 0 | 0 | 0 | 2m |
| 8 | 0 | 0 | 0 | <1m |
| 9 | 0 | 0 | 0 | 20m |
| **total** | 0 | 4 | 0 | 48m |
