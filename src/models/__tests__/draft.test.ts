import { describe, expect, test } from 'vitest';

import type { Drafted, Drafting } from '../index.js';
import { FRONTIER, offline, problemOf, stubModels, valueOf } from './stub.js';

offline();

const INPUT: Drafting = {
  work: 'product',
  size: 'small',
  slots: [
    { id: 'problem', holds: 'The problem it solves', clear: 'Who, today, and why not.', status: 'clear', value: ['Notes get lost.'], lands: 'intent' },
    { id: 'decisions', holds: 'Calls already made', clear: 'What, against what, why.', status: 'clear', value: ['SQLite over files: one file to back up.'], lands: 'decisions' },
    { id: 'taste', holds: 'How it should feel', clear: 'Words someone could act on.', status: 'partial', value: ['Quiet.'], lands: 'taste' },
  ],
  open: [
    {
      slot: 'taste',
      asked: [
        { id: 'intake-2', text: 'What should it feel like?', recommended: null },
        { id: 'taste-1', text: 'Which word fits how it should feel?', recommended: 'Quiet' },
      ],
    },
  ],
  rubric: '# Intent: rubric\n\nA good item picks a side.',
  previous: null,
  corrections: [],
  findings: [],
  sources: [],
};

const DRAFTED: Drafted = {
  intent: 'Inkwell keeps one person’s notes where they can find them.',
  items: [{ section: 'decisions', slug: 'sqlite', text: 'Notes live in one SQLite file.', because: 'One file is one thing to back up.', heldBy: null }],
  open: [{ slot: 'taste', slug: 'how-it-feels', text: 'Which word fits how it should feel to use?', from: 'taste-1' }],
};

/** A constraint held by its test, a scenario held by review, and an item held by nothing, as the model gives them. */
const HELD: Drafted['items'] = [
  {
    section: 'constraints',
    slug: 'one-writer',
    text: 'Only the sync worker writes to the database.',
    because: null,
    heldBy: [{ kind: 'file', path: 'test/writes.test.ts', text: 'only the sync worker writes' }],
  },
  { section: 'constraints', slug: 'no-network', text: 'It never reaches the network, as the offline test shows.', because: null, heldBy: null },
  { section: 'scenarios', slug: 'offline-edit', text: 'Someone edits a note on a plane, and it syncs once they land.', because: null, heldBy: [{ kind: 'review' }, { kind: 'file', path: 'test/sync.test.ts', text: null }] },
];

describe('draft', () => {
  test('reaches the frontier model with its schema and room for a whole plan, and gives the items', async () => {
    const { models, seen } = stubModels('draft', DRAFTED);
    expect(valueOf(await models.draft(INPUT))).toEqual(DRAFTED);
    expect(seen).toHaveLength(1);
    expect(seen[0]).toMatchObject({ provider: 'anthropic', model: FRONTIER, max_tokens: 16_000 });
    expect(seen[0]?.schema).toBeDefined();
  });

  test('gives the model the rubric, every slot with where it lands, and each open slot asked about with its questions and what each recommended', async () => {
    const { models, seen } = stubModels('draft', DRAFTED);
    valueOf(await models.draft(INPUT));
    const prompt = seen[0]?.prompt ?? '';
    expect(prompt).toContain('A good item picks a side.');
    expect(prompt).toContain('The work: product, small.');
    expect(prompt).toContain('"lands in": "decisions"');
    expect(prompt).toContain(
      `The open slots the interview asked about, each with the questions asked about it and what each recommended, as JSON:\n\n${JSON.stringify(INPUT.open, null, 2)}`,
    );
    expect(prompt).not.toContain('The draft before this one');
  });

  test('tells the model that a lean comes from the question it names, and never from what it writes', async () => {
    const { models, seen } = stubModels('draft', DRAFTED);
    valueOf(await models.draft(INPUT));
    expect(seen[0]?.system).toContain('"from" names the asked question whose recommended answer answers it');
    expect(seen[0]?.system).toContain('Never write a lean yourself.');
  });

  test('gives a redraft the draft before it, the corrections word for word, and the findings', async () => {
    const { models, seen } = stubModels('draft', DRAFTED);
    const redraft: Drafting = {
      ...INPUT,
      previous: '# inkwell\n\n## Intent\n\nNotes.\n',
      corrections: [{ chunk: '## Decisions\n\n- **D1 (sqlite)**: …', text: 'D1 should say why files lost.', items: ['D1'] }],
      findings: [{ line: 7, severity: 'error', code: 'over-budget', message: 'D1 is 61 words, over 60' }],
    };
    valueOf(await models.draft(redraft));
    const prompt = seen[0]?.prompt ?? '';
    expect(prompt).toContain('The draft before this one:\n\n# inkwell');
    expect(prompt).toContain('"text": "D1 should say why files lost."');
    expect(prompt).toContain('"code": "over-budget"');
  });

  test('takes a scenario, and what holds a constraint or a scenario as data: a file with or without its test, or review', async () => {
    const { models } = stubModels('draft', { ...DRAFTED, items: HELD });
    expect(valueOf(await models.draft(INPUT)).items).toEqual(HELD);
  });

  test('tells the model to lift scenarios from done, and to point at a test only when the person named its file', async () => {
    const { models, seen } = stubModels('draft', DRAFTED);
    valueOf(await models.draft(INPUT));
    const system = seen[0]?.system ?? '';
    expect(system).toContain('Lift a scenario from each statement in the done slot that reads as someone doing something and\n  something holding');
    expect(system).toContain('ten\n  at most');
    expect(system).toContain("When they named a test but no file, keep\n  the test's name in the item's text and leave \"heldBy\" null: never make up a path.");
    expect(system).toContain('held by review');
  });

  test("tells the model that how the work differs from a thing research found is what it isn't, in the Intent, and no Idea", async () => {
    // The first live interview with research drafted two "Unlike Momentum, mine ..." lines under Ideas.
    const { models, seen } = stubModels('draft', DRAFTED);
    const rivals = { id: 'rivals', holds: 'What already does this', clear: 'How it differs from each.', status: 'clear' as const, value: ['Momentum: mine is on the desktop, not in a browser tab.'], lands: 'intent' };
    const sources = [{ slot: 'rivals', text: 'Momentum greets you by name over a daily photo.', source: 'https://momentum.example/' }];
    valueOf(await models.draft({ ...INPUT, slots: [...INPUT.slots, rivals], sources }));
    const system = seen[0]?.system ?? '';
    expect(system).toContain("What it isn't\n  includes how it differs from a thing research found, when the person said how.");
    expect(system).toContain('A slot research fills lands in the Intent.');
    expect(system).toContain("How the\n  work differs from a thing found is what the work isn't: say it in the Intent's what it isn't,\n  naming the thing by its name, once, with no source, and never as an item under Ideas");
    expect(system).toContain("Only what the person said they'd\n  borrow from a thing found may be an idea, and what they left open a question, each ending with\n  its source in parentheses.");
    expect(system).toContain("never a list of what was found, never a comparison the person didn't make");
    expect(system).not.toContain('An item drafted from what the person');
    const prompt = seen[0]?.prompt ?? '';
    expect(prompt).toMatch(/"id": "rivals",[^}]*"lands in": "intent"/);
    expect(prompt).toContain(`What research found that the interview raised, each with the slot it bears on and its source, as JSON:\n\n${JSON.stringify(sources, null, 2)}`);
  });

  test('takes a draft with no open slots when none is open', async () => {
    const { models, seen } = stubModels('draft', { ...DRAFTED, open: [] });
    expect(valueOf(await models.draft({ ...INPUT, open: [] })).open).toEqual([]);
    expect(seen[0]?.prompt).toContain('No slot the interview asked about is open.');
  });

  test('takes a draft that leaves an open slot it was given without a question, or asks with no lean', async () => {
    const asked = stubModels('draft', { ...DRAFTED, open: [] });
    expect(valueOf(await asked.models.draft(INPUT)).open).toEqual([]);
    const leanless = stubModels('draft', { ...DRAFTED, open: [{ ...DRAFTED.open[0], from: null }] });
    expect(valueOf(await leanless.models.draft(INPUT)).open).toEqual([{ ...DRAFTED.open[0], from: null }]);
  });

  test.each([
    ['no Intent', { ...DRAFTED, intent: ' ' }, 'intent'],
    ['a decision that does not say why', { ...DRAFTED, items: [{ ...DRAFTED.items[0], because: null }] }, `the decision "sqlite" doesn't say why`],
    ['a Map part, which no draft writes', { ...DRAFTED, items: [{ ...DRAFTED.items[0], section: 'map' }] }, 'items.0.section'],
    ['a decision that says what holds it', { ...DRAFTED, items: [{ ...DRAFTED.items[0], heldBy: [{ kind: 'review' }] }] }, 'the decisions item "sqlite" says what holds it'],
    ['a constraint held by nothing', { ...DRAFTED, items: [{ ...HELD[0], heldBy: [] }] }, 'the item "one-writer" is held by nothing, which is null'],
    ['a pointer of a kind keyframes has no word for', { ...DRAFTED, items: [{ ...HELD[0], heldBy: [{ kind: 'rule', path: 'rules/x.yml' }] }] }, 'items.0.heldBy.0'],
    ['a file pointer with no path', { ...DRAFTED, items: [{ ...HELD[0], heldBy: [{ kind: 'file', path: ' ', text: null }] }] }, 'items.0.heldBy.0.path'],
    ['an item with no word on what holds it', { ...DRAFTED, items: [{ section: 'taste', slug: 'quiet', text: 'Quiet.', because: null }] }, 'items.0.heldBy'],
    ['an open slot asked about twice', { ...DRAFTED, open: [DRAFTED.open[0], DRAFTED.open[0]] }, 'the open slot "taste" has two questions'],
    ['a question for a slot it was not given', { ...DRAFTED, open: [{ ...DRAFTED.open[0], slot: 'problem' }] }, 'open.0.slot'],
    ['a lean from a question not about its slot', { ...DRAFTED, open: [{ ...DRAFTED.open[0], from: 'problem-1' }] }, `the question "problem-1" wasn't asked about the open slot "taste"`],
    ['an open question with no word on its lean', { ...DRAFTED, open: [{ slot: 'taste', slug: 'feel', text: 'How?' }] }, 'open.0.from'],
  ])('refuses a draft with %s', async (_, reply, said) => {
    const { models } = stubModels('draft', reply);
    const problem = problemOf(await models.draft(INPUT));
    expect(problem).toContain(`draft, on the frontier model ${FRONTIER}: its reply didn't fit its schema`);
    expect(problem).toContain(said);
  });
});
