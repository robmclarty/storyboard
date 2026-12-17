import { describe, expect, test } from 'vitest';

import type { BankQuestion, Phrased, Phrasing, SlotView } from '../index.js';
import { FRONTIER, offline, problemOf, stubModels, valueOf } from './stub.js';

offline();

const SLOTS: readonly SlotView[] = [
    { id: 'problem', holds: 'The problem it solves', clear: 'Who has it, and why today falls short.', status: 'partial', value: ['Notes get lost.'] },
    { id: 'principles', holds: 'Values that settle a call', clear: 'A value with a side picked.', status: 'missing', value: [] },
    { id: 'decisions', holds: 'Calls already made', clear: 'Each says what, against what, and why.', status: 'partial', value: ['Maybe one SQLite file.'] },
];

const BANK: readonly BankQuestion[] = [
    { id: 'intake-1', kind: 'intake', slots: ['problem'], text: "What is it, and who's it for?", options: [], recommended: null },
    {
      id: 'principles-pick',
      kind: 'menu',
      slots: ['principles'],
      text: 'When two good things conflict, which wins?',
      options: ['Simple over complete', 'Complete over simple'],
      recommended: 'Simple over complete',
    },
    { id: 'decisions-made', kind: 'open', slots: ['decisions'], text: "What's already decided?", options: [], recommended: 'Nothing yet.' },
];

const INPUT: Phrasing = { round: ['principles', 'decisions'], slots: SLOTS, bank: BANK, asked: ["What is it, and who's it for?"], findings: [] };

const MENU = {
  slots: ['principles'],
  kind: 'menu',
  text: 'When keeping your notes simple and complete conflict, which wins?',
  options: ['Simple over complete', 'Complete over simple'],
  recommended: 'Simple over complete',
};

const OPEN = { slots: ['decisions'], kind: 'open', text: 'What have you already decided about it?', options: [], recommended: 'Nothing is settled yet.' };

describe('phrase', () => {
  test('reaches the frontier model with its schema, and gives the questions without their kind', async () => {
    const { models, seen } = stubModels('phrase', { questions: [MENU, OPEN] });
    const { kind: _menu, ...menu } = MENU;
    const { kind: _open, ...open } = OPEN;
    const expected: readonly Phrased[] = [
      { ...menu, findings: [] },
      { ...open, findings: [] },
    ];
    expect(valueOf(await models.phrase(INPUT))).toEqual(expected);
    expect(seen).toHaveLength(1);
    expect(seen[0]).toMatchObject({ provider: 'anthropic', model: FRONTIER });
    expect(seen[0]?.schema).toBeDefined();
  });

  test("gives the model the round, its bank questions but not intake's, the brief and what's been asked", async () => {
    const { models, seen } = stubModels('phrase', { questions: [OPEN] });
    valueOf(await models.phrase(INPUT));
    const prompt = seen[0]?.prompt ?? '';
    expect(prompt).toContain('in this order: principles, decisions.');
    expect(prompt).toContain('"id": "principles-pick"');
    expect(prompt).not.toContain('"id": "intake-1"');
    expect(prompt).toContain('"Notes get lost."');
    expect(prompt).toContain(JSON.stringify("What is it, and who's it for?"));
  });

  test('tells the model that a decisions question names a concrete fork from the brief, and carries what the brief holds of the decisions (D6 (concrete-forks))', async () => {
    const { models, seen } = stubModels('phrase', { questions: [OPEN] });
    valueOf(await models.phrase(INPUT));
    expect(seen[0]?.system).toContain('A question about decisions names a concrete fork the work faces');
    expect(seen[0]?.system).toContain("Offer the fork's sides as\n  the options");
    expect(seen[0]?.prompt).toContain('"Maybe one SQLite file."');
  });

  test("tells the model never to offer an answer the slot's Clear line calls Partial, and gives it each slot's Clear line", async () => {
    // The first live interview with research offered "It makes you smile and you start work right
    // away" for done, whose Clear line says a feeling is Partial.
    const { models, seen } = stubModels('phrase', { questions: [OPEN] });
    valueOf(await models.phrase(INPUT));
    expect(seen[0]?.system).toContain('Never offer an answer the slot\'s\n  "clear when" line calls partial, such as a feeling where it asks for something someone could\n  see happen.');
    expect(seen[0]?.prompt).toContain('"clear when": "A value with a side picked."');
  });

  describe("on the first live interview's makes question", () => {
    // That interview recommended "A file they write and keep editing" for what turned out to be a
    // desktop avatar. Its round was phrased over an empty brief, so both halves are held here: a
    // brief that bears on the slot, and one that doesn't.
    const MAKES_KIND: BankQuestion = {
      id: 'makes-kind',
      kind: 'menu',
      slots: ['makes'],
      text: 'Which is closest to the thing they end up with?',
      options: [
        'A file they write and keep editing',
        'Something they read, such as a page or a report',
        'Something they hand to someone else, or to another tool',
        'Nothing: the work is in what the tool does',
      ],
      recommended: 'A file they write and keep editing',
    };
    const MAKES_WHAT: BankQuestion = {
      id: 'makes-what',
      kind: 'open',
      slots: ['makes'],
      text: 'Apart from what the tool does, what does someone write, read or hand over when they use it?',
      options: [],
      recommended: 'Nothing of their own: they run it, and the work is in what it does.',
    };
    const MAKES: SlotView = { id: 'makes', holds: 'What someone makes with it', clear: 'The thing they write, read or hand over.', status: 'missing', value: [] };
    const PROBLEM: SlotView = { id: 'problem', holds: 'The problem it solves', clear: 'Who has it, and why today falls short.', status: 'missing', value: [] };
    const AVATAR: SlotView = { ...PROBLEM, status: 'partial', value: ['An animated avatar on my desktop that greets me.'] };
    const ADAPTED = { slots: ['makes'], kind: 'open', text: 'What do you end up with once the avatar has greeted you?', options: [], recommended: 'Nothing of my own: I watch it.' };

    test('tells the model to adapt the recommendation and the options to a brief that says "an animated avatar on my desktop", not hand back the bank\'s', async () => {
      const { models, seen } = stubModels('phrase', { questions: [ADAPTED] });
      valueOf(await models.phrase({ round: ['makes'], slots: [AVATAR, MAKES], bank: [MAKES_KIND, MAKES_WHAT], asked: [], findings: [] }));
      const system = seen[0]?.system ?? '';
      expect(system).toContain('The bank shows the shape of a good question and a good answer, not the words to use.');
      expect(system).toContain("Its\n  options and its recommended answer are examples: they aren't the answers to give.");
      expect(system).toContain("Write each\n  menu's options, and each recommendation, for this person's work, from what the brief holds\n  about it and in its words.");
      expect(system).toContain("Never hand back the bank's recommendation when the brief says\n  something that bears on it: adapt it to the brief.");
      expect(system).toContain('Keep a bank option or recommendation word\n  for word only when the brief says nothing that bears on it.');
      expect(system).toContain('recommend the likeliest answer for this work');
      expect(system).toContain('recommend the safest default for this\n  work');
      // The model has both to work from: what the brief says, and the bank's answer to adapt.
      expect(seen[0]?.prompt).toContain('"An animated avatar on my desktop that greets me."');
      expect(seen[0]?.prompt).toContain('"recommended": "A file they write and keep editing"');
    });

    test("tells the model to take the bank's open question over a menu of guesses when the brief says nothing that bears on the slot, as it did in that round", async () => {
      const { models, seen } = stubModels('phrase', { questions: [ADAPTED] });
      valueOf(await models.phrase({ round: ['makes'], slots: [PROBLEM, MAKES], bank: [MAKES_KIND, MAKES_WHAT], asked: [], findings: [] }));
      const system = seen[0]?.system ?? '';
      expect(system).toContain("only when the brief says nothing that bears on it. Then don't pretend it does: adapt");
      expect(system).toContain("adapt\n  the bank's open question for the slot, when it has one, over a menu of guesses, and recommend\n  plainly from the bank.");
      // Both of the bank's questions about the slot are sent, so the open one is there to take.
      expect(seen[0]?.prompt).toContain('"id": "makes-what"');
      expect(seen[0]?.prompt).toContain('"id": "makes-kind"');
    });
  });

  test.each([
    ['no questions', [], 'questions'],
    ['more questions than the round has slots', [MENU, OPEN, { ...OPEN, slots: ['principles'] }], 'questions'],
    ['a slot outside the round', [{ ...OPEN, slots: ['problem'] }], 'questions.0.slots.0'],
    ['two questions about one slot', [MENU, { ...OPEN, slots: ['principles'] }], 'two questions ask about "principles"'],
    ['a menu of one option', [{ ...MENU, options: ['Simple over complete'] }], 'is a menu of 1 options'],
    ['a menu of five options', [{ ...MENU, options: ['a', 'b', 'c', 'd', 'Simple over complete'] }], 'questions.0.options'],
    ['a menu recommending something it does not offer', [{ ...MENU, recommended: 'Both' }], 'recommends "Both"'],
    ['an open question with options', [{ ...OPEN, options: ['Yes', 'No'] }], 'is open, and it has 2 options'],
    ['a question that recommends nothing', [{ ...OPEN, recommended: '' }], 'questions.0.recommended'],
  ])('refuses a round with %s', async (_, questions, said) => {
    const { models } = stubModels('phrase', { questions });
    const problem = problemOf(await models.phrase(INPUT));
    expect(problem).toContain(`phrase, on the frontier model ${FRONTIER}: its reply didn't fit its schema`);
    expect(problem).toContain(said);
  });
  describe('about a slot research fills', () => {
    const FINDINGS = [
      { id: 'competitive-1', slot: 'rivals', text: 'Obsidian keeps notes as local files.', source: 'https://obsidian.md/' },
      { id: 'competitive-2', slot: 'rivals', text: 'Notational Velocity searches as you type.', source: 'https://notational.net/' },
    ];
    const RIVALS: SlotView = { id: 'rivals', holds: 'What already does this', clear: 'How it differs from each.', status: 'missing', value: [] };
    const FOUND: Phrasing = { ...INPUT, round: ['rivals', 'decisions'], slots: [...SLOTS, RIVALS], findings: FINDINGS };
    const RAISING = { slots: ['rivals'], kind: 'open', text: 'Obsidian keeps notes as local files; how is yours different?', options: [], recommended: 'Mine has no sync.' };

    test('gives the model the findings not yet raised, and gives back the one each question raises', async () => {
      const { models, seen } = stubModels('phrase', { questions: [{ ...RAISING, findings: ['competitive-1'] }, OPEN] });
      const phrased = valueOf(await models.phrase(FOUND));
      expect(phrased.map((question) => question.findings)).toEqual([['competitive-1'], []]);
      expect(seen[0]?.prompt).toContain('"id": "competitive-2"');
      expect(seen[0]?.system).toContain('Never put its\n  URL in the question');
    });

    test('says nothing of findings to a round with none', async () => {
      const { models, seen } = stubModels('phrase', { questions: [OPEN] });
      valueOf(await models.phrase(INPUT));
      expect(seen[0]?.prompt).not.toContain('What research found');
    });

    test('keeps a comparison and a method separate so each gets its own answer and source', async () => {
      const method = { id: 'academic-1', slot: 'methods', text: 'A study on searching notes.', source: 'https://example.org/paper' };
      const { models } = stubModels('phrase', { questions: [{ ...RAISING, slots: ['rivals', 'methods'], findings: ['competitive-1'] }] });
      const round = { ...FOUND, round: ['rivals', 'methods'], findings: [...FINDINGS, method] };
      expect(problemOf(await models.phrase(round))).toContain('combines findings from different slots');
    });

    test.each([
      ['a question about a slot with findings that raises none', [RAISING], 'raises 0 of them, where it raises one'],
      ['a question that raises two', [{ ...RAISING, findings: ['competitive-1', 'competitive-2'] }], 'raises 2 of them'],
      ['a question that raises a finding about none of its slots', [{ ...OPEN, findings: ['competitive-1'] }], 'which bears on none of its slots'],
      ['a finding it was never given', [{ ...RAISING, findings: ['competitive-9'] }], 'questions.0.findings.0'],
    ])('refuses %s', async (_, questions, said) => {
      const { models } = stubModels('phrase', { questions });
      expect(problemOf(await models.phrase(FOUND))).toContain(said);
    });
  });
});
