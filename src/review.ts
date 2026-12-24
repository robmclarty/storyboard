import { z } from 'zod';

import { behaviorSpec } from './adapters.js';
import { lastSaved, measures, snapshot, type Entry, type Read } from './brief/index.js';
import { withoutPartEntries } from './emit/index.js';
import { previewPlan, type Preview } from './draft.js';
import { loadSession } from './flow.js';
import { LENSES, loadLenses } from './lens.js';
import { savedRound, type Store } from './store.js';
import type { Session } from './turn.js';

type Key = { readonly project: string; readonly slug: string };
const refuse = (problem: string): Read<never> => ({ ok: false, problem });

/** Local snapshots are scratch work. A corrupt one must never be submitted as an answer. */
const parse = (text: string): unknown => {
  try {
    const value: unknown = JSON.parse(text);
    return value;
  } catch {
    return null;
  }
};

const answers = z.record(z.string(), z.string().trim().min(1));

const rating = z.object({
  annoyance: z.number().int().min(1).max(5), at: z.string(), stage: z.string(), note: z.string().optional(),
  lens: z.string().optional(), round: z.number().optional(),
});

export const rate = async (key: Key, score: string, note: string | undefined, at: string, stage?: 'spec'): Promise<Read<string>> => {
  if (!/^[1-5]$/.test(score)) return refuse('Rate annoyance from 1 (frictionless) to 5 (very annoying).');
  const loaded = await loadSession(key);
  if (!loaded.ok) return loaded;
  const { session, store } = loaded.value;
  if (!session.entries.length) return refuse('There is no interview to rate yet.');
  const slot = session.phase.pending[0]?.slots[0];
  const lens = session.brief.slots.find((s) => s.slot.id === slot)?.slot.lens;
  const round = session.entries.filter((entry) => entry.kind === 'asked').length;
  const record = { annoyance: Number(score), note, at, stage: stage ?? session.next.kind, lens, round };
  const saved = await store.save('feedback.jsonl', `${JSON.stringify(record)}\n`);
  return saved.ok ? { ok: true, value: 'Rating saved locally.' } : saved;
};

const nextStep = (next: Session['next'], saved: number, quick: boolean): string => {
  switch (next.kind) {
    case 'answer': {
      const waiting = next.questions[saved];
      const count = `${saved} of ${next.questions.length} answers saved`;
      if (!waiting) return `${count} · Resume to process this round.`;
      return `${quick ? 'Quick interview' : 'This round'} · ${count}\nNext · ${waiting.text}`;
    }
    case 'research': return 'Next · Check the brief and choose whether to search.';
    case 'play': return 'Next · Review the draft.';
    case 'accept': return 'Next · Accept the plan or say what to change.';
    case 'accepted': return 'Plan accepted · keyframes.md';
    case 'no-planner': return 'No plan needed for this change.';
    case 'draft': return 'Next · Prepare the draft.';
    default: return 'Resume the interview to continue.';
  }
};

/**
 * What the person has said so far, in order and in their own words, each beside its question. An
 * answer isn't `sent` while its round still waits, so a front end that reopens a session can show
 * it without reading the log, and knows what a submitted round would carry.
 */
const saidSoFar = (entries: readonly Entry[], pending: Readonly<Record<string, string>>) => {
  const asked = new Map(entries.flatMap((entry) => (entry.kind === 'asked' ? entry.questions.map(({ id, text }) => [id, text] as const) : [])));
  const said = (id: string, text: string, sent: boolean) => ({ id, question: asked.get(id) ?? '', text, sent });
  return [
    ...entries.flatMap((entry) => (entry.kind === 'answered' ? entry.answers.map(({ question, text }) => said(question, text, true)) : [])),
    ...Object.entries(pending).map(([id, text]) => said(id, text, false)),
  ];
};

export const status = async (key: Key) => {
  const loaded = await loadSession(key);
  if (!loaded.ok) return loaded;
  const { store, session: { brief, next, entries } } = loaded.value;
  if (!entries.length) return refuse('No session yet. Start with storyboard turn.');
  const feedback = await store.read('feedback.jsonl');
  if (!feedback.ok) return feedback;
  const ratings = z.array(rating).safeParse(feedback.value.split('\n').filter(Boolean).map(parse));
  if (!ratings.success) return refuse('Could not read feedback.jsonl.');
  const pending = await savedRound(store, next.kind === 'answer' ? next.questions.map((q) => q.id) : []);
  if (!pending.ok) return pending;
  const quick = entries[0]?.kind === 'asked' && entries[0].quick === true;
  const summary = snapshot(brief, quick || brief.size === null);
  const metrics = measures(entries, brief);
  const saved = Object.keys(pending.value).length;
  const latest = ratings.data.at(-1)?.annoyance;
  const text = [
    ...(metrics.rounds && summary.includes('\n') ? [summary] : []), ...brief.researchNotes,
    ...(saved ? [lastSaved(pending.value)] : []),
    nextStep(next, saved, quick),
    ...(metrics.drafts ? [`Answers · ${metrics.answered}   Drafts · ${metrics.drafts}   Corrections · ${metrics.corrections}`] : []),
    latest ? `Annoyance · ${latest}/5` : 'Optional · storyboard rate 1–5 (frictionless to very annoying)',
  ].join('\n');
  return { ok: true as const, value: { text, details: { summary, next: next.kind, quick, saved, answers: saidSoFar(entries, pending.value), metrics, ratings: ratings.data, research: brief.researchNotes } } };
};

/**
 * Why an accepted plan can't be shown again. Storyboard Studio says the same words when it exports
 * (`Idea+Export.swift`), so a person reads one reason wherever they ask.
 */
const ACCEPTED = {
  changed: 'keyframes.md has changed since it was accepted.',
  missing: 'keyframes.md is no longer in the project.',
  unsaved: 'This plan was accepted by an older version of storyboard, which kept no copy of it to compare keyframes.md with.',
  staged: 'The staged copy of the accepted plan has changed, so its check cannot be shown.',
} as const;

/**
 * An accepted plan, shown again only while the published `keyframes.md` is still the exact bytes
 * that were accepted, and the staged copy its check reads is those bytes too. The published file is
 * read again once the check has run, since that takes a moment.
 */
const previewAccepted = async (store: Store, plan: string | undefined): Promise<Read<Preview>> => {
  if (plan === undefined) return refuse(ACCEPTED.unsaved);
  const before = await store.published(plan);
  if (before !== 'same') return refuse(ACCEPTED[before]);
  const shown = await previewPlan(store, plan);
  if (!shown.ok) return refuse(ACCEPTED.staged);
  const after = await store.published(plan);
  if (after !== 'same') return refuse(ACCEPTED[after]);
  // The check read the staged copy while it ran, so the verdict is about these bytes only if they're still there.
  return (await store.preview(plan)).ok ? shown : refuse(ACCEPTED.staged);
};

/** A preview, and whether it's of the plan that was already accepted rather than one waiting to be. */
type Previewed = { readonly preview: Preview; readonly accepted: boolean };

/**
 * The staged plan as an accept would write it, once the playback has ended with nothing corrected,
 * or the accepted plan as it was published. A front end shows this, then accepts with its revision.
 * It never advances the session, contacts a model or writes a file.
 */
export const previewStaged = async (key: Key): Promise<Read<Previewed>> => {
  const loaded = await loadSession(key);
  if (!loaded.ok) return loaded;
  const { store, session: { next, phase } } = loaded.value;
  const accepted = next.kind === 'accepted';
  if (!accepted && next.kind !== 'accept') {
    return refuse(`there's no reviewed draft to preview: the playback has to end with nothing corrected, and the session is at ${next.kind}`);
  }
  const shown = accepted ? await previewAccepted(store, phase.draft?.plan) : await previewPlan(store, phase.draft?.plan);
  return shown.ok ? { ok: true, value: { preview: shown.value, accepted } } : shown;
};

type Pass = {
  readonly session: Session;
  readonly store: Store;
  readonly accept: boolean;
  readonly ask?: (prompt: string) => Promise<string | null>;
};

/** Optional second pass. Answers are local, editable before publication, and never interpreted by a model. */
export const spec = async ({ session, store, accept, ask }: Pass): Promise<Read<string>> => {
  if (!session.phase.accepted) return refuse('Accept the plan before drafting its spec.');
  const plan = session.phase.draft?.plan;
  if (!plan) return refuse('This older session has no saved plan text for a spec.');
  if (!(await store.matchesRoot(plan, withoutPartEntries))) return refuse('The published root plan must match the accepted plan before drafting or publishing a spec.');
  const lenses = await loadLenses(LENSES, ['behavior']);
  if (!lenses.ok) return lenses;
  const bank = lenses.value[0]?.questions ?? [];
  const prior = await store.read('behavior.json');
  if (!prior.ok) return prior;
  const parsed = answers.safeParse(parse(prior.value || '{}'));
  if (!parsed.success) return refuse('Could not read behavior.json.');
  const values = parsed.data;
  if (ask) {
    for (const gap of behaviorSpec(plan, values, bank).gaps) {
      const answer = await ask(`${gap.text} Enter leaves it open: `);
      if (answer === null || answer === '/pause') break;
      if (answer.trim()) {
        values[gap.id] = answer.trim();
        const saved = await store.save('behavior.json', JSON.stringify(values));
        if (!saved.ok) return saved;
      }
    }
  }
  const { spec: text } = behaviorSpec(plan, values, bank);
  if (accept) {
    const preview = await store.read('spec.md');
    if (!preview.ok) return preview;
    if (preview.value !== text) return refuse('Preview the current spec with storyboard spec before accepting.');
    return store.publishSpec(text);
  }
  const staged = await store.save('spec.md', text);
  return staged.ok ? { ok: true, value: text } : staged;
};
