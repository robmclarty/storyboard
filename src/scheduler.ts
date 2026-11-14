import type { Brief, Question, Slot } from './brief/index.js';

// The scheduler picks what to ask next, or says it's time to draft. It's the plain scheduler of
// D13 (fixed-weights), a slot's score its impact times how uncertain the brief is about it, with
// the three rules the first live interview asked for: a lens waits for the lenses before it
// (D1 (frame-first)), every slot is asked about once before any is asked twice
// (D2 (every-slot-once)), and a slot nobody has asked about counts as Missing whatever an aside
// left in it (D17 (unasked-scores-missing)). A slot research fills is worth asking about only
// while a finding about it is still to be raised, since its questions are about what was found.

type SlotState = Brief['slots'][number];
type Status = SlotState['status'];

/** The most questions one round holds, and the most follow-ups a lens is asked in all (C9 (caps)). */
export type Caps = { readonly round: number; readonly lens: number };

/** How far a lens's impact-3 slots have to get before the lens after it is asked (D15 (clear-threshold)). */
export type Threshold = Exclude<Status, 'missing'>;

/** How the interview is paced: the two caps, and the wait's threshold, all three arguments so the flow can turn them. */
export type Pacing = { readonly caps: Caps; readonly threshold: Threshold };

/** The caps the plan sets: four questions a round and six a lens, intake's three uncounted (D3 (six-a-lens)). */
export const CAPS: Caps = { round: 4, lens: 6 };

/** The pacing the plan sets: the caps, and a wait that ends once the frame's impact-3 slots are Clear. */
export const PACING: Pacing = { caps: CAPS, threshold: 'clear' };

/** How uncertain the brief is about a slot in each status. */
const UNCERTAINTY: Readonly<Record<Status, number>> = { clear: 0, partial: 0.5, missing: 1 };

/** How far along a slot is, for the threshold: Missing, then Partial, then Clear. */
const RANK: Readonly<Record<Status, number>> = { missing: 0, partial: 1, clear: 2 };

/** The score a slot needs to be worth a question. */
const FLOOR = 1;

/**
 * A slot's score: its impact, 1 to 3, times its uncertainty, 0 for Clear, ½ for Partial and 1 for
 * Missing. A slot no question has asked about is as uncertain as a Missing one, whatever an aside
 * left in it, since what the person hasn't been asked is uncertain (D17 (unasked-scores-missing)).
 */
export const score = (state: SlotState): number => state.slot.impact * (state.asked === 0 ? 1 : UNCERTAINTY[state.status]);

/**
 * A slot still open when the scheduler answers "draft", with the questions asked about it. The
 * draft asks it as an open Question, with the lean of the question it answers, only when it was
 * asked, and names it as one the interview didn't reach when it wasn't, whichever section the slot
 * itself lands in, so it's never a guessed Decision (C5 (open-not-guessed), D8 (lean-from-question),
 * D9 (unasked-stays-open)).
 */
export type OpenQuestion = {
  readonly section: 'questions';
  readonly slot: Slot;
  /** What the brief knows of it so far, which is nothing while it's Missing. */
  readonly value: readonly string[];
  /** Every question asked about it, intake's among them, in the order they were asked, and none when it was never asked. */
  readonly asked: readonly Question[];
};

/** What comes next: a round about one lens's slots, highest score first, or the draft. */
export type Scheduled =
  | { readonly kind: 'ask'; readonly lens: string; readonly slots: readonly string[] }
  | { readonly kind: 'draft'; readonly open: readonly OpenQuestion[] };

/**
 * How many follow-up questions each lens has been asked: each counts once, against its slots'
 * lens. Intake's questions are the ones that recommend nothing, and they don't count (D3 (six-a-lens)).
 */
const askedByLens = (brief: Brief): ReadonlyMap<string, number> => {
  const lensOf = new Map(brief.slots.map((state) => [state.slot.id, state.slot.lens]));
  const asked = new Map<string, number>();
  for (const question of brief.questions) {
    const lens = lensOf.get(question.slots[0] ?? '');
    if (lens !== undefined && question.recommended !== null) {
      asked.set(lens, (asked.get(lens) ?? 0) + 1);
    }
  }
  return asked;
};

/**
 * Whether a lens's broad pass is over: every slot of it has been asked about at least once, and
 * every impact-3 slot has reached the threshold (D18 (whole-frame-first), D15 (clear-threshold)).
 */
const passed = (slots: readonly SlotState[], threshold: Threshold): boolean =>
  slots.every((state) => state.asked > 0 && (state.slot.impact < 3 || RANK[state.status] >= RANK[threshold]));

/** Every slot that isn't Clear, in the board's order, as an open Question with the questions asked about it. */
const openQuestions = (brief: Brief): readonly OpenQuestion[] =>
  brief.slots
    .filter((state) => state.status !== 'clear')
    .map(({ slot, value }) => ({ section: 'questions', slot, value, asked: brief.questions.filter((question) => question.slots.includes(slot.id)) }));

/** Whether a slot has something left to ask: always, unless research fills it and every finding about it has been raised. */
const askable = (brief: Brief, state: SlotState): boolean =>
  state.slot.found !== true || brief.findings.some((finding) => finding.slot === state.slot.id && !finding.raised);

/**
 * Picks the next round, or the draft. A lens is ready to be asked once every lens before it is
 * through: its broad pass is over, or it's at its cap (D1 (frame-first)). The round asks about one
 * ready lens, the one holding the top slot: among the slots worth asking about, one no question
 * has asked about yet outranks one asked before (D2 (every-slot-once)), then the score orders
 * them, with ties broken by lens order, then slot order, both as the brief gives them. It holds
 * that lens's slots worth asking about, in that order, one question each, up to the round's cap
 * and what's left of the lens's. Once the person has said done, or no slot in a ready lens under
 * its cap is worth asking about, it answers "draft" with every slot still open.
 */
export const schedule = (brief: Brief, { done, caps, threshold }: { readonly done: boolean } & Pacing): Scheduled => {
  const lenses = [...new Set(brief.slots.map((state) => state.slot.lens))];
  const asked = askedByLens(brief);
  const room = (lens: string): number => Math.min(caps.round, caps.lens - (asked.get(lens) ?? 0));
  const through = (lens: string): boolean =>
    (asked.get(lens) ?? 0) >= caps.lens || passed(brief.slots.filter((state) => state.slot.lens === lens), threshold);
  const ready = lenses.map((_, index) => lenses.slice(0, index).every(through));
  const worth = brief.slots
    .map((state, order) => ({ state, order, lens: lenses.indexOf(state.slot.lens), score: score(state) }))
    .filter((each) => !done && each.score >= FLOOR && room(each.state.slot.lens) > 0 && ready[each.lens] === true && askable(brief, each.state))
    .toSorted((a, b) => Number(a.state.asked > 0) - Number(b.state.asked > 0) || b.score - a.score || a.lens - b.lens || a.order - b.order);
  const top = worth[0];
  if (top === undefined) {
    return { kind: 'draft', open: openQuestions(brief) };
  }
  const lens = top.state.slot.lens;
  return {
    kind: 'ask',
    lens,
    slots: worth
      .filter((each) => each.state.slot.lens === lens)
      .slice(0, room(lens))
      .map((each) => each.state.slot.id),
  };
};
