import { createHash } from 'node:crypto';

import type { Brief, Read } from './brief/index.js';
import { cutChanges, cutPlayback, emitKeyframes, sourceRows, unheldConstraints, type Draft } from './emit/index.js';
import { check, type Finding, type Verdict } from './keyframes.js';
import type { Lens } from './lens.js';
import type { Drafted, Drafting, Models } from './models/index.js';
import type { Store } from './store.js';
import type { Event, Next } from './turn.js';

// Drafting: the frontier model writes the plan as data, the core's emitter writes the file, the
// store stages it, and `keyframes check --strict` reads it there (D2 (draft-as-data), D3
// (staged-draft)). A draft that fails goes back to the model once with the findings, and whatever
// still fails is played back as a chunk of its own, never hidden (D4 (clean-to-accept)). A drafted
// Constraint with no `held-by:` is listed in a chunk that asks what holds it, since `keyframes
// check` passes an unlinked constraint and nothing else would ask: the first live interview with
// research was accepted at `constraints 4 · 4 unlinked`, three of the four from no-gos, which no
// bank question asks a test for, and the second keyframes redraft recorded the same. The model
// is offered only the open slots the interview asked about, and an open slot it never asked about
// is named in a last chunk of its own, so the person can add to it (D9 (unasked-stays-open)). Every
// file a draft points at is marked `(new)`, since the draft reads nothing of the project, and the
// staged draft is checked where nothing resolves (D10 (pointers-new), C10 (draft-blind)).
// Accepting checks the staged draft again and copies it only when it's clean (C4 (write-on-accept)).
// A front end that shows the staged plan before its accept previews it, which writes nothing, and
// sends back the revision it showed. The accept publishes those exact bytes or refuses, so a plan
// another client changed in between is never published on the strength of an older review.

/** What a draft is drafted for. */
type Due = Extract<Next, { kind: 'draft' }>;

/** What drafting needs: the models, the session's store, the plan's name and the lenses. */
export type Drafter = {
  readonly models: Models;
  readonly store: Store;
  readonly confirmed?: Drafting['confirmed'];
  /** The plan's name, its title in `keyframes.md`. */
  readonly name: string;
  readonly lenses: readonly Lens[];
};

/** The heading of the chunk that plays back what `keyframes check` found. */
const FOUND = '## What keyframes check found';

/** The heading of the chunk that asks what holds each Constraint nothing holds. */
const UNHELD = '## Constraints nothing holds';

/** The heading of the chunk that names the open slots no question asked about. */
const UNREACHED = "## What the interview didn't reach";

const SOURCES = '## Sources in this draft';

/** The question every playback chunk ends with, as the cutter writes it. */
const ENDING = /\n*What's wrong or missing\?\s*$/;

/** The headings of the chunks that aren't the draft's own text. */
const ASIDES = [FOUND, UNHELD, UNREACHED, SOURCES];

/** Reconstruct the previous plan for logs from before the full text was stored. */
const textOf = (chunks: readonly string[]): string =>
  chunks
    .filter((chunk) => !ASIDES.some((heading) => chunk.startsWith(heading)))
    .map((chunk) => chunk.replace(ENDING, ''))
    .join('\n\n');

/** What the model is given: the brief with what makes each slot Clear, the open slots asked about with their questions, the rubrics, and the draft before. */
const draftingOf = ({ lenses, confirmed }: Drafter, brief: Brief, due: Due): Drafting => {
  const clear = new Map(lenses.flatMap((lens) => [...lens.clear]));
  return {
    ...(due.quick ? { quick: true } : {}),
    ...(confirmed?.length ? { confirmed } : {}),
    work: brief.work,
    size: brief.size,
    slots: brief.slots.map(({ slot, status, value }) => ({ id: slot.id, holds: slot.holds, clear: clear.get(slot.id) ?? '', status, value, lands: slot.lands })),
    open: due.open
      .filter((open) => open.asked.length > 0)
      .map(({ slot, asked }) => ({ slot: slot.id, asked: asked.map(({ id, text, recommended }) => ({ id, text, recommended })) })),
    rubric: lenses.map((lens) => lens.rubric).join('\n\n'),
    previous: due.plan ?? (due.previous === null ? null : textOf(due.previous)),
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

type Rows = ReturnType<typeof sourceRows>;

/** One draft: drafted, emitted, staged and checked, with the Constraints in it that nothing holds. */
const once = async (
  drafter: Drafter,
  drafting: Drafting,
): Promise<Read<{ readonly text: string; readonly verdict: Verdict; readonly unheld: readonly string[]; readonly rows: Rows }>> => {
  const drafted = await drafter.models.draft(drafting);
  if (!drafted.ok) {
    return drafted;
  }
  const draft = draftOf(drafter.name, drafted.value, drafting);
  const text = emitKeyframes(draft);
  if (!text.ok) {
    return { ok: false, problem: `the draft didn't emit: ${text.problem}` };
  }
  const dir = await drafter.store.stage(text.value);
  if (!dir.ok) return dir;
  const rows = sourceRows(draft, drafting.confirmed?.map(({ source }) => source) ?? []);
  return { ok: true, value: { text: text.value, verdict: await check(dir.value), unheld: unheldConstraints(draft), rows } };
};

/** Preserve the local survey. Only the table from the latest draft goes at the end. */
const recordSources = async (store: Store, rows: Rows): Promise<Read<readonly string[]>> => {
  if (rows.length === 0) return { ok: true, value: [] };
  const prior = await store.read('sources.md');
  if (!prior.ok) return prior;
  const survey = prior.value.split(`\n${SOURCES}\n`)[0]?.trimEnd() ?? '';
  const entries = rows.map(({ source, ids }) => ({
    source: source.replaceAll('|', '\\|').replaceAll('<', '&lt;'),
    plan: ids.length === 0 ? 'Unmapped' : ids.join(', '),
  }));
  const table = [
    survey, '', SOURCES, '', '| Selected source | Plan items |', '| --- | --- |',
    ...entries.map(({ source, plan }) => `| ${source} | ${plan} |`), '',
  ].join('\n');
  const saved = await store.save('sources.md', table);
  if (!saved.ok) return saved;
  const lines = entries.map(({ source, plan }) => `- ${plan} · ${source}`);
  return { ok: true, value: cutPlayback([SOURCES, '', ...lines].join('\n')) };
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

/**
 * The chunk that lists each Constraint nothing holds and asks what would, or none when each is held.
 * Its text says only which constraints they are, so a redraft that leaves the list as it was leaves
 * the chunk as it was, and a chunk that didn't change isn't played again: once passed, it comes
 * back only when the list changes. The ask comes before the list, so a list cut over several
 * chunks still opens with it.
 */
const unheldChunks = (unheld: readonly string[], quick = false): readonly string[] =>
  unheld.length === 0
    ? []
    : cutPlayback(
        [
          UNHELD,
          '',
          ...(quick
            ? ['Name a test and its file, say who checks these in review, or pass.']
            : [
                'No test holds these, and nobody has said a person checks them in review. For each, say which',
                'test could hold it, what the test would be called and where it would live, or that a person',
                'checks it. A blank reply leaves them as they are.',
              ]),
          '',
          ...unheld.map((constraint) => `- ${constraint}`),
        ].join('\n'),
      );

/** The chunk that names each open slot no question asked about and what it holds, or none when every open slot was asked about. */
const unreachedChunks = ({ open, quick }: Due): readonly string[] => {
  const unreached = open.filter((each) => each.asked.length === 0);
  if (unreached.length === 0) {
    return [];
  }
  if (quick) {
    const names = new Map([['makes', 'the output'], ['prior-art', 'prior work'], ['taste', 'style'], ['questions', 'open questions']]);
    const topics = unreached.map(({ slot }) => names.get(slot.id) ?? slot.id.replaceAll('-', ' ')).join(', ');
    return cutPlayback(`${UNREACHED}\n\nWe skipped ${topics}.\nAdd anything essential now, or pass.`);
  }
  return cutPlayback(
    [UNREACHED, '', 'The interview never asked about these, so the plan may be missing what they hold:', '', ...unreached.map(({ slot }) => `- ${slot.id}: ${slot.holds}`)].join('\n'),
  );
};

/**
 * Keep the final plan separately from what the person reviews. On a redraft they see only
 * changes to the plan and fresh prompts. Compare with the last reviewed plan even when this
 * draft failed its first check and went back to the model to fix the findings.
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
  const plan = final.value.text;
  const trace = await recordSources(drafter.store, final.value.rows);
  if (!trace.ok) return trace;
  const asides = [...foundChunks(final.value.verdict), ...trace.value, ...unheldChunks(final.value.unheld, due.quick), ...unreachedChunks(due)];
  const before = due.asides ?? due.previous ?? [];
  // In quick mode a complete short plan fits on one screen. Keep long plans, review notes
  // and subsequent changes in their own bounded chunks.
  const initialChunks = due.quick && plan.trim().split('\n').length <= 22
    ? [`${plan.trimEnd()}\n\nWhat's wrong or missing?`]
    : cutPlayback(plan);
  const changes = drafting.previous === null ? initialChunks : cutChanges(drafting.previous, plan);
  const review = [...changes, ...asides.filter((chunk) => !before.includes(chunk))];
  const chunks = review.length === 0 ? cutPlayback('## No changes\n\nThe draft stayed the same. Rephrase your edit or pass to keep it.') : review;
  return { ok: true, value: { kind: 'drafted', plan, asides, chunks } };
};

/** Names one exact plan: the SHA-256 of its text. */
const revisionOf = (text: string): string => createHash('sha256').update(text).digest('hex');

/** The staged plan as it would be published, for a person to read before they accept it. */
export type Preview = {
  /** Names this exact text. An accept sent with it publishes this text or refuses. */
  readonly revision: string;
  /** Where an accept would write it. */
  readonly path: string;
  /** Whether something is already at `path`, which an accept never writes over. */
  readonly exists: boolean;
  /** The staged text, whole and as it would be written. */
  readonly text: string;
  readonly check: {
    /** Only a plan that passed can be accepted. An unavailable check reached no verdict, so it isn't a pass. */
    readonly verdict: 'passed' | 'failed' | 'unavailable';
    /** Why it didn't pass, or null when it did. */
    readonly problem: string | null;
    readonly findings: readonly Finding[];
  };
};

/**
 * Gives the staged plan, its destination and what `keyframes check --strict` makes of it now. The
 * staged file has to be the text the log says was reviewed, where the log has it. It writes nothing.
 */
export const previewPlan = async (store: Store, reviewed?: string): Promise<Read<Preview>> => {
  const staged = await store.preview(reviewed);
  if (!staged.ok) {
    return staged;
  }
  const verdict = await check(store.staged);
  const unclean = verdict.kind === 'no-verdict' ? 'unavailable' : 'failed';
  return {
    ok: true,
    value: {
      revision: revisionOf(staged.value.text),
      ...staged.value,
      check: {
        verdict: clean(verdict) ? 'passed' : unclean,
        problem: clean(verdict) ? null : foundOf(verdict),
        findings: verdict.kind === 'checked' ? verdict.findings : [],
      },
    },
  };
};

/**
 * The text an accept is about: what the log says was reviewed, which only an older log leaves out.
 * An accept that names the revision a preview showed is refused when the text isn't that one.
 */
export const reviewedText = async (store: Store, reviewed: string | undefined, revision: string | undefined): Promise<Read<string | undefined>> => {
  if (revision === undefined) {
    return { ok: true, value: reviewed };
  }
  const staged = reviewed === undefined ? await store.preview() : undefined;
  const text = staged?.ok === true ? staged.value.text : reviewed;
  return text !== undefined && revisionOf(text) === revision
    ? { ok: true, value: text }
    : { ok: false, problem: 'The plan is no longer the one you reviewed, so nothing was written. Preview it and review it again.' };
};

/**
 * Accepts the staged draft: checks it again and copies it to the project's `keyframes.md` only when
 * the check is clean and it still matches the reviewed bytes where the log has them. `entries` is
 * how many entries the session was loaded from: once the log holds more, another client has moved
 * the session on, and nothing is written.
 */
export const acceptPlan = async (store: Store, entries: number, expected?: string): Promise<Read<string>> => {
  const verdict = await check(store.staged);
  if (!clean(verdict)) {
    const findings = verdict.kind === 'checked' ? findingLines(verdict) : [];
    return { ok: false, problem: [`the draft can't be accepted: ${foundOf(verdict)}`, ...findings].join('\n') };
  }
  return (await store.holds(entries))
    ? store.accept(expected)
    : { ok: false, problem: 'The session moved on while the draft was being checked, so nothing was written. Review it again.' };
};
