import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import type { GenerateOptions } from 'fascicle';
import { make_stub_engine, text_of } from 'fascicle/testing';
import { afterEach, beforeEach, describe, expect, test } from 'vitest';

import { readSlot, replay, type Brief, type Entry, type Read, type Slot } from '../brief/index.js';
import { acceptPlan, draftPlan, previewPlan, reviewedText } from '../draft.js';
import { check } from '../keyframes.js';
import type { Lens } from '../lens.js';
import { modelsOn } from '../models/index.js';
import { PACING, schedule } from '../scheduler.js';
import { openStore, type Store } from '../store.js';
import type { Event } from '../turn.js';

// The draft step on fascicle's stub engine through the real models edge, a real store in a temp
// directory and the real `keyframes check`: what the model is given, and what it isn't trusted with.

const AT = '2026-10-29T12:00:00.000Z';

/** The value a read gave, failing the test on a refusal. */
const valueOf = <T>(read: Read<T>): T => {
  if (!read.ok) {
    throw new Error(read.problem);
  }
  return read.value;
};

const SLOTS: readonly Slot[] = [
  valueOf(readSlot('frame', { id: 'problem', holds: 'The problem it solves', impact: '3', lands: 'Intent' })),
  valueOf(readSlot('frame', { id: 'done', holds: 'What done looks like', impact: '3', lands: 'Intent' })),
  valueOf(readSlot('intent', { id: 'taste', holds: 'How it should feel', impact: '2', lands: 'Taste' })),
  valueOf(readSlot('intent', { id: 'ideas', holds: 'What might come later', impact: '1', lands: 'Ideas' })),
];

const LENSES: readonly Lens[] = [
  { name: 'frame', found: false, slots: [SLOTS[0]!, SLOTS[1]!], clear: new Map([['problem', 'Who has it, and why today falls short.']]), questions: [], rubric: '# Frame: rubric' },
  { name: 'intent', found: false, slots: [SLOTS[2]!, SLOTS[3]!], clear: new Map([['taste', 'Words someone could act on.']]), questions: [], rubric: '# Intent: rubric' },
];

/** The problem and done Clear; taste asked about twice, each question recommending its own answer, but left Partial; ideas never asked. */
const ENTRIES: readonly Entry[] = [
  {
    kind: 'asked',
    call: 1,
    at: AT,
    questions: [
      { id: 'taste-1', slots: ['taste'], text: 'How should it feel?', options: [], recommended: 'Quiet, like paper.' },
      { id: 'taste-2', slots: ['taste'], text: 'How loud may it be?', options: [], recommended: 'Never louder than a page turning.' },
    ],
  },
  {
    kind: 'answered',
    call: 2,
    at: AT,
    answers: [
      { question: 'taste-1', text: 'Calm, I guess.' },
      { question: 'taste-2', text: 'Not sure.' },
    ],
    updates: [
      { slot: 'problem', status: 'clear', value: ['Notes get lost between devices.'] },
      { slot: 'done', status: 'clear', value: ['Someone edits a note on a plane, and it syncs once they land.'] },
      { slot: 'taste', status: 'partial', value: ['Calm.'] },
    ],
  },
];

const BRIEF: Brief = valueOf(replay(SLOTS, ENTRIES));

type Due = Extract<Parameters<typeof draftPlan>[2], { kind: 'draft' }>;

/** The draft the brief is due, as the scheduler gives it: taste and ideas open, only taste asked about. */
const due = (change: Partial<Due> = {}): Due => {
  const next = schedule(BRIEF, { done: true, ...PACING });
  if (next.kind !== 'draft') {
    throw new Error('expected the draft');
  }
  return { kind: 'draft', open: next.open, previous: null, corrections: [], ...change };
};

/** The heading of the last chunk, which names the open slots no question asked about. */
const UNREACHED = "## What the interview didn't reach";

/** The heading of the chunk that asks what holds each Constraint nothing holds. */
const UNHELD = '## Constraints nothing holds';

/** What that chunk says before its list. */
const ASK = [
  'No test holds these, and nobody has said a person checks them in review. For each, say which',
  'test could hold it, what the test would be called and where it would live, or that a person',
  'checks it. A blank reply leaves them as they are.',
];

/** A Constraint as the model drafts it, held by nothing unless it says what holds it. */
const constraint = (slug: string, text: string, heldBy: readonly ({ kind: 'review' } | { kind: 'file'; path: string; text: string | null })[] | null = null) => ({
  section: 'constraints',
  slug,
  text,
  because: null,
  heldBy,
});

let project = '';
let store: Store;

beforeEach(async () => {
  project = await mkdtemp(join(tmpdir(), 'storyboard-draft-'));
  store = valueOf(openStore(project, 'notes'));
});

afterEach(async () => {
  await rm(project, { recursive: true, force: true });
});

/** The models edge on a stub engine whose draft answers with `reply`, and the prompts it was sent. */
const drafting = (reply: unknown) => {
  const prompts: string[] = [];
  const engine = make_stub_engine([
    {
      prefix: 'storyboard/draft\n',
      content: (opts: GenerateOptions) => {
        prompts.push(text_of(opts));
        return reply;
      },
    },
  ]);
  return { models: modelsOn(engine, { local: 'qwen-test:1b', frontier: { provider: 'anthropic', model: 'claude-test-1' } }), prompts };
};

describe('draftPlan', () => {
  test('keeps the survey and a current source table outside the plan, including unused records and final item IDs', async () => {
    const source = 'docs/decisions.md:5';
    const other = 'AGENTS.md:3';
    const confirmed = [{ source, text: 'Only the owner may export.' }, { source: other, text: 'Never contact a server.' }];
    const local = constraint('Local!', 'Only the owner may export.', [{ kind: 'review' }]);
    const first = { ...constraint('local', 'Never contact a server.', [{ kind: 'review' }]), origin: other };
    const make = async (items: readonly unknown[], previous?: Extract<Event, { kind: 'drafted' }>) => {
      const { models } = drafting({ intent: 'Notes.', items, open: [] });
      const change = previous?.plan !== undefined
        ? { previous: previous.chunks, plan: previous.plan, asides: previous.asides ?? [] }
        : {};
      const result = valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES, confirmed }, BRIEF, due(change)));
      if (result.kind !== 'drafted') throw new Error('Expected draft');
      return result;
    };
    const survey = '# Existing project\n\nSurvey stays here.\n';
    valueOf(await store.save('sources.md', survey));
    const initial = await make([first, { ...local, origin: source }]);
    expect(initial.plan).not.toContain(source);
    expect(initial.chunks.join('\n')).toContain(`C2 (local-2) · ${source}`);
    const table = valueOf(await store.read('sources.md'));
    expect(table).toContain(`| ${source} | C2 (local-2) |`);
    expect(table).toContain(`| ${other} | C1 (local) |`);
    const revised = await make([first, local], initial);
    expect(revised.plan).toBe(initial.plan);
    expect(revised.chunks).toHaveLength(1);
    expect(revised.chunks[0]).toContain(`Unmapped · ${source}`);
    const saved = valueOf(await store.read('sources.md'));
    expect(saved.startsWith(survey)).toBe(true);
    expect(saved.match(/## Sources in this draft/g)).toHaveLength(1);
    expect(saved).toContain(`| ${source} | Unmapped |`);
    expect(saved).not.toContain('C2 (local-2)');
    const again = await make([first, { ...local, text: 'An owner may export.' }], revised);
    expect(again.chunks.join('\n')).not.toContain('Sources in this draft');
  });

  test('puts beside an open question what the question it names recommended, word for word, and never the latest default', async () => {
    const { models } = drafting({
      intent: 'Notes get lost between devices.',
      items: [],
      open: [{ slot: 'taste', slug: 'feel', text: 'How should it feel, beyond calm?', from: 'taste-1' }],
    });
    const event = valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due()));
    const staged = await readFile(join(store.staged, 'keyframes.md'), 'utf8');
    expect(staged).toContain('- **Q1 (feel)**: How should it feel, beyond calm? Lean: Quiet, like paper.\n');
    expect(staged).not.toContain('page turning');
    expect(event.kind === 'drafted' && event.chunks.join('\n')).toContain('Lean: Quiet, like paper.');
  });

  test('an open question that names no asked question has no lean', async () => {
    const { models } = drafting({ intent: 'Notes.', items: [], open: [{ slot: 'taste', slug: 'feel', text: 'Who decides how it feels?', from: null }] });
    valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due()));
    const staged = await readFile(join(store.staged, 'keyframes.md'), 'utf8');
    expect(staged).toContain('- **Q1 (feel)**: Who decides how it feels?\n');
    expect(staged).not.toContain('Lean:');
  });

  test("gives the model every slot with where it lands and what makes it Clear, both lenses' rubrics, and each asked open slot with what it holds and its questions with what each recommended", async () => {
    const { models, prompts } = drafting({ intent: 'Notes.', items: [], open: [] });
    valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due()));
    expect(prompts[0]).toContain('# Frame: rubric\n\n# Intent: rubric');
    expect(prompts[0]).toContain('"clear when": "Words someone could act on."');
    expect(prompts[0]).toContain('"lands in": "taste"');
    const open = [
      {
        slot: 'taste',
        'clear when': 'Words someone could act on.',
        status: 'partial',
        value: ['Calm.'],
        asked: [
          { id: 'taste-1', text: 'How should it feel?', recommended: 'Quiet, like paper.' },
          { id: 'taste-2', text: 'How loud may it be?', recommended: 'Never louder than a page turning.' },
        ],
      },
    ];
    expect(prompts[0]).toContain(`as JSON:\n\n${JSON.stringify(open, null, 2)}`);
  });

  test('an open slot no question asked about gets no Question, and is named in a last chunk of its own', async () => {
    const { models } = drafting({ intent: 'Notes.', items: [], open: [{ slot: 'taste', slug: 'feel', text: 'How should it feel?', from: 'taste-2' }] });
    const event = valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due()));
    const chunks = event.kind === 'drafted' ? event.chunks : [];
    expect(chunks.at(-1)).toBe(
      [UNREACHED, '', 'The interview never asked about these, so the plan may be missing what they hold:', '', '- ideas: What might come later', '', "What's wrong or missing?"].join('\n'),
    );
    const staged = await readFile(join(store.staged, 'keyframes.md'), 'utf8');
    expect(staged).not.toMatch(/ideas/i);
    const asked = drafting({ intent: 'Notes.', items: [], open: [{ slot: 'ideas', slug: 'later', text: 'What comes later?', from: null }] });
    const read = await draftPlan({ models: asked.models, store, name: 'notes', lenses: LENSES }, BRIEF, due());
    expect(read.ok ? '' : read.problem).toContain('open.0.slot');
  });

  test('a draft whose open slots were all asked about has no such chunk', async () => {
    const { models } = drafting({ intent: 'Notes.', items: [], open: [] });
    const asked = due().open.filter((open) => open.slot.id === 'taste');
    const event = valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due({ open: asked })));
    expect(event.kind === 'drafted' && event.chunks.some((chunk) => chunk.startsWith(UNREACHED))).toBe(false);
  });

  test('the quick draft groups the topics it skipped into one short invitation', async () => {
    const { models } = drafting({ intent: 'Notes.', items: [constraint('offline', 'Never send a note off this device.')], open: [] });
    const event = valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due({ quick: true })));
    expect(event.kind === 'drafted' && event.chunks.at(-2)).toContain('Name a test and its file, say who checks these in review, or pass.');
    expect(event.kind === 'drafted' && event.chunks.at(-1)).toBe(
      [UNREACHED, '', 'We skipped ideas.', 'Add anything essential now, or pass.', '', "What's wrong or missing?"].join('\n'),
    );
  });

  test("a redraft's draft before leaves out what the check found and what the interview didn't reach", async () => {
    const { models, prompts } = drafting({ intent: 'Notes.', items: [], open: [] });
    const previous = [
      "# notes\n\n## Intent\n\nNotes.\n\nWhat's wrong or missing?",
      "## What keyframes check found\n\nThis draft can't be accepted.\n\nWhat's wrong or missing?",
      `${UNHELD}\n\n${ASK.join('\n')}\n\n- C1 (no-writes)\n\nWhat's wrong or missing?`,
      `${UNREACHED}\n\n- ideas: What might come later\n\nWhat's wrong or missing?`,
    ];
    valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due({ previous })));
    const before = prompts[0]?.slice(prompts[0].indexOf('The draft before this one:')) ?? '';
    expect(before).toContain('## Intent\n\nNotes.');
    expect(before).not.toContain('keyframes check found');
    expect(before).not.toContain("didn't reach");
    expect(before).not.toContain('nothing holds');
    expect(before).not.toContain('C1 (no-writes)');
  });

  test('a statement of done the model lifts as a Scenario is staged as S1', async () => {
    const { models, prompts } = drafting({
      intent: 'Notes get lost between devices.',
      items: [{ section: 'scenarios', slug: 'offline-edit', text: 'Someone edits a note on a plane, and it syncs once they land.', because: null, heldBy: null }],
      open: [],
    });
    const event = valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due()));
    expect(prompts[0]).toContain('"Someone edits a note on a plane, and it syncs once they land."');
    const staged = await readFile(join(store.staged, 'keyframes.md'), 'utf8');
    expect(staged).toContain('## Scenarios\n\n- **S1 (offline-edit)**: Someone edits a note on a plane, and it syncs once they land.\n');
    expect(event.kind === 'drafted' && event.chunks.some((chunk) => chunk.startsWith('## Scenarios'))).toBe(true);
  });

  test('a constraint whose answer named its test and file is staged held by it, marked (new), and the check is clean', async () => {
    const { models } = drafting({
      intent: 'Notes get lost between devices.',
      items: [
        {
          section: 'constraints',
          slug: 'one-writer',
          text: 'Only the sync worker writes to the database.',
          because: null,
          heldBy: [{ kind: 'file', path: 'test/writes.test.ts', text: 'only the sync worker writes' }],
        },
        { section: 'constraints', slug: 'small-payloads', text: 'A sync payload stays under 64 KiB.', because: null, heldBy: [{ kind: 'review' }] },
      ],
      open: [],
    });
    const event = valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due()));
    const staged = await readFile(join(store.staged, 'keyframes.md'), 'utf8');
    expect(staged).toContain(
      '- **C1 (one-writer)**: Only the sync worker writes to the database.\n  - held-by: file:test/writes.test.ts#"only the sync worker writes" (new)\n',
    );
    expect(staged).toContain('- **C2 (small-payloads)**: A sync payload stays under 64 KiB.\n  - held-by: review\n');
    expect(await check(store.staged)).toMatchObject({ kind: 'checked', exit: 0, errors: 0, warnings: 0 });
    expect(event.kind === 'drafted' && event.chunks.some((chunk) => chunk.startsWith('## What keyframes check found'))).toBe(false);
    expect(event.kind === 'drafted' && event.chunks.some((chunk) => chunk.startsWith(UNHELD))).toBe(false);
  });

  test('each Constraint nothing holds is listed by its ID and slug in a chunk that asks what would hold it, before what the interview didn\'t reach', async () => {
    const { models } = drafting({
      intent: 'Notes get lost between devices.',
      items: [
        constraint('No lockup!', 'It never locks up the system.'),
        constraint('one-writer', 'Only the sync worker writes to the database.', [{ kind: 'file', path: 'test/writes.test.ts', text: null }]),
        constraint('small-payloads', 'A sync payload stays under 64 KiB.', [{ kind: 'review' }]),
        constraint('offline', 'It works with no network.'),
        { section: 'scenarios', slug: 'offline-edit', text: 'Someone edits a note on a plane, and it syncs once they land.', because: null, heldBy: null },
      ],
      open: [],
    });
    const event = valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due()));
    const chunks = event.kind === 'drafted' ? event.chunks : [];
    expect(chunks.slice(-2).map((chunk) => chunk.split('\n')[0])).toEqual([UNHELD, UNREACHED]);
    expect(chunks.at(-2)).toBe([UNHELD, '', ...ASK, '', '- C1 (no-lockup)', '- C4 (offline)', '', "What's wrong or missing?"].join('\n'));
    // The check passes an unlinked constraint, so the chunk can't be made from what the check found.
    expect(await check(store.staged)).toMatchObject({ kind: 'checked', exit: 0 });
    const staged = await readFile(join(store.staged, 'keyframes.md'), 'utf8');
    expect(staged).toContain('- **C1 (no-lockup)**: It never locks up the system.\n');
    expect(staged).toContain('- **C4 (offline)**: It works with no network.\n');
  });

  test('a draft with no Constraints has no such chunk, and a list too long for one chunk goes over several of 30 lines at most, the first opening with the ask', async () => {
    const none = drafting({ intent: 'Notes.', items: [], open: [] });
    const without = valueOf(await draftPlan({ models: none.models, store, name: 'notes', lenses: LENSES }, BRIEF, due()));
    expect(without.kind === 'drafted' && without.chunks.some((chunk) => chunk.startsWith(UNHELD))).toBe(false);
    const many = drafting({ intent: 'Notes.', items: Array.from({ length: 40 }, (_, index) => constraint(`limit-${index + 1}`, `Limit ${index + 1} holds.`)), open: [] });
    const event = valueOf(await draftPlan({ models: many.models, store, name: 'notes', lenses: LENSES }, BRIEF, due()));
    const unheld = event.kind === 'drafted' ? event.chunks.filter((chunk) => chunk.startsWith(UNHELD)) : [];
    expect(unheld.length).toBeGreaterThan(1);
    expect(unheld.every((chunk) => chunk.split('\n').length <= 30 && chunk.endsWith("What's wrong or missing?"))).toBe(true);
    expect(unheld[0]).toContain(ASK.join('\n'));
    expect(unheld.flatMap((chunk) => chunk.match(/^- C\d+ \(limit-\d+\)$/gm) ?? [])).toHaveLength(40);
  });

  test('a constraint whose answer named a test but no file is staged unlinked, with the name in its text', async () => {
    const { models } = drafting({
      intent: 'Notes get lost between devices.',
      items: [{ section: 'constraints', slug: 'no-writes', text: 'The check writes nothing, as its "writes nothing" test shows.', because: null, heldBy: null }],
      open: [],
    });
    const event = valueOf(await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due()));
    const staged = await readFile(join(store.staged, 'keyframes.md'), 'utf8');
    expect(staged).toContain('- **C1 (no-writes)**: The check writes nothing, as its "writes nothing" test shows.\n');
    expect(staged).not.toContain('held-by:');
    expect(event.kind === 'drafted' && event.chunks.find((chunk) => chunk.startsWith(UNHELD))).toContain('- C1 (no-writes)\n');
  });

  test('passes a refusal from the model on, and stages nothing', async () => {
    const { models } = drafting({ intent: 'Notes.', items: [], open: [{ slot: 'taste', slug: 'feel', text: 'How?', from: 'problem-1' }] });
    const read = await draftPlan({ models, store, name: 'notes', lenses: LENSES }, BRIEF, due());
    expect(read.ok ? '' : read.problem).toContain(`the question "problem-1" wasn't asked about the open slot "taste"`);
    await expect(readFile(join(store.staged, 'keyframes.md'), 'utf8')).rejects.toThrow();
  });
});

describe('previewing and accepting the staged plan', () => {
  const PLAN = { intent: 'Notes get lost between devices.', items: [], open: [] };

  /** Stages a clean plan and gives its text. */
  const staged = async (): Promise<string> => {
    valueOf(await draftPlan({ models: drafting(PLAN).models, store, name: 'notes', lenses: LENSES }, BRIEF, due()));
    return readFile(join(store.staged, 'keyframes.md'), 'utf8');
  };

  test('a preview names the text it shows, and only that revision is the reviewed one', async () => {
    const text = await staged();
    const { revision, check: found } = valueOf(await previewPlan(store, text));
    expect(found).toEqual({ verdict: 'passed', problem: null, findings: [] });
    expect(await reviewedText(store, text, revision)).toEqual({ ok: true, value: text });
    expect(await reviewedText(store, `${text}more`, revision)).toMatchObject({ ok: false, problem: expect.stringContaining('no longer the one you reviewed') });
    expect(await reviewedText(store, text, undefined)).toEqual({ ok: true, value: text });
  });

  test('a session logged before plans were kept is held to the staged file it was shown', async () => {
    const text = await staged();
    const { revision } = valueOf(await previewPlan(store));
    expect(await reviewedText(store, undefined, revision)).toEqual({ ok: true, value: text });
    valueOf(await store.stage(`${text}\nmore\n`));
    expect(await reviewedText(store, undefined, revision)).toMatchObject({ ok: false });
    expect(await reviewedText(store, undefined, undefined)).toEqual({ ok: true, value: undefined });
  });

  test('an accept writes nothing once the log has grown past the session it was loaded from', async () => {
    const text = await staged();
    valueOf(await store.append(ENTRIES[0]!));
    expect(await acceptPlan(store, 0, text)).toMatchObject({ ok: false, problem: expect.stringContaining('The session moved on') });
    await expect(readFile(join(project, 'keyframes.md'), 'utf8')).rejects.toThrow();
    expect(await acceptPlan(store, 1, text)).toEqual({ ok: true, value: join(project, 'keyframes.md') });
  });
});
