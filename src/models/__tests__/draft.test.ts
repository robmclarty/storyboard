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

/** The line that heads the open slots in the user message. */
const OPEN = 'The open slots the interview asked about, each with what would make it clear, what it holds, the questions asked about it and what each recommended, as JSON:';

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

/** A slot as `draft` is given it: what it holds, Clear unless said, and the section it lands in. */
const slot = (id: string, lands: string, value: readonly string[], status: 'clear' | 'partial' = 'clear'): Drafting['slots'][number] => ({
  id,
  holds: `What the ${id} slot holds`,
  clear: 'When it is clear.',
  status,
  value,
  lands,
});

describe('draft', () => {
  test('only selected project records are available as item origins', async () => {
    const source = 'docs/decisions.md:5';
    const confirmed = [{ source, text: 'Store notes in SQLite because there is one backup.' }];
    const reply = { ...DRAFTED, items: [{ ...DRAFTED.items[0], origin: source }, { ...HELD[1], origin: null }] };
    const selected = stubModels('draft', reply);
    expect(valueOf(await selected.models.draft({ ...INPUT, confirmed }))).toEqual(reply);
    expect(selected.seen[0]?.prompt).toContain(JSON.stringify(confirmed, null, 2));
    expect(selected.seen[0]?.system).toContain("keep the person's corrections, including removals");
    expect(selected.seen[0]?.system).toContain('Never invent a reason');
    const wrong = stubModels('draft', reply);
    expect(problemOf(await wrong.models.draft({ ...INPUT, confirmed: [{ source: 'another.md:2', text: 'Another rule.' }] }))).toContain('items.0.origin');
    const plain = stubModels('draft', reply);
    expect(valueOf(await plain.models.draft(INPUT)).items[0]).not.toHaveProperty('origin');
    expect(plain.seen[0]?.prompt).not.toContain('Selected project records');
    expect(plain.seen[0]?.system).not.toContain('selected project records');
  });

  test('reaches the frontier model with its schema and room for a whole plan, and gives the items', async () => {
    const { models, seen } = stubModels('draft', DRAFTED);
    expect(valueOf(await models.draft(INPUT))).toEqual(DRAFTED);
    expect(seen).toHaveLength(1);
    expect(seen[0]).toMatchObject({ provider: 'anthropic', model: FRONTIER, max_tokens: 16_000 });
    expect(seen[0]?.schema).toBeDefined();
  });

  test('gives the model the rubric, every slot with where it lands, and each open slot asked about with what it holds, its questions and what each recommended', async () => {
    const { models, seen } = stubModels('draft', DRAFTED);
    valueOf(await models.draft(INPUT));
    const prompt = seen[0]?.prompt ?? '';
    expect(prompt).toContain('A good item picks a side.');
    expect(prompt).toContain('The work: product, small.');
    expect(prompt).toContain('"lands in": "decisions"');
    const open = [{ slot: 'taste', 'clear when': 'Words someone could act on.', status: 'partial', value: ['Quiet.'], asked: INPUT.open[0]?.asked }];
    expect(prompt).toContain(`${OPEN}\n\n${JSON.stringify(open, null, 2)}`);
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
    expect(system).toContain('Lift a scenario from each statement in the done slot where something checkable holds');
    expect(system).toContain('ten at most');
    expect(system).toContain("When they named a test but no file, keep\n  the test's name in the item's text and leave \"heldBy\" null: never make up a path.");
    expect(system).toContain('held by review');
  });

  test('tells the model a feeling in the done slot is never a scenario, though the slot is Clear', async () => {
    // The first live interview with research drafted S1 as "It makes me smile and I start work right
    // away": the done slot held it, Clear, and the rule asked only for someone doing something and
    // something holding. The person rewrote the Scenarios by hand.
    const { models, seen } = stubModels('draft', DRAFTED);
    const done = {
      id: 'done',
      holds: 'What done looks like',
      clear: 'It\'s something someone could see happen. A feeling such as "it works well" is Partial.',
      status: 'clear' as const,
      value: ['It makes me smile and I start work right away'],
      lands: 'intent',
    };
    valueOf(await models.draft({ ...INPUT, slots: [...INPUT.slots, done] }));
    const system = seen[0]?.system ?? '';
    expect(system).toContain('someone\n  does something, and what follows is a thing a person could watch happen or a test could\n  assert');
    expect(system).toContain('A feeling, such as "it makes me smile" or "people love it", can\'t\n  be checked');
    expect(system).toContain('neither can a wish or a statement that\'s part feeling, such as "it makes me\n  smile and I start work right away"');
    expect(system).toContain('it stays in the Intent alone and is never a scenario,\n  whatever the slot\'s status');
    expect(seen[0]?.prompt).toContain('"It makes me smile and I start work right away"');
  });

  test("tells the model that how the work differs from a thing research found is what it isn't, in the Intent, and no Idea", async () => {
    // The first live interview with research drafted two "Unlike Momentum, mine ..." lines under Ideas.
    const { models, seen } = stubModels('draft', DRAFTED);
    const rivals = { id: 'rivals', holds: 'What already does this', clear: 'How it differs from each.', status: 'clear' as const, value: ['Momentum: mine is on the desktop, not in a browser tab.'], lands: 'intent' };
    const sources = [{ slot: 'rivals', text: 'Momentum greets you by name over a daily photo.', source: 'https://momentum.example/' }];
    valueOf(await models.draft({ ...INPUT, slots: [...INPUT.slots, rivals], sources }));
    const system = seen[0]?.system ?? '';
    expect(system).toContain("What it isn't\n  includes how it differs from a thing research found, when the person said how.");
    expect(system).toContain("Where the Intent already says the difference, add the thing's name to that\n  sentence rather than saying it again.");
    expect(system).toContain("How the\n  work differs from a thing found is what the work isn't: say it in the Intent's what it isn't,\n  naming the thing by its name, once, with no source, and never as an item under Ideas");
    expect(system).toContain("Only what the person said they'd\n  borrow from a thing found may be an idea, and what they left open a question, each ending with\n  its source in parentheses.");
    expect(system).toContain("never a list of what was found, never a comparison the person didn't make");
    expect(system).not.toContain('An item drafted from what the person');
    const prompt = seen[0]?.prompt ?? '';
    expect(prompt).toMatch(/"id": "rivals",[^}]*"lands in": "intent"/);
    expect(prompt).toContain(`What research found that the interview raised, each with the slot it bears on and its source, as JSON:\n\n${JSON.stringify(sources, null, 2)}`);
  });

  test('tells the model the Intent carries what makes the work this thing, from a slot that lands elsewhere too, and the appetite whenever one was given', async () => {
    // The first live interview with research, as its brief stood at the first draft (answers.jsonl
    // lines 5 to 14), with the appetite as the person then gave it in a correction (line 16). That
    // draft's Intent was an avatar that says "hey rob, let's get to work" and nothing of the weird
    // and wacky, which the brief held in taste and rivals alone, and the correction on it began
    // "Missing the heart of it".
    const heart = 'Weird and wacky: something unexpected and funny every time I look';
    const appetite = 'Up to a day of work, no more';
    const slots = [
      slot('problem', 'intent', ['Today my screen just greets me with nothing, so starting work feels flat', 'Nobody else does anything about it', 'It costs me a bit of mood and momentum at the start of each session']),
      slot('audience', 'intent', ['Just me, at the start of each work session'], 'partial'),
      slot('makes', 'intent', ['Nothing: the work is in what the tool does']),
      slot('appetite', 'intent', [appetite], 'partial'),
      slot('no-gos', 'constraints', ['Never use all my CPU or RAM at once and lock up my system', 'Never get in the way of starting work: no blocking the screen', 'Never slow startup']),
      slot('done', 'intent', ['It makes me smile and I start work right away']),
      slot('scope', 'intent', ['Not a productivity tool', 'Not a widget with useful info like weather or calendar', 'Not a virtual assistant', 'Not a browser new-tab page with a photo and a line of text', "It does nothing useful on purpose: it's only there to make me smile and say hey rob, let's get to work"]),
      slot('prior-art', 'intent', ['Starts from nothing: an empty folder']),
      slot('rivals', 'intent', ['Momentum (browser new-tab extension that greets you by name over a daily photo): mine is an animated avatar on my desktop, not a browser tab with a photo and a line of text', 'Unlike Momentum, mine is weird and wacky, something unexpected and funny every time I look, not a calm nice picture', 'Unlike Momentum, no weather, to-dos or quotes']),
      slot('principles', 'principles', ['Delight over usefulness: it does nothing useful on purpose', 'Light and instant over big and wild: the weirdness never gets to cost startup time or CPU']),
      slot('constraints', 'constraints', ['Runs only on my own Mac']),
      slot('decisions', 'decisions', ['An animated avatar on my desktop, chosen over a browser tab with a photo and a line of text', 'It stays on the desktop all session, chosen over greeting me and then leaving on its own'], 'partial'),
      slot('taste', 'taste', ["It should make me smile and say hey rob, let's get to work", heart, "Never a calm nice picture like Momentum's daily photo", 'Never creepy or mean', 'Never a nagging helper like Clippy', 'Never the same joke twice in a row', 'Weird and wacky should feel delightful and surprising, not unsettling']),
      slot('questions', 'questions', ['Whether the jokes stay fresh enough that it still makes me smile after weeks'], 'partial'),
      slot('ideas', 'ideas', ['Moods that change with the time of day or the day of the week', 'Seasonal or holiday gags', 'A different weird character some days', 'Little reactions when I move the mouse near it']),
    ];
    const { models, seen } = stubModels('draft', { ...DRAFTED, open: [] });
    valueOf(await models.draft({ ...INPUT, work: null, size: null, slots, open: [] }));
    const system = seen[0]?.system ?? '';
    expect(system).toContain("The Intent's first paragraph carries what makes the work this thing and no other of its kind:\n  the one thing the person keeps coming back to, that it would be a different work without.");
    expect(system).toContain('Take\n  it from wherever the brief holds it, a slot that lands in another section included: taste, a\n  principle, or what they said about a thing research found. Say it in their words.');
    expect(system).toContain('It may stay\n  as its item in its own section too');
    expect(system).toContain('Choose it\n  from what the brief holds and never make one up.');
    expect(system).toContain('An Intent that could describe any work of its\n  kind has left it out.');
    expect(system).toContain("Whenever the appetite slot holds something, the Intent gives it, whatever the slot's status,\n  as a fact about the work: how much time it's worth and what gives first when time runs short,\n  both when the person gave both, and the one they gave when they gave one.");
    expect(system).toContain('The Intent stays three short paragraphs at most');
    expect(system).toContain('Draft only from what the brief holds.');
    // The brief the model is sent holds both: the heart in a slot that lands in Taste, and the appetite, still Partial.
    const brief: unknown = JSON.parse((seen[0]?.prompt ?? '').split('what it holds.\n\n')[1]?.split('\n\nNo slot the interview asked about is open.')[0] ?? 'null');
    expect(brief).toContainEqual(expect.objectContaining({ id: 'taste', 'lands in': 'taste', value: expect.arrayContaining([heart]) }));
    expect(brief).toContainEqual(expect.objectContaining({ id: 'appetite', 'lands in': 'intent', status: 'partial', value: [appetite] }));
  });

  test('tells the model an open question asks only for what its slot still lacks, and shows it what the slot holds', async () => {
    // The first live interview with research: once the person had said "up to a day of work, no
    // more" (answers.jsonl line 16, appetite Partial) only what gives first was missing. The first
    // draft's Q1 had been the slot's whole prompt, "How much time is it worth, and what gives first
    // when time runs short: the scope, the polish or the date?" (line 15), and the person answered
    // it by hand: "Q1: I said up to a day; what gives first is the scope" (line 21).
    const clear = 'It gives a length of time, or a size the person would stop at, and says what gives first when time runs short: the scope, the polish or the date.';
    const appetite = { id: 'appetite', holds: "How much time it's worth, and what gives first when time runs short", clear, status: 'partial' as const, value: ['Up to a day of work, no more'], lands: 'intent' };
    const asked = [{ id: 'intake-2', text: 'What would make it a success, and how much time is it worth?', recommended: null }];
    const reply = { ...DRAFTED, open: [{ slot: 'appetite', slug: 'what-gives-first', text: "It's worth up to a day; what gives first when that runs short: the scope, the polish or the date?", from: null }] };
    const { models, seen } = stubModels('draft', reply);
    expect(valueOf(await models.draft({ ...INPUT, slots: [...INPUT.slots, appetite], open: [{ slot: 'appetite', asked }] })).open).toEqual(reply.open);
    const system = seen[0]?.system ?? '';
    expect(system).toContain('An open question asks only for what its slot still lacks. Read what the slot holds against\n  its "clear when" line, and ask for the missing part alone.');
    expect(system).toContain('Say what\'s already known where that\n  makes the question clearer: for an appetite slot holding "Up to a day of work, no more", ask\n  "It\'s worth up to a day; what gives first when that runs short: the scope, the polish or the\n  date?", never how much time it\'s worth.');
    expect(system).toContain("Never ask again for what a statement in the slot\n  already answers, and never ask the slot's whole prompt when it holds part of the answer.");
    expect(system).toContain('What an open slot already holds is still drafted where it lands, in the Intent for a slot\n  that lands there, while its question asks for the rest.');
    // The rules it sharpens still stand: a question only where something was left unsettled, for a slot it was given, and no lean of its own.
    expect(system).toContain('only when something the person said left it\n  unsettled, and never give one to a slot you weren\'t given');
    expect(system).toContain('Never write a lean yourself.');
    // The open slot it's sent holds what the person said beside what would make it Clear, so the missing half can be read off.
    const sent: unknown = JSON.parse((seen[0]?.prompt ?? '').split(`${OPEN}\n\n`)[1] ?? 'null');
    expect(sent).toEqual([{ slot: 'appetite', 'clear when': clear, status: 'partial', value: ['Up to a day of work, no more'], asked }]);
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
