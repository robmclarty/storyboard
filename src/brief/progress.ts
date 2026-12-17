import type { Brief } from './board.js';
import type { Entry } from './log.js';

// A checkpoint is a view of the brief. Nothing is inferred to make it sound complete.
const FRAME = [
  ['problem', 'Problem'], ['audience', 'Who'], ['makes', 'Result'], ['done', 'Success'],
  ['appetite', 'Budget'], ['no-gos', 'Limits'], ['scope', 'Outside scope'], ['prior-art', 'Starting point'],
] as const;

const shorten = (text: string): string => text.length > 140 ? `${text.slice(0, 137)}…` : text;

/** A reminder in the person's words before a complete round has been interpreted. */
export const lastSaved = (pending: Readonly<Record<string, string>>): string => {
  const last = Object.values(pending).at(-1);
  return last ? `Last answer · ${shorten(last.replace(/\s+/g, ' '))}` : '';
};

export const snapshot = (brief: Brief, compact = false): string => {
  const seen = new Set<string>();
  const missing: string[] = [];
  const lines = FRAME.flatMap(([id, label]) => {
    const slot = brief.slots.find((state) => state.slot.id === id);
    if (slot === undefined) {
      return [];
    }
    if (!compact && slot.status !== 'clear') {
      missing.push(label.toLowerCase());
    }
    const words = slot.value.filter((v) => !seen.has(v));
    for (const word of words) {
      seen.add(word);
    }
    return words.length ? [`  ${label} · ${shorten(words.join(' · ').replace(/\s+/g, ' '))}`] : [];
  });
  return ['Working brief', ...lines, ...(missing.length > 0 ? [`  Still open · ${missing.join(', ')}`] : [])].join('\n');
};

/** Counts are facts from the session. Only a person can say how annoying the session was. */
export const measures = (entries: readonly Entry[], brief: Brief) => {
  const rounds = entries.filter((e) => e.kind === 'answered');
  const answers = rounds.flatMap((e) => e.answers);
  const suggested = new Map(brief.questions.map((q) => [q.id, q.recommended]));
  const reviews = entries.filter((e) => e.kind === 'passed' || e.kind === 'corrected');
  const corrections = reviews.filter((e) => e.kind === 'corrected').length;
  const start = entries[0]?.at;
  const elapsed = (kind: 'drafted' | 'accepted') => {
    const end = entries.find((e) => e.kind === kind)?.at;
    const ms = start && end ? Date.parse(end) - Date.parse(start) : Number.NaN;
    return Number.isFinite(ms) && ms >= 0 ? Math.round(ms / 1000) : null;
  };
  return {
    rounds: rounds.length,
    offered: brief.questions.length,
    answered: answers.length,
    matchesRecommendation: answers.filter((a) => suggested.get(a.question) === a.text).length,
    roundsWithoutUpdates: rounds.filter((e) => !e.updates.length).length,
    clear: brief.slots.filter((s) => s.status === 'clear').length,
    slots: brief.slots.length,
    drafts: entries.filter((e) => e.kind === 'drafted').length,
    reviewed: reviews.length, corrections,
    correctionRate: reviews.length === 0 ? null : corrections / reviews.length,
    secondsToDraft: elapsed('drafted'), secondsToAccept: elapsed('accepted'),
  };
};
