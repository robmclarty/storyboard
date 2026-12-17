import { describe, expect, test } from 'vitest';

import { readSlot, replay, type Brief, type Entry, type Question, type Slot } from '../brief/index.js';
import { CAPS, PACING, schedule, score, type Pacing, type Scheduled } from '../scheduler.js';

type Status = Brief['slots'][number]['status'];
type Update = Extract<Entry, { kind: 'answered' }>['updates'][number];

const AT = '2026-10-28T10:00:00.000Z';

/** A slot of `lens`, read from a table row that lands in `lands`. */
const slot = (lens: string, id: string, impact: string, lands = 'Intent'): Slot => {
  const read = readSlot(lens, { id, holds: `What ${id} holds`, impact, lands });
  if (!read.ok) {
    throw new Error(read.problem);
  }
  return read.value;
};

/**
 * A slot on the board: its lens, id and impact, the status it's in, how many follow-up questions
 * have asked about it, none unless said, and what the last of them recommended.
 */
type Row = readonly [lens: string, id: string, impact: string, status: Status, asked?: number, recommended?: string];

/** The follow-up questions logged about a row's slot: `asked` of them, each recommending an answer, the last the row's. */
const followUps = ([, id, , , asked = 0, recommended]: Row): readonly Question[] =>
  Array.from({ length: asked }, (_, n) => ({
    id: `${id}-${n + 1}`,
    slots: [id],
    text: `What about ${id}?`,
    options: [],
    recommended: n === asked - 1 ? (recommended ?? `Something for ${id}.`) : `An earlier thought on ${id}.`,
  }));

/** Intake's questions, one for each list of slots, recommending nothing, as intake's do (C8 (broad-then-narrow)). */
const intakeQuestions = (about: readonly (readonly string[])[]): readonly Question[] =>
  about.map((slots, n) => ({ id: `intake-${n + 1}`, slots, text: `What about ${slots.join(' and ')}?`, options: [], recommended: null }));

/**
 * A brief whose board is `rows`, in order, with intake's questions about `intake`'s slots logged
 * first and then each row's follow-ups, so a slot's asked count and recommended default are what
 * the log would leave.
 */
const brief = (rows: readonly Row[], { intake = [] }: { readonly intake?: readonly (readonly string[])[] } = {}): Brief => {
  const questions = [...intakeQuestions(intake), ...rows.flatMap(followUps)];
  return {
    slots: rows.map(([lens, id, impact, status]) => {
      const about = questions.filter((question) => question.slots.includes(id));
      return {
        slot: slot(lens, id, impact),
        status,
        value: status === 'missing' ? [] : [`Something about ${id}.`],
        asked: about.length,
        recommended: about.findLast((question) => question.recommended !== null)?.recommended ?? null,
      };
    }),
    questions,
    work: null,
    size: null,
    findings: [],
    researched: false,
    researchNotes: [],
  };
};

/** What the scheduler picks for a brief, with the plan's pacing unless another is given. */
const next = (of: Brief, { done = false, pacing = PACING }: { readonly done?: boolean; readonly pacing?: Pacing } = {}): Scheduled =>
  schedule(of, { done, ...pacing });

/** A round: its lens and its slots, in order. */
const ask = (lens: string, ...slots: string[]): Scheduled => ({ kind: 'ask', lens, slots });

/** The plan's pacing with a lens cap no board here reaches, so the order within a lens shows on its own. */
const ROOMY: Pacing = { caps: { round: CAPS.round, lens: 99 }, threshold: 'clear' };

/** An update that leaves `id` Clear. */
const clear = (id: string): Update => ({ slot: id, status: 'clear', value: [`All about ${id}.`] });

describe('score', () => {
  test.each([
    ['3', 'missing', 3],
    ['3', 'partial', 1.5],
    ['3', 'clear', 0],
    ['2', 'missing', 2],
    ['2', 'partial', 1],
    ['2', 'clear', 0],
    ['1', 'missing', 1],
    ['1', 'partial', 0.5],
    ['1', 'clear', 0],
  ] as const)('asked about once, impact %s and %s score %d', (impact, status, expected) => {
    const [state] = brief([['frame', 'problem', impact, status, 1]]).slots;
    expect(state && score(state)).toBe(expected);
  });

  test.each([
    ['3', 'clear', 3],
    ['3', 'partial', 3],
    ['2', 'partial', 2],
    ['1', 'partial', 1],
    ['1', 'clear', 1],
  ] as const)('never asked about, impact %s and %s score %d, as Missing would (D17 (unasked-scores-missing))', (impact, status, expected) => {
    const [state] = brief([['frame', 'problem', impact, status]]).slots;
    expect(state && score(state)).toBe(expected);
  });
});

describe('schedule: the order within a lens', () => {
  test.each<readonly [string, readonly Row[], Scheduled]>([
    [
      'the highest score is asked first',
      [
        ['frame', 'a', '1', 'missing', 1],
        ['frame', 'b', '3', 'partial', 1],
        ['frame', 'c', '2', 'missing', 1],
        ['frame', 'd', '3', 'missing', 1],
      ],
      ask('frame', 'd', 'c', 'b', 'a'),
    ],
    [
      'equal scores keep the slot order',
      [
        ['frame', 'b', '2', 'missing', 1],
        ['frame', 'a', '2', 'missing', 1],
        ['frame', 'c', '3', 'partial', 1],
      ],
      ask('frame', 'b', 'a', 'c'),
    ],
    [
      'a slot never asked about outranks one asked before, whatever their scores above the floor (D2 (every-slot-once))',
      [
        ['frame', 'a', '3', 'missing', 1],
        ['frame', 'b', '1', 'partial'],
        ['frame', 'c', '3', 'partial', 2],
      ],
      ask('frame', 'b', 'a', 'c'),
    ],
    [
      'among the slots never asked about, the score orders them',
      [
        ['frame', 'a', '1', 'missing'],
        ['frame', 'b', '3', 'missing'],
        ['frame', 'c', '2', 'clear'],
      ],
      ask('frame', 'b', 'c', 'a'),
    ],
    [
      'a slot at the floor is worth asking, and one below it is not',
      [
        ['frame', 'a', '1', 'partial', 1],
        ['frame', 'b', '2', 'partial', 1],
        ['frame', 'c', '1', 'missing', 1],
        ['frame', 'd', '3', 'clear', 1],
      ],
      ask('frame', 'b', 'c'),
    ],
    [
      "a slot never asked about is worth asking whatever an aside left in it, so an impact-1 slot isn't skipped (D17 (unasked-scores-missing))",
      [
        ['frame', 'a', '1', 'partial'],
        ['frame', 'b', '1', 'clear'],
        ['frame', 'c', '3', 'clear', 1],
      ],
      ask('frame', 'a', 'b'),
    ],
    [
      'a round holds four questions at most',
      ['a', 'b', 'c', 'd', 'e', 'f'].map((id) => ['frame', id, '3', 'missing'] as const),
      ask('frame', 'a', 'b', 'c', 'd'),
    ],
  ])('%s', (_name, rows, expected) => {
    expect(next(brief(rows), { pacing: ROOMY })).toEqual(expected);
  });
});

/** The frame lens's six slots as the first live interview had them, each in `status`, prior-art the one intake never asks about. */
const frame = (status: Readonly<Partial<Record<string, Status>>> = {}): readonly Row[] => [
  ['frame', 'problem', '3', status['problem'] ?? 'partial'],
  ['frame', 'audience', '3', status['audience'] ?? 'clear'],
  ['frame', 'appetite', '2', status['appetite'] ?? 'clear'],
  ['frame', 'no-gos', '3', status['no-gos'] ?? 'clear'],
  ['frame', 'done', '3', status['done'] ?? 'clear'],
  ['frame', 'prior-art', '2', status['prior-art'] ?? 'partial'],
];

/** The intent lens's six slots, every one Missing and never asked about. */
const INTENT: readonly Row[] = [
  ['intent', 'principles', '3', 'missing'],
  ['intent', 'constraints', '2', 'missing'],
  ['intent', 'decisions', '3', 'missing'],
  ['intent', 'taste', '2', 'missing'],
  ['intent', 'questions', '2', 'missing'],
  ['intent', 'ideas', '1', 'missing'],
];

/** The slots intake's three questions ask about, as the frame lens has them. */
const INTAKE: readonly (readonly string[])[] = [['problem', 'audience'], ['done', 'appetite'], ['no-gos']];

/** A row asked about `asked` times by follow-ups. */
const askedAbout = (rows: readonly Row[], id: string, asked: number): readonly Row[] =>
  rows.map((row) => (row[1] === id ? ([row[0], row[1], row[2], row[3], asked] as const) : row));

/** The intent lens's first round: its four highest-impact slots, in slot order among equals. */
const INTENT_FIRST = ask('intent', 'principles', 'decisions', 'constraints', 'taste');

/** Three lenses: the first through, the second's one slot asked about and in `second`, the third's never asked about. */
const threeLenses = (second: Status): readonly Row[] => [
  ['frame', 'a', '3', 'clear', 1],
  ['intent', 'x', '3', second, 1],
  ['behavior', 'p', '3', 'missing'],
];

describe('schedule: which lens, after intake', () => {
  test.each<readonly [string, readonly Row[], Scheduled]>([
    [
      "the frame's follow-ups come first, though every intent slot is unasked and two carry impact 3: the slot intake never asked about, then the Partial one (D1 (frame-first), D2 (every-slot-once))",
      [...frame(), ...INTENT],
      ask('frame', 'prior-art', 'problem'),
    ],
    [
      'the frame holds the intent lens while an impact-3 slot is Partial, every slot asked about once (D15 (clear-threshold))',
      [...askedAbout(frame(), 'prior-art', 1), ...INTENT],
      ask('frame', 'problem', 'prior-art'),
    ],
    [
      'the frame holds it while a slot has never been asked about, every impact-3 slot Clear (D18 (whole-frame-first))',
      [...frame({ problem: 'clear' }), ...INTENT],
      ask('frame', 'prior-art'),
    ],
    [
      "the intent lens is asked once every frame slot has been asked about and the frame's impact-3 slots are Clear, its unasked slots before the frame's Partial ones",
      [...askedAbout(frame({ problem: 'clear', appetite: 'partial' }), 'prior-art', 1), ...INTENT],
      INTENT_FIRST,
    ],
    [
      'or once the frame is at its cap, however Partial it still is',
      [...askedAbout(frame(), 'problem', 6), ...INTENT],
      INTENT_FIRST,
    ],
  ])('%s', (_name, rows, expected) => {
    expect(next(brief(rows, { intake: INTAKE }))).toEqual(expected);
  });

  test('the threshold is an argument: at Partial, the wait ends once every impact-3 slot is Partial (D15 (clear-threshold))', () => {
    const of = brief([...askedAbout(frame(), 'prior-art', 1), ...INTENT], { intake: INTAKE });
    expect(next(of)).toEqual(ask('frame', 'problem', 'prior-art'));
    expect(next(of, { pacing: { caps: CAPS, threshold: 'partial' } })).toEqual(INTENT_FIRST);
  });

  test('the wait is about the lenses before, so the first lens never waits, and a third lens waits for both before it', () => {
    expect(next(brief(threeLenses('partial')))).toEqual(ask('intent', 'x'));
    expect(next(brief(threeLenses('clear')))).toEqual(ask('behavior', 'p'));
  });

  test('the lens order is the order the brief gives', () => {
    const rows: readonly Row[] = [
      ['intent', 'x', '2', 'missing'],
      ['frame', 'a', '2', 'missing'],
    ];
    expect(next(brief(rows))).toEqual(ask('intent', 'x'));
  });

  test('a round asks one lens, the one holding the top slot', () => {
    const rows: readonly Row[] = [
      ['frame', 'a', '3', 'clear', 1],
      ['frame', 'b', '2', 'partial', 1],
      ['intent', 'x', '3', 'missing'],
      ['intent', 'y', '1', 'missing'],
    ];
    expect(next(brief(rows))).toEqual(ask('intent', 'x', 'y'));
  });
});

describe('schedule: the caps', () => {
  const SIX: readonly Row[] = ['a', 'b', 'c', 'd', 'e', 'f'].map((id) => ['frame', id, '3', 'missing'] as const);
  const TWO_LENSES: readonly Row[] = [...SIX, ['intent', 'x', '1', 'missing']];

  /** The two lenses, the frame's first `count` slots asked about once each: `count` follow-ups against the frame's cap. */
  const followedUp = (count: number): readonly Row[] =>
    TWO_LENSES.map((row, index) => (index < count ? ([row[0], row[1], row[2], row[3], 1] as const) : row));

  test.each<readonly [string, readonly Row[], Scheduled]>([
    ['a lens with three follow-ups asked has room for four, since the round cap is the lower', followedUp(2), ask('frame', 'c', 'd', 'e', 'f')],
    ['a lens with five follow-ups asked has room for one', followedUp(5), ask('frame', 'f')],
    ['a lens asked six follow-ups is at its cap, and passed over for the next', followedUp(6), ask('intent', 'x')],
    ['a lens past its cap is passed over too', askedAbout(followedUp(6), 'a', 2), ask('intent', 'x')],
    ["another lens's questions don't count against this one", askedAbout(TWO_LENSES, 'x', 6), ask('frame', 'a', 'b', 'c', 'd')],
  ])('%s', (_name, rows, expected) => {
    expect(next(brief(rows))).toEqual(expected);
  });

  test("intake's three questions, the ones that recommend nothing, don't count against the frame's cap (D3 (six-a-lens))", () => {
    const of = brief(SIX, { intake: [['a'], ['b'], ['c']] });
    expect(of.slots.map((state) => state.asked)).toEqual([1, 1, 1, 0, 0, 0]);
    expect(next(of)).toEqual(ask('frame', 'd', 'e', 'f', 'a'));
  });

  test("six follow-ups after intake's three are the cap, so the frame is passed over at nine questions in all", () => {
    const of = brief(followedUp(6), { intake: [['a'], ['b'], ['c']] });
    expect(of.questions).toHaveLength(9);
    expect(next(of)).toEqual(ask('intent', 'x'));
  });

  test.each<readonly [string, Pacing['caps'], readonly Row[], readonly string[]]>([
    ['a smaller round cap', { round: 2, lens: 6 }, TWO_LENSES, ['a', 'b']],
    ['a larger round cap', { round: 6, lens: 10 }, TWO_LENSES, ['a', 'b', 'c', 'd', 'e', 'f']],
    ['a larger lens cap', { round: 4, lens: 7 }, followedUp(6), ['a']],
    ['a smaller lens cap', { round: 4, lens: 3 }, followedUp(1), ['b', 'c']],
  ])('both caps are arguments: %s', (_name, caps, rows, slots) => {
    expect(next(brief(rows), { pacing: { caps, threshold: 'clear' } })).toEqual(ask('frame', ...slots));
  });

  test('the plan sets four a round and six a lens, and waits for Clear', () => {
    expect(PACING).toEqual({ caps: { round: 4, lens: 6 }, threshold: 'clear' });
    expect(CAPS).toBe(PACING.caps);
  });
});

describe('schedule: when to draft', () => {
  test('once no slot scores at the floor', () => {
    const rows: readonly Row[] = [
      ['frame', 'a', '3', 'clear', 1],
      ['frame', 'b', '1', 'partial', 1],
      ['intent', 'x', '2', 'clear', 1],
    ];
    expect(next(brief(rows))).toMatchObject({ kind: 'draft' });
  });

  test('once the person has said done, however much is still worth asking, and whatever the frame still holds back', () => {
    expect(next(brief([...frame(), ...INTENT], { intake: INTAKE }), { done: true })).toMatchObject({ kind: 'draft' });
  });

  test('once every slot worth asking about is in a lens at its cap', () => {
    const rows: readonly Row[] = [
      ['frame', 'a', '3', 'missing', 6],
      ['intent', 'x', '3', 'partial', 6],
    ];
    expect(next(brief(rows))).toMatchObject({ kind: 'draft' });
  });

  test('every slot still open comes back as an open Question with the questions asked about it, never as its own section', () => {
    const rows: readonly Row[] = [
      ['frame', 'problem', '3', 'clear', 1],
      ['frame', 'appetite', '1', 'partial', 2, 'A weekend'],
      ['intent', 'decisions', '3', 'missing', 1, 'One SQLite file'],
      ['intent', 'taste', '1', 'missing'],
    ];
    const of = brief(rows, { intake: [['appetite', 'problem']] });
    const drafted = next(of, { done: true });
    expect(drafted.kind === 'draft' && drafted.open.map((open) => [open.section, open.slot.id, open.value, open.asked.map((question) => question.id)])).toEqual([
      ['questions', 'appetite', ['Something about appetite.'], ['intake-1', 'appetite-1', 'appetite-2']],
      ['questions', 'decisions', [], ['decisions-1']],
      ['questions', 'taste', [], []],
    ]);
  });

  test('a slot that lands in Decisions is still an open Question while it is open', () => {
    const of: Brief = {
      ...brief([]),
      slots: [{ slot: slot('intent', 'storage', '3', 'Decisions'), status: 'partial', value: ['Maybe SQLite.'], asked: 0, recommended: null }],
    };
    const drafted = next(of, { done: true });
    expect(drafted.kind === 'draft' && drafted.open.map((open) => [open.section, open.slot.lands])).toEqual([['questions', 'decisions']]);
  });

  test('a brief with every slot Clear and asked about drafts with no open Questions', () => {
    expect(next(brief([['frame', 'a', '3', 'clear', 1]]))).toEqual({ kind: 'draft', open: [] });
  });
});

describe('schedule over a whole session', () => {
  /** A round as the session walked it: its lens, and its slots in order. */
  type Round = readonly [lens: string, slots: readonly string[]];

  /**
   * Walks a session on `slots` from the entries in `log`: each round the scheduler picks is logged
   * as asked, every question recommending an answer, and answered with the updates `answer` gives
   * for it, until the scheduler drafts. Gives the rounds, and the draft's open Questions.
   */
  const walk = (
    slots: readonly Slot[],
    log: Entry[],
    answer: (round: number, picked: readonly string[]) => readonly Update[],
  ): { readonly rounds: readonly Round[]; readonly open: readonly string[] } => {
    const rounds: Round[] = [];
    for (let turn = 0; turn < 12; turn += 1) {
      const read = replay(slots, log);
      if (!read.ok) {
        throw new Error(read.problem);
      }
      const picked = schedule(read.value, { done: false, ...PACING });
      if (picked.kind === 'draft') {
        return { rounds, open: picked.open.map((open) => open.slot.id) };
      }
      rounds.push([picked.lens, picked.slots]);
      const questions = picked.slots.map((id) => ({ id: `q${log.length}-${id}`, slots: [id], text: 'Why?', options: [], recommended: 'Something.' }));
      log.push({ kind: 'asked', call: 1, at: AT, questions });
      const updates = answer(rounds.length, picked.slots);
      if (updates.length > 0) {
        log.push({ kind: 'answered', call: 1, at: AT, answers: [{ question: questions[0]?.id ?? '', text: 'Said.' }], updates });
      }
    }
    throw new Error('the session never drafted');
  };

  test('when nothing is ever answered, the frame is asked to its cap, which ends its wait, then the intent lens to its, and it drafts with every slot open', () => {
    const slots = ['frame', 'intent'].flatMap((lens) => ['a', 'b', 'c', 'd', 'e', 'f'].map((id) => slot(lens, `${lens}-${id}`, lens === 'frame' ? '3' : '2')));
    const { rounds, open } = walk(slots, [], () => []);
    expect(rounds).toEqual([
      ['frame', ['frame-a', 'frame-b', 'frame-c', 'frame-d']],
      ['frame', ['frame-e', 'frame-f']],
      ['intent', ['intent-a', 'intent-b', 'intent-c', 'intent-d']],
      ['intent', ['intent-e', 'intent-f']],
    ]);
    expect(open).toHaveLength(12);
  });

  test("after intake, the frame's follow-ups run until its impact-3 slots are Clear, then the intent lens's two rounds, then the draft", () => {
    const slots = [
      slot('frame', 'problem', '3'),
      slot('frame', 'audience', '3'),
      slot('frame', 'appetite', '2'),
      slot('frame', 'no-gos', '3', 'Constraints'),
      slot('frame', 'done', '3'),
      slot('frame', 'prior-art', '2'),
      slot('intent', 'principles', '3', 'Principles'),
      slot('intent', 'constraints', '2', 'Constraints'),
      slot('intent', 'decisions', '3', 'Decisions'),
      slot('intent', 'taste', '2', 'Taste'),
      slot('intent', 'questions', '2', 'Questions'),
      slot('intent', 'ideas', '1', 'Ideas'),
    ];
    const intake: Entry[] = [
      { kind: 'asked', call: 1, at: AT, questions: [...intakeQuestions(INTAKE)] },
      {
        kind: 'answered',
        call: 2,
        at: AT,
        answers: INTAKE.map((_, n) => ({ question: `intake-${n + 1}`, text: 'Said.' })),
        updates: [{ slot: 'problem', status: 'partial', value: ['Plans lose things.'] }, clear('audience'), clear('appetite'), clear('no-gos'), clear('done')],
      },
    ];
    const { rounds, open } = walk(slots, intake, (round, picked) =>
      // The first follow-up leaves the problem Partial still; the second clears it; every intent answer is Clear.
      picked.map((id) => (id === 'problem' && round === 1 ? { slot: id, status: 'partial', value: ['Plans lose what was said.'] } : clear(id))),
    );
    expect(rounds).toEqual([
      ['frame', ['prior-art', 'problem']],
      ['frame', ['problem']],
      ['intent', ['principles', 'decisions', 'constraints', 'taste']],
      ['intent', ['questions', 'ideas']],
    ]);
    expect(open).toEqual([]);
  });
});

/** A finding about the rivals slot, raised or not. */
const finding = (id: string, raised: boolean) => ({ id, slot: 'rivals', text: `What ${id} found.`, source: 'https://a.example/', raised });

describe('a slot research fills', () => {
  const rivals: Slot = { ...slot('research', 'rivals', '2', 'Intent'), found: true };
  /** The frame through, the rivals slot Partial after one question, and the intent lens never asked. */
  const of = (raised: readonly boolean[]): Brief => {
    const base = brief([
      ['frame', 'problem', '3', 'clear', 1],
      ['intent', 'principles', '2', 'missing'],
    ]);
    const [problem, principles] = base.slots;
    return {
      ...base,
      slots: [problem!, { slot: rivals, status: 'partial', value: ['Mine has no sync.'], asked: 1, recommended: 'Yes.' }, principles!],
      findings: raised.map((each, index) => finding(`competitive-${index + 1}`, each)),
      researched: true,
    };
  };

  test('is asked about again while a finding about it is still to be raised, once the never-asked slots are', () => {
    expect(next(of([true, false]), { pacing: ROOMY })).toEqual(ask('intent', 'principles'));
    const intentAsked: Brief = { ...of([true, false]), slots: of([true, false]).slots.map((state) => (state.slot.id === 'principles' ? { ...state, status: 'clear', value: ['Simple.'], asked: 1 } : state)) };
    expect(next(intentAsked, { pacing: ROOMY })).toEqual(ask('research', 'rivals'));
  });

  test('is never asked again once every finding about it is raised, however open it is', () => {
    const spent: Brief = { ...of([true, true]), slots: of([true, true]).slots.map((state) => (state.slot.id === 'principles' ? { ...state, status: 'clear', value: ['Simple.'], asked: 1 } : state)) };
    const drafted = next(spent, { pacing: ROOMY });
    expect(drafted.kind).toBe('draft');
    expect(drafted.kind === 'draft' && drafted.open.map((open) => open.slot.id)).toEqual(['rivals']);
  });
});
