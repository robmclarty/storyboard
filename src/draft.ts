import type { Brief, Read } from './brief/index.js';
import { cutPlayback, emitKeyframes, type Draft } from './emit/index.js';
import { check, type Verdict } from './keyframes.js';
import type { Lens } from './lens.js';
import type { Drafted, Drafting, Models } from './models/index.js';
import type { Store } from './store.js';
import type { Event, Next } from './turn.js';

// Drafting: the frontier model writes the plan as data, the core's emitter writes the file, the
// store stages it, and `keyframes check --strict` reads it there (D2 (draft-as-data), D3
// (staged-draft)). A draft that fails goes back to the model once with the findings, and whatever
// still fails is played back as a chunk of its own, never hidden (D4 (clean-to-accept)). The model
// is offered only the open slots the interview asked about, and an open slot it never asked about
// is named in a last chunk of its own, so the person can add to it (D9 (unasked-stays-open)). Every
// file a draft points at is marked `(new)`, since the draft reads nothing of the project, and the
// staged draft is checked where nothing resolves (D10 (pointers-new), C10 (draft-blind)).
// Accepting checks the staged draft again and copies it only when it's clean (C4 (write-on-accept)).

/** What a draft is drafted for. */
type Due = Extract<Next, { kind: 'draft' }>;

/** What drafting needs: the models, the session's store, the plan's name and the lenses. */
export type Drafter = {
  readonly models: Models;
  readonly store: Store;
  /** The plan's name, its title in `keyframes.md`. */
  readonly name: string;
  readonly lenses: readonly Lens[];
};

/** The heading of the chunk that plays back what `keyframes check` found. */
const FOUND = '## What keyframes check found';

/** The heading of the chunk that names the open slots no question asked about. */
const UNREACHED = "## What the interview didn't reach";

/** The question every playback chunk ends with, as the cutter writes it. */
const ENDING = /\n*What's wrong or missing\?\s*$/;

/** The draft a playback came from, as text: its chunks without their question, without what the check found and what the interview didn't reach. */
const textOf = (chunks: readonly string[]): string =>
  chunks
    .filter((chunk) => !chunk.startsWith(FOUND) && !chunk.startsWith(UNREACHED))
    .map((chunk) => chunk.replace(ENDING, ''))
    .join('\n\n');

/** What the model is given: the brief with what makes each slot Clear, the open slots asked about with their questions, the rubrics, and the draft before. */
const draftingOf = ({ lenses }: Drafter, brief: Brief, due: Due): Drafting => {
  const clear = new Map(lenses.flatMap((lens) => [...lens.clear]));
  return {
    work: brief.work,
    size: brief.size,
    slots: brief.slots.map(({ slot, status, value }) => ({ id: slot.id, holds: slot.holds, clear: clear.get(slot.id) ?? '', status, value, lands: slot.lands })),
    open: due.open
      .filter((open) => open.asked.length > 0)
      .map(({ slot, asked }) => ({ slot: slot.id, asked: asked.map(({ id, text, recommended }) => ({ id, text, recommended })) })),
    rubric: lenses.map((lens) => lens.rubric).join('\n\n'),
    previous: due.previous === null ? null : textOf(due.previous),
    corrections: due.corrections.map(({ chunk, text, items }) => ({ chunk: due.previous?.[chunk] ?? '', text, items })),
    findings: [],
    sources: brief.findings.filter((finding) => finding.raised).map(({ slot, text, source }) => ({ slot, text, source })),
  };
};

/** What the asked question an open question names recommended, word for word, or null when it names none (D8 (lean-from-question)). */
const leanOf = ({ open }: Drafting, slot: string, from: string | null): string | null =>
  from === null ? null : (open.find((each) => each.slot === slot)?.asked.find((question) => question.id === from)?.recommended ?? null);

/** An item as the emitter takes it: what holds it, if anything, with every file it points at marked planned (D10 (pointers-new)). */
const itemOf = ({ heldBy, ...item }: Drafted['items'][number]): Draft['items'][number] =>
  heldBy === null || heldBy === undefined
    ? item
    : { ...item, heldBy: heldBy.map((holder) => (holder.kind === 'review' ? holder : { ...holder, planned: true })) };

/** The emitter's draft from the model's, each open question's lean taken from the brief and never from the model (C5 (open-not-guessed)). */
const draftOf = (name: string, drafted: Drafted, drafting: Drafting): Draft => ({
  name,
  intent: drafted.intent,
  items: drafted.items.map(itemOf),
  open: drafted.open.map(({ slot, slug, text, from }) => ({ slug, text, lean: leanOf(drafting, slot, from) })),
});

/** One draft: drafted, emitted, staged and checked. */
const once = async (drafter: Drafter, drafting: Drafting): Promise<Read<{ readonly text: string; readonly verdict: Verdict }>> => {
  const drafted = await drafter.models.draft(drafting);
  if (!drafted.ok) {
    return drafted;
  }
  const text = emitKeyframes(draftOf(drafter.name, drafted.value, drafting));
  if (!text.ok) {
    return { ok: false, problem: `the draft didn't emit: ${text.problem}` };
  }
  const dir = await drafter.store.stage(text.value);
  return dir.ok ? { ok: true, value: { text: text.value, verdict: await check(dir.value) } } : dir;
};

/** Whether a verdict lets the draft be accepted: checked, with no error and, under `--strict`, no warning. */
const clean = (verdict: Verdict): boolean => verdict.kind === 'checked' && verdict.exit === 0;

/** A count and its noun, such as "1 error" or "2 warnings". */
const counted = (count: number, noun: string): string => `${count} ${noun}${count === 1 ? '' : 's'}`;

/** Each error and warning a check found, a line each. Notes don't fail a check, so they're left out. */
const findingLines = ({ findings }: Extract<Verdict, { kind: 'checked' }>): readonly string[] =>
  findings
    .filter((finding) => finding.severity !== 'note')
    .map(({ line, severity, code, message }) => `- Line ${line}, ${severity} (${code}): ${message}`);

/** What a check found, as one line: "found 1 error and 0 warnings", or that it reached no verdict and why. */
const foundOf = (verdict: Verdict): string =>
  verdict.kind === 'no-verdict'
    ? `keyframes check reached no verdict on it: ${verdict.problem}`
    : `keyframes check found ${counted(verdict.errors, 'error')} and ${counted(verdict.warnings, 'warning')} in it`;

/** What a verdict that isn't clean found, as the lines a person reads in the playback. */
const foundLines = (verdict: Verdict): readonly string[] =>
  verdict.kind === 'no-verdict'
    ? [`This draft can't be accepted: ${foundOf(verdict)}.`]
    : [`This draft can't be accepted until each of these is settled: ${foundOf(verdict)}.`, '', ...findingLines(verdict)];

/** The chunks that play back what the check found, or none for a clean draft. */
const foundChunks = (verdict: Verdict): readonly string[] =>
  clean(verdict) ? [] : cutPlayback([FOUND, '', ...foundLines(verdict)].join('\n'));

/** The chunk that names each open slot no question asked about and what it holds, or none when every open slot was asked about. */
const unreachedChunks = ({ open }: Due): readonly string[] => {
  const unreached = open.filter((each) => each.asked.length === 0);
  return unreached.length === 0
    ? []
    : cutPlayback(
        [UNREACHED, '', 'The interview never asked about these, so the plan may be missing what they hold:', '', ...unreached.map(({ slot }) => `- ${slot.id}: ${slot.holds}`)].join('\n'),
      );
};

/**
 * Drafts the plan for the session as it stands, and gives the event the core takes: the draft cut
 * into playback chunks, with what the check found after them when it isn't clean, and last the open
 * slots the interview didn't reach, when there are any. A draft that fails its check goes back to
 * the model once, given the failing draft and the findings.
 */
export const draftPlan = async (drafter: Drafter, brief: Brief, due: Due): Promise<Read<Event>> => {
  const drafting = draftingOf(drafter, brief, due);
  const first = await once(drafter, drafting);
  if (!first.ok) {
    return first;
  }
  const { text, verdict } = first.value;
  const final =
    verdict.kind === 'checked' && verdict.exit === 1 ? await once(drafter, { ...drafting, previous: text, findings: verdict.findings }) : first;
  if (!final.ok) {
    return final;
  }
  const chunks = [...cutPlayback(final.value.text), ...foundChunks(final.value.verdict), ...unreachedChunks(due)];
  return { ok: true, value: { kind: 'drafted', chunks } };
};

/**
 * Accepts the staged draft: checks it again and copies it to the project's `keyframes.md` only when
 * the check is clean, giving the path it's at. A refusal says why: what the check found, or that a
 * `keyframes.md` is already there.
 */
export const acceptPlan = async (store: Store): Promise<Read<string>> => {
  const verdict = await check(store.staged);
  if (clean(verdict)) {
    return store.accept();
  }
  const findings = verdict.kind === 'checked' ? findingLines(verdict) : [];
  return { ok: false, problem: [`the draft can't be accepted: ${foundOf(verdict)}`, ...findings].join('\n') };
};
