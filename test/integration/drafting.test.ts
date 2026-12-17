import { mkdtemp, readdir, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, test } from 'vitest';

import { readLog, type Entry, type Read } from '../../src/brief/index.js';
import { runTurn, type Request, type Shown } from '../../src/flow.js';
import { check } from '../../src/keyframes.js';
import type { Drafted } from '../../src/models/index.js';
import { fakeModels, type FakeModels } from '../helpers/fake-models.js';

// The half of the interview the person signs: from the last asking round to a draft, played back a
// chunk at a time, corrected, redrafted, and accepted into the project's `keyframes.md`, which the
// real `keyframes check --strict` passes (D4 (clean-to-accept), D19 (corrections-as-entries)). Then
// a draft whose errors survive the one redraft it gets, which the playback shows and the accept
// refuses, writing nothing, and a draft pointing at a test not yet written, which is accepted with
// its pointer planned (D10 (pointers-new)). Last, a draft with constraints nothing holds, which the
// playback asks about once: a reply that names a test gives the constraint its pointer on the
// redraft, and the chunk comes back only when its list changed. The models are the fake edge; the
// check is keyframes' own.

const AT = '2026-10-29T12:00:00.000Z';

const INTAKE = {
  'intake-1': 'A notes app, for me alone.',
  'intake-2': 'Find any note in two seconds. A few weekends of work.',
  'intake-3': 'Never send a note off my laptop.',
};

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

/** A project folder in a temp directory, and a way to run calls of the session "notes" in it. */
const session = () => {
  let project = '';
  const call = (models: FakeModels, request: Partial<Omit<Request, 'project' | 'slug'>> = {}): Promise<Read<Shown>> =>
    runTurn({ models, now: () => AT }, { project, slug: 'notes', answers: {}, done: false, accept: false, ...request });
  const log = async (): Promise<readonly Entry[]> =>
    valueOf(readLog(await readFile(join(project, '.storyboard', 'notes', 'answers.jsonl'), 'utf8')));
  return {
    call,
    log,
    dir: () => project,
    open: async () => {
      project = await mkdtemp(join(tmpdir(), 'storyboard-drafting-'));
    },
    close: () => rm(project, { recursive: true, force: true }),
  };
};

type Session = ReturnType<typeof session>;

/** Runs intake in `s` and says done, so the next call drafts with `models`, and gives what that shows. */
const draftWith = async (s: Session, models: FakeModels): Promise<Read<Shown>> => {
  await s.call(models);
  return s.call(models, { answers: INTAKE, done: true });
};

/** Passes every chunk from `first` on, and gives what the call after the last one shows. */
const passAll = async (s: Session, models: FakeModels, first: Extract<Shown, { kind: 'chunk' }>): Promise<Shown> => {
  let shown: Shown = first;
  while (shown.kind === 'chunk') {
    shown = valueOf(await s.call(models, { answers: { [shown.id]: '' } }));
  }
  return shown;
};

/** The heading of the chunk that asks what holds each Constraint nothing holds. */
const UNHELD = '## Constraints nothing holds';

/** Answers every question shown with a plain answer naming its slots. */
const answersTo = (shown: Extract<Shown, { kind: 'questions' }>): Readonly<Record<string, string>> =>
  Object.fromEntries(shown.questions.map((question) => [question.id, `For ${question.slots.join(', ')}: settled.`]));

describe('from the last asking round to an accepted keyframes.md', () => {
  const s = session();
  const models = fakeModels();
  const played: Extract<Shown, { kind: 'chunk' }>[] = [];
  let firstDraft: readonly string[] = [];
  let correctedChunk = '';

  beforeAll(async () => {
    await s.open();
    // Intake, the frame's follow-up round, research that finds nothing, then the intent lens's two: the last asking round.
    let shown = shownAs('questions', await s.call(models));
    shown = shownAs('questions', await s.call(models, { answers: INTAKE }));
    shownAs('research', await s.call(models, { answers: answersTo(shown) }));
    shown = shownAs('questions', await s.call(models));
    shown = shownAs('questions', await s.call(models, { answers: answersTo(shown) }));
    expect(shown.questions.map((question) => question.id)).toEqual(['questions-5', 'ideas-5']);
    // Answering them leaves nothing worth asking, so the same call drafts and plays the first chunk.
    let chunk = shownAs('chunk', await s.call(models, { answers: answersTo(shown) }));
    firstDraft = (await s.log()).flatMap((entry) => (entry.kind === 'drafted' ? entry.chunks : []));
    // Each chunk is passed but the Decisions one, which is corrected; the correction is read into the slot it touches.
    for (;;) {
      played.push(chunk);
      const decisions = chunk.text.includes('## Decisions');
      if (decisions) {
        correctedChunk = chunk.text;
      }
      const reader = decisions ? fakeModels({ interpret: [[{ slot: 'decisions', status: 'clear', value: ['Notes live in one SQLite file, not one file each.'] }]] }) : models;
      const replied = await s.call(reader, { answers: { [chunk.id]: decisions ? 'D1 is wrong: it is one SQLite file, not a file each.' : '' } });
      const next = valueOf(replied);
      if (next.kind !== 'chunk' || next.place <= chunk.place) {
        played.push(...(next.kind === 'chunk' ? [next] : []));
        break;
      }
      chunk = next;
    }
  });

  afterAll(() => s.close());

  test('plays the draft back one chunk per call, in order, each ending with its question', () => {
    const first = played.slice(0, firstDraft.length);
    expect(first.map((chunk) => chunk.place)).toEqual(firstDraft.map((_, index) => index + 1));
    expect(first.map((chunk) => chunk.text)).toEqual(firstDraft);
    expect(first.every((chunk) => chunk.text.endsWith("What's wrong or missing?"))).toBe(true);
    expect(first.every((chunk) => chunk.of === firstDraft.length)).toBe(true);
  });

  test('logs the correction as its own entry, with the chunk and the items it names, and folds it into the brief', async () => {
    const corrected = (await s.log()).find((entry) => entry.kind === 'corrected');
    expect(corrected).toMatchObject({
      text: 'D1 is wrong: it is one SQLite file, not a file each.',
      chunk: firstDraft.indexOf(correctedChunk),
      items: ['D1'],
      updates: [{ slot: 'decisions', status: 'clear', value: ['Notes live in one SQLite file, not one file each.'] }],
    });
    expect(await readFile(join(s.dir(), '.storyboard', 'notes', 'brief.md'), 'utf8')).toContain('- Notes live in one SQLite file, not one file each.');
  });

  test('redrafts after the last chunk with the draft before and the correction word for word', () => {
    expect(models.calls.draft).toHaveLength(2);
    const redraft = models.calls.draft[1];
    expect(redraft?.previous).toContain('## Decisions');
    expect(redraft?.previous).not.toContain("What's wrong or missing?");
    expect(redraft?.corrections).toEqual([{ chunk: correctedChunk, text: 'D1 is wrong: it is one SQLite file, not a file each.', items: ['D1'] }]);
  });

  test('asks once what holds the constraints, the one from the no-go among them, since nothing holds either', () => {
    const unheld = firstDraft.filter((chunk) => chunk.startsWith(UNHELD));
    expect(unheld).toHaveLength(1);
    expect(unheld[0]).toMatch(/\n\n- C1 \(no-gos-1\)\n- C2 \(constraints-1\)\n\nWhat's wrong or missing\?$/);
    expect(played.filter((chunk) => chunk.text.startsWith(UNHELD))).toHaveLength(1);
  });

  test('plays back only the chunk that changed, and not the constraints nothing holds, passed and still the same list', () => {
    const replayed = played.slice(firstDraft.length);
    expect(replayed).toHaveLength(1);
    expect(replayed[0]?.text).toContain('Notes live in one SQLite file, not one file each.');
    expect(replayed[0]).toMatchObject({ place: 1, of: 1, id: 'chunk-1' });
    expect(replayed[0]?.text).toContain('**Before**');
    expect(replayed[0]?.text).toContain('**Now**');
  });

  test('asks for the accept once the replay is passed, then writes a keyframes.md that keyframes check --strict passes', async () => {
    const last = played.at(-1);
    shownAs('accept', await s.call(models, { answers: { [last?.id ?? '']: '' } }));
    expect(await readdir(s.dir())).toEqual(['.storyboard']);
    const accepted = shownAs('accepted', await s.call(models, { accept: true }));
    expect(accepted.path).toBe(join(s.dir(), 'keyframes.md'));
    expect(await readFile(accepted.path, 'utf8')).toBe(await readFile(join(s.dir(), '.storyboard', 'notes', 'draft', 'keyframes.md'), 'utf8'));
    expect(await check(s.dir())).toMatchObject({ kind: 'checked', exit: 0, errors: 0, warnings: 0 });
    expect((await s.log()).at(-1)?.kind).toBe('accepted');
    expect(shownAs('accepted', await s.call(models))).toEqual(accepted);
  });
});

describe('a correction that names Scenarios', () => {
  const s = session();

  beforeEach(() => s.open());
  afterEach(() => s.close());

  // The correction at line 19 of the first live interview with research, word for word, which was logged with no items.
  const CHECKABLE =
    "Make the scenarios checkable: S1, I start a work session and glance at my desktop, and the avatar says some version of hey rob, let's get to work. S2, I look at it twice in a row, and the second time it shows something different from the first. S3, it runs all session while I work, and my Mac never slows down because of it.";

  test('is logged with the Scenarios it names, and the redraft is given them', async () => {
    const models = fakeModels();
    const first = shownAs('chunk', await draftWith(s, models));
    const next = shownAs('chunk', await s.call(models, { answers: { [first.id]: CHECKABLE } }));
    expect((await s.log()).at(-1)).toMatchObject({ kind: 'corrected', text: CHECKABLE, items: ['S1', 'S2', 'S3'] });
    await passAll(s, models, next);
    expect(models.calls.draft.at(-1)?.corrections).toEqual([{ chunk: first.text, text: CHECKABLE, items: ['S1', 'S2', 'S3'] }]);
  });

  test('names an item of every section a draft writes, each once, and never a Map part', async () => {
    const models = fakeModels();
    const first = shownAs('chunk', await draftWith(s, models));
    await s.call(models, { answers: { [first.id]: 'P1, C2 and S3 stay; D4 and T5 go, with Q6 and I7. S3 again. M1 is not drafted, and S0 is no item.' } });
    expect((await s.log()).at(-1)).toMatchObject({ kind: 'corrected', items: ['P1', 'C2', 'S3', 'D4', 'T5', 'Q6', 'I7'] });
  });
});

/**
 * A draft that `keyframes check --strict` fails twice over: an item citing a decision the plan
 * doesn't have, which is an error, and an item past keyframes' 60 words, a warning `--strict` fails.
 */
const LONG: Drafted = {
  intent: 'A notes app for one person, kept on their laptop.',
  items: [
    { section: 'principles', slug: 'long', text: `Local over synced, ${'because it matters '.repeat(20)}`.trim(), because: null },
    { section: 'principles', slug: 'cites', text: 'Simple over complete, as [D9 (sync)] settles.', because: null },
  ],
  open: [],
};

describe('a draft whose errors outlast its redraft', () => {
  const s = session();

  beforeEach(() => s.open());
  afterEach(() => s.close());

  test('goes back to the model once with the failing draft and its findings', async () => {
    const models = fakeModels({ draft: [LONG, LONG] });
    shownAs('chunk', await draftWith(s, models));
    expect(models.calls.draft).toHaveLength(2);
    expect(models.calls.draft[0]?.findings).toEqual([]);
    expect(models.calls.draft[1]?.previous).toContain('**P1 (long)**');
    expect(models.calls.draft[1]?.findings.map((finding) => finding.code)).toContain('over-budget');
  });

  test('a redraft that comes back clean is played back with nothing found', async () => {
    const models = fakeModels({ draft: [LONG] });
    shownAs('chunk', await draftWith(s, models));
    const chunks = (await s.log()).flatMap((entry) => (entry.kind === 'drafted' ? entry.chunks : []));
    expect(chunks.some((chunk) => chunk.startsWith('## What keyframes check found'))).toBe(false);
  });

  test('plays what the check found as a chunk of its own, before what the interview didn\'t reach, and refuses the accept, writing nothing', async () => {
    const models = fakeModels({ draft: [LONG, LONG] });
    const first = shownAs('chunk', await draftWith(s, models));
    const chunks = (await s.log()).flatMap((entry) => (entry.kind === 'drafted' ? entry.chunks : []));
    expect(chunks.slice(-2).map((chunk) => chunk.split('\n')[0])).toEqual(['## What keyframes check found', "## What the interview didn't reach"]);
    const found = chunks.at(-2) ?? '';
    expect(found).toMatch(/^## What keyframes check found\n\nThis draft can't be accepted until each of these is settled: keyframes check found 1 error and 1 warning in it\.\n\n/);
    expect(found).toMatch(/- Line \d+, error \(broken-citation\): /);
    expect(found).toMatch(/- Line \d+, warning \(over-budget\): P1's text has 63 words/);
    expect(found.endsWith("What's wrong or missing?")).toBe(true);
    expect((await passAll(s, models, first)).kind).toBe('accept');
    const refused = shownAs('refused', await s.call(models, { accept: true }));
    expect(refused.problem).toMatch(/^the draft can't be accepted: keyframes check found 1 error and 1 warning in it\n- Line \d+, /);
    expect(refused.problem).toContain('(broken-citation)');
    expect(refused.problem).toContain('(over-budget)');
    expect(await readdir(s.dir())).toEqual(['.storyboard']);
    expect((await s.log()).some((entry) => entry.kind === 'accepted')).toBe(false);
  });

  test("refuses an accept over a keyframes.md that's already there", async () => {
    const models = fakeModels();
    const first = shownAs('chunk', await draftWith(s, models));
    expect((await passAll(s, models, first)).kind).toBe('accept');
    await writeFile(join(s.dir(), 'keyframes.md'), '# mine\n');
    const refused = shownAs('refused', await s.call(models, { accept: true }));
    expect(refused.problem).toContain("there's already a keyframes.md");
    expect(await readFile(join(s.dir(), 'keyframes.md'), 'utf8')).toBe('# mine\n');
  });

  test('refuses an accept before the playback is over, and a reply under the wrong chunk', async () => {
    const models = fakeModels();
    const first = shownAs('chunk', await draftWith(s, models));
    expect(await s.call(models, { accept: true })).toEqual({
      ok: false,
      problem: "there's no draft to accept yet: the playback has to end with nothing corrected, and the session is at play",
    });
    expect(await s.call(models, { answers: { 'chunk-9': 'Wrong.' } })).toEqual({
      ok: false,
      problem: `a reply to the playback goes under the id of the chunk being played, ${first.id}, and nothing else: this was chunk-9`,
    });
    expect(shownAs('chunk', await s.call(models))).toEqual(first);
  });
});

describe('a draft that points at what isn\'t built yet', () => {
  const s = session();

  beforeEach(() => s.open());
  afterEach(() => s.close());

  test('is accepted with its pointer planned, and keyframes check --strict passes it in the project', async () => {
    const drafted: Drafted = {
      intent: 'A notes app for one person, kept on their laptop.',
      items: [
        {
          section: 'constraints',
          slug: 'one-writer',
          text: 'Only the sync worker writes to the database.',
          because: null,
          heldBy: [{ kind: 'file', path: 'test/writes.test.ts', text: 'only the sync worker writes' }],
        },
        { section: 'scenarios', slug: 'find-fast', text: 'Someone types a word, and the note shows in two seconds.', because: null, heldBy: [{ kind: 'review' }] },
      ],
      open: [],
    };
    const models = fakeModels({ draft: [drafted] });
    const first = shownAs('chunk', await draftWith(s, models));
    expect((await passAll(s, models, first)).kind).toBe('accept');
    const accepted = shownAs('accepted', await s.call(models, { accept: true }));
    const plan = await readFile(accepted.path, 'utf8');
    expect(plan).toContain('  - held-by: file:test/writes.test.ts#"only the sync worker writes" (new)\n');
    expect(plan).toContain('## Scenarios\n\n- **S1 (find-fast)**: Someone types a word, and the note shows in two seconds.\n  - held-by: review\n');
    expect(await check(s.dir())).toEqual({ kind: 'checked', exit: 0, errors: 0, warnings: 0, notes: 0, findings: [] });
  });
});

/** A constraint as the model drafts it, held by nothing unless it says what holds it. */
const constraint = (slug: string, text: string, heldBy: Drafted['items'][number]['heldBy'] = null): Drafted['items'][number] => ({
  section: 'constraints',
  slug,
  text,
  because: null,
  heldBy,
});

/** A draft of `items` and nothing open. */
const draftOf = (...items: Drafted['items']): Drafted => ({ intent: 'A notes app for one person, kept on their laptop.', items, open: [] });

const NO_NETWORK = constraint('no-network', 'It never sends a note off the laptop.');
const ONE_FILE = constraint('one-file', 'Every note lives in one SQLite file.');
const HELD = constraint('no-network', 'It never sends a note off the laptop.', [{ kind: 'file', path: 'test/network.test.ts', text: 'sends nothing' }]);

describe('reviewing a redraft', () => {
  const s = session();
  beforeEach(() => s.open());
  afterEach(() => s.close());

  test('a missing section must be reviewed, and can be restored from the removal notice', async () => {
    const original = draftOf(HELD);
    const revised = { ...draftOf(), intent: 'Notes for a novelist.' };
    const models = fakeModels({ draft: [original, revised, { ...revised, items: [HELD] }] });
    const first = shownAs('chunk', await draftWith(s, models));
    const accept = await passAll(s, models, first);
    if (accept.kind !== 'accept') {
      throw new Error('expected accept');
    }
    const intent = shownAs('chunk', await s.call(models, { answers: { [accept.id]: 'Call the person a novelist.' } }));
    expect(intent).toMatchObject({ place: 1, of: 2 });
    expect(intent.text).toContain('**Now** Notes for a novelist.');
    const removed = shownAs('chunk', await s.call(models, { answers: { [intent.id]: '' } }));
    expect(removed).toMatchObject({ place: 2, of: 2 });
    expect(removed.text).toContain('**Removed** **C1 (no-network)**: It never sends a note off the laptop.');
    expect(removed.text).toContain('held-by: file:test/network.test.ts');
    expect((await s.call(models, { accept: true })).ok).toBe(false);
    expect(shownAs('chunk', await s.call(models))).toEqual(removed);
    const restored = shownAs('chunk', await s.call(models, { answers: { [removed.id]: 'Restore C1.' } }));
    expect(restored).toMatchObject({ place: 1, of: 1 });
    expect(restored.text).toContain('**Added** **C1 (no-network)**');
    const request = models.calls.draft.at(-1);
    expect(request?.previous).toBe('# notes\n\n## Intent\n\nNotes for a novelist.\n');
    expect(request?.corrections).toEqual([{ chunk: removed.text, text: 'Restore C1.', items: ['C1'] }]);
    expect((await passAll(s, models, restored)).kind).toBe('accept');
    const { path } = shownAs('accepted', await s.call(models, { accept: true }));
    const plan = await readFile(path, 'utf8');
    expect(plan).toContain(HELD.text);
    expect(plan).not.toContain('**Added**');
  });

  test('a correction with no effect gets one notice, including on the next attempt', async () => {
    const plan = draftOf(NO_NETWORK);
    const models = fakeModels({ draft: [plan, plan, plan] });
    const first = shownAs('chunk', await draftWith(s, models));
    const accept = await passAll(s, models, first);
    if (accept.kind !== 'accept') {
      throw new Error('expected accept');
    }
    const notice = shownAs('chunk', await s.call(models, { answers: { [accept.id]: 'Include a decision about storage.' } }));
    expect(notice).toMatchObject({ place: 1, of: 1 });
    expect(notice.text).toContain('## No changes');
    expect(shownAs('chunk', await s.call(models, { answers: { [notice.id]: 'Use SQLite.' } }))).toEqual(notice);
    expect((await passAll(s, models, notice)).kind).toBe('accept');
  });

  test('a valid but different staged plan is refused without writing to the project', async () => {
    const models = fakeModels({ draft: [draftOf(HELD)] });
    const first = shownAs('chunk', await draftWith(s, models));
    expect((await passAll(s, models, first)).kind).toBe('accept');
    const file = join(s.dir(), '.storyboard', 'notes', 'draft', 'keyframes.md');
    await writeFile(file, (await readFile(file, 'utf8')).replace('laptop', 'server'));
    const refused = shownAs('refused', await s.call(models, { accept: true }));
    expect(refused.problem).toContain('changed after review');
    expect(await readdir(s.dir())).toEqual(['.storyboard']);
    expect(shownAs('accept', await s.call(models)).kind).toBe('accept');
  });
});

describe('a draft with constraints nothing holds', () => {
  const s = session();

  beforeEach(() => s.open());
  afterEach(() => s.close());

  /** Passes each chunk until the one that asks what holds the constraints, and gives it. */
  const toUnheld = async (models: FakeModels, first: Extract<Shown, { kind: 'chunk' }>): Promise<Extract<Shown, { kind: 'chunk' }>> => {
    let chunk = first;
    while (!chunk.text.startsWith(UNHELD)) {
      chunk = shownAs('chunk', await s.call(models, { answers: { [chunk.id]: '' } }));
    }
    return chunk;
  };

  /** Corrects the chunk that asks what holds the constraints with `said`, then passes the one chunk after it, the last of that playback, and gives what the redraft shows. */
  const correcting = async (models: FakeModels, unheld: Extract<Shown, { kind: 'chunk' }>, said: string): Promise<Shown> => {
    const last = shownAs('chunk', await s.call(models, { answers: { [unheld.id]: said } }));
    expect(last.text.startsWith("## What the interview didn't reach")).toBe(true);
    expect(last.place).toBe(last.of);
    return valueOf(await s.call(models, { answers: { [last.id]: '' } }));
  };

  /** Passes every chunk from `first` on, and gives the chunks played, `first` among them. */
  const passing = async (models: FakeModels, first: Shown): Promise<readonly string[]> => {
    const texts: string[] = [];
    let shown = first;
    while (shown.kind === 'chunk') {
      texts.push(shown.text);
      shown = valueOf(await s.call(models, { answers: { [shown.id]: '' } }));
    }
    expect(shown.kind).toBe('accept');
    return texts;
  };

  test('a reply naming a test and its file is a correction, the redraft gives the constraint its pointer, marked (new), and the chunk comes back with the one still unheld', async () => {
    const models = fakeModels({ draft: [draftOf(NO_NETWORK, ONE_FILE), draftOf(HELD, ONE_FILE)] });
    const unheld = await toUnheld(models, shownAs('chunk', await draftWith(s, models)));
    expect(unheld.text).toMatch(/\n\n- C1 \(no-network\)\n- C2 \(one-file\)\n\nWhat's wrong or missing\?$/);
    const said = 'C1: a test called "sends nothing" in test/network.test.ts.';
    const replayed = await passing(models, await correcting(models, unheld, said));
    expect(models.calls.draft[1]?.corrections).toEqual([{ chunk: unheld.text, text: said, items: ['C1'] }]);
    expect(models.calls.draft[1]?.previous).not.toContain('nothing holds');
    expect(replayed.map((text) => text.split('\n')[0])).toEqual(['## Constraints', UNHELD]);
    expect(replayed[0]).toContain('  - held-by: file:test/network.test.ts#"sends nothing" (new)\n');
    expect(replayed[1]).toMatch(/\n\n- C2 \(one-file\)\n\nWhat's wrong or missing\?$/);
    expect(replayed[1]).not.toContain('C1');
    const accepted = shownAs('accepted', await s.call(models, { accept: true }));
    expect(await readFile(accepted.path, 'utf8')).toContain('  - held-by: file:test/network.test.ts#"sends nothing" (new)\n');
  });

  test('once passed, the chunk stays passed through a redraft that leaves its list as it was', async () => {
    const reworded = constraint('no-network', 'It never sends a note, or any part of one, off the laptop.');
    const models = fakeModels({ draft: [draftOf(NO_NETWORK, ONE_FILE), draftOf(reworded, ONE_FILE)] });
    const first = shownAs('chunk', await draftWith(s, models));
    // The Constraints chunk is corrected and every other chunk passed, the one asking what holds them among them.
    let shown: Shown = first;
    let passed = 0;
    while (shown.kind === 'chunk' && models.calls.draft.length === 1) {
      const corrects = shown.text.startsWith('## Constraints\n');
      passed += shown.text.startsWith(UNHELD) ? 1 : 0;
      shown = valueOf(await s.call(models, { answers: { [shown.id]: corrects ? 'C1 should say any part of a note too.' : '' } }));
    }
    expect(passed).toBe(1);
    const replayed = await passing(models, shown);
    expect(replayed.map((text) => text.split('\n')[0])).toEqual(['## Constraints']);
    const drafts = (await s.log()).filter((entry) => entry.kind === 'drafted');
    expect(drafts).toHaveLength(2);
    expect(drafts[1]?.asides).toEqual(drafts[0]?.asides);
    expect(drafts[1]?.chunks).toEqual(replayed);
  });

  test('a redraft that leaves every constraint held drops the chunk', async () => {
    const models = fakeModels({ draft: [draftOf(NO_NETWORK), draftOf({ ...NO_NETWORK, heldBy: [{ kind: 'review' }] })] });
    const unheld = await toUnheld(models, shownAs('chunk', await draftWith(s, models)));
    const replayed = await passing(models, await correcting(models, unheld, 'A person checks C1 in review.'));
    expect(replayed.map((text) => text.split('\n')[0])).toEqual(['## Constraints']);
    expect(replayed[0]).toContain('  - held-by: review\n');
    const last = (await s.log()).findLast((entry) => entry.kind === 'drafted');
    expect(last?.kind === 'drafted' && last.chunks.some((chunk) => chunk.startsWith(UNHELD))).toBe(false);
  });
});
