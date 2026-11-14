import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterEach, beforeEach, describe, expect, test } from 'vitest';

import { readLog, type Entry, type Read } from '../../src/brief/index.js';
import { runTurn, type Request, type Shown } from '../../src/flow.js';
import type { Found } from '../../src/models/index.js';
import { RESEARCHING } from '../../src/research.js';
import { fakeModels, type FakeModels } from '../helpers/fake-models.js';

// Research through real turns, with the fake models edge (C1 (offline-gate)): once the frame is
// through, a call stops to say research is coming, and the next runs it. What it finds is logged
// once, so a session that resumes reads it back and never searches again. Each finding is raised by
// one question, with its source after the question, and is never handed to the phrase step again,
// so one the person waves away isn't asked twice. A research slot it found nothing for is never
// asked and never drafted as one the interview didn't reach.

const AT = '2026-11-11T12:00:00.000Z';

const INTAKE = {
  'intake-1': 'A notes app, for me alone.',
  'intake-2': 'Find any note in two seconds. A few weekends of work.',
  'intake-3': 'Never send a note off my laptop.',
};

const FOUND: readonly Found[] = [
  { slot: 'rivals', text: 'Obsidian keeps notes as local Markdown files, and searches them fast.', source: 'https://obsidian.md/' },
  { slot: 'rivals', text: 'Notational Velocity searches as you type, and has no folders.', source: 'https://notational.net/' },
];

/** The value a read gave, failing the test on a refusal. */
const valueOf = <T>(read: Read<T>): T => {
  if (!read.ok) {
    throw new Error(read.problem);
  }
  return read.value;
};

/** What a call shows, when it's of the kind `kind`, failing the test on anything else. */
const shownAs = <K extends Shown['kind']>(kind: K, read: Read<Shown>): Extract<Shown, { kind: K }> => {
  const shown = valueOf(read);
  if (shown.kind !== kind) {
    throw new Error(`expected ${kind}, and the call showed ${JSON.stringify(shown)}`);
  }
  return shown as Extract<Shown, { kind: K }>;
};

/** Answers every question shown with a plain answer naming its slots. */
const answersTo = (shown: Extract<Shown, { kind: 'questions' }>, text = 'settled'): Readonly<Record<string, string>> =>
  Object.fromEntries(shown.questions.map((question) => [question.id, `For ${question.slots.join(', ')}: ${text}.`]));

describe('research, once the frame is through', () => {
  let project = '';

  const call = (models: FakeModels, request: Partial<Omit<Request, 'project' | 'slug'>> = {}): Promise<Read<Shown>> =>
    runTurn({ models, now: () => AT }, { project, slug: 'notes', answers: {}, done: false, accept: false, ...request });

  const log = async (): Promise<readonly Entry[]> => valueOf(readLog(await readFile(join(project, '.storyboard', 'notes', 'answers.jsonl'), 'utf8')));

  /** Runs intake and the frame's follow-up round, to the call that says research is coming. */
  const toResearch = async (models: FakeModels): Promise<Extract<Shown, { kind: 'research' }>> => {
    shownAs('questions', await call(models));
    const frame = shownAs('questions', await call(models, { answers: INTAKE }));
    return shownAs('research', await call(models, { answers: answersTo(frame) }));
  };

  beforeEach(async () => {
    project = await mkdtemp(join(tmpdir(), 'storyboard-researching-'));
  });

  afterEach(async () => {
    await rm(project, { recursive: true, force: true });
  });

  test('stops to say research is coming, and runs none until the next call', async () => {
    const models = fakeModels({ research: [FOUND] });
    expect(await toResearch(models)).toEqual({ kind: 'research', message: RESEARCHING });
    expect(models.calls.research).toHaveLength(0);
    expect((await log()).some((entry) => entry.kind === 'researched')).toBe(false);
  });

  test('logs every finding once, and asks about the first with its source after the question', async () => {
    const models = fakeModels({ research: [FOUND] });
    await toResearch(models);
    const round = shownAs('questions', await call(models));
    expect(models.calls.research).toHaveLength(1);
    expect(models.calls.research[0]?.today).toBe('2026-11-11');
    const researched = (await log()).filter((entry) => entry.kind === 'researched');
    expect(researched).toEqual([
      {
        kind: 'researched',
        call: 4,
        at: AT,
        findings: FOUND.map((found, index) => ({ id: `competitive-${index + 1}`, ...found })),
        notes: [],
      },
    ]);
    expect(round.lens).toBe('research');
    expect(round.questions).toHaveLength(1);
    expect(round.questions[0]?.slots).toEqual(['rivals']);
    expect(round.questions[0]?.findings).toEqual(['competitive-1']);
    expect(round.questions[0]?.text).toMatch(/\(source: https:\/\/obsidian\.md\/\)$/);
    expect(models.calls.phrase.at(-1)?.findings.map((finding) => finding.id)).toEqual(['competitive-1', 'competitive-2']);
  });

  test('a session that resumes after research reads the findings back, and never searches again', async () => {
    await toResearch(fakeModels());
    // Research runs and is logged, then the phrase step fails, so the call stops short.
    const first = fakeModels({ research: [FOUND], phrase: [{ fail: 'the round did not phrase' }] });
    expect((await call(first)).ok).toBe(false);
    expect(first.calls.research).toHaveLength(1);
    const again = fakeModels();
    const round = shownAs('questions', await call(again));
    expect(again.calls.research).toHaveLength(0);
    expect(round.questions[0]?.findings).toEqual(['competitive-1']);
    expect((await log()).filter((entry) => entry.kind === 'researched')).toHaveLength(1);
  });

  test('a finding the person waves away is never handed to the phrase step again', async () => {
    const waved = [{ slot: 'rivals', status: 'partial' as const, value: ['Obsidian: waved away, since it syncs.'] }];
    const models = fakeModels({ research: [FOUND] });
    await toResearch(models);
    const first = shownAs('questions', await call(models));
    // The answer leaves the slot Partial; every intent slot, never asked, comes before it is asked again (D2 (every-slot-once)).
    const waving = fakeModels({ interpret: [waved] });
    let shown: Shown = valueOf(await call(waving, { answers: { [first.questions[0]?.id ?? '']: 'Not relevant: it syncs.' } }));
    const rounds: Extract<Shown, { kind: 'questions' }>[] = [];
    while (shown.kind === 'questions') {
      rounds.push(shown);
      shown = valueOf(await call(waving, { answers: answersTo(shown) }));
    }
    expect(rounds[0]?.lens).toBe('intent');
    const again = rounds.filter((round) => round.lens === 'research');
    expect(again.map((round) => round.questions.map((question) => question.findings))).toEqual([[['competitive-2']]]);
    const offered = [...models.calls.phrase, ...waving.calls.phrase].flatMap((phrasing) => phrasing.findings.map((finding) => finding.id));
    expect(offered.filter((id) => id === 'competitive-1')).toHaveLength(1);
    // Once every finding is raised, the research lens has nothing left to ask, however open its slot is.
    expect(shown.kind).toBe('chunk');
  });

  test('the draft is given each finding the interview raised, with its source', async () => {
    const models = fakeModels({ research: [FOUND] });
    await toResearch(models);
    const round = shownAs('questions', await call(models));
    shownAs('chunk', await call(models, { answers: answersTo(round, 'mine has no sync'), done: true }));
    expect(models.calls.draft[0]?.sources).toEqual([{ slot: 'rivals', text: FOUND[0]?.text, source: 'https://obsidian.md/' }]);
  });

  test("what the person said about a finding is drafted into the Intent, as what the work isn't, and never as an Idea", async () => {
    const models = fakeModels({ research: [FOUND] });
    await toResearch(models);
    const round = shownAs('questions', await call(models));
    let shown: Shown = shownAs('chunk', await call(models, { answers: answersTo(round, 'mine has no sync'), done: true }));
    expect(models.calls.draft[0]?.slots.find((slot) => slot.id === 'rivals')).toMatchObject({ lands: 'intent', value: ['For rivals: mine has no sync.'] });
    const chunks: string[] = [];
    while (shown.kind === 'chunk') {
      chunks.push(shown.text);
      shown = valueOf(await call(models, { answers: { [shown.id]: '' } }));
    }
    expect(chunks.find((chunk) => chunk.includes('## Intent'))).toContain('mine has no sync');
    expect(chunks.filter((chunk) => !chunk.includes('## Intent')).join('\n')).not.toContain('mine has no sync');
  });

  test('research that finds nothing leaves its slot off the board: never asked, and never drafted as unreached', async () => {
    const models = fakeModels();
    await toResearch(models);
    const intent = shownAs('questions', await call(models));
    expect(intent.lens).toBe('intent');
    expect((await log()).find((entry) => entry.kind === 'researched')).toMatchObject({ findings: [], notes: ['The competitive lens found nothing worth asking about.'] });
    let shown: Shown = shownAs('chunk', await call(models, { answers: answersTo(intent), done: true }));
    const chunks: string[] = [];
    while (shown.kind === 'chunk') {
      chunks.push(shown.text);
      shown = valueOf(await call(models, { answers: { [shown.id]: '' } }));
    }
    expect(chunks.join('\n')).not.toContain('rivals');
    expect(models.calls.draft[0]?.slots.map((slot) => slot.id)).not.toContain('rivals');
  });

  test('a lens that fails is noted with why, and the interview goes on without it', async () => {
    const models = fakeModels({ research: [{ fail: 'research, on the anthropic provider: web research runs only on the claude CLI so far' }] });
    await toResearch(models);
    expect(shownAs('questions', await call(models)).lens).toBe('intent');
    expect((await log()).find((entry) => entry.kind === 'researched')).toMatchObject({
      findings: [],
      notes: ["The competitive lens couldn't run: research, on the anthropic provider: web research runs only on the claude CLI so far."],
    });
  });

  test('"done" at the research stop drafts without running research', async () => {
    const models = fakeModels({ research: [FOUND] });
    await toResearch(models);
    shownAs('chunk', await call(models, { done: true }));
    expect(models.calls.research).toHaveLength(0);
    expect((await log()).some((entry) => entry.kind === 'researched')).toBe(false);
  });

  test('refuses answers at the research stop, since no question is waiting', async () => {
    const models = fakeModels({ research: [FOUND] });
    await toResearch(models);
    const read = await call(models, { answers: { 'rivals-4': 'Something.' } });
    expect(read.ok).toBe(false);
    expect(models.calls.research).toHaveLength(0);
  });
});
