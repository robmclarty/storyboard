import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { afterAll, describe, expect, test } from 'vitest';

import { cutPlayback, emitKeyframes, type Draft } from '../../src/emit/index.js';
import { check } from '../../src/keyframes.js';

// The emitter claims every draft it writes is in keyframes' usual form (D2 (draft-as-data)). Only
// keyframes can say so, so each draft here is emitted into a temp directory and checked there by
// the real `keyframes check --strict`, through the edge the flow will use. The temp directory holds
// nothing but the plan, as a session folder does, so every pointer and path the draft writes is
// one whose target doesn't exist (D10 (pointers-new)).

type Item = Draft['items'][number];
type Pointer = NonNullable<Item['heldBy']>[number];

const item = (section: Item['section'], slug: string, text: string, because: string | null = null): Item => ({ section, slug, text, because });

const REVIEW: Pointer = { kind: 'review' };

/** A file pointer, to the whole file unless it names text. */
const file = (path: string, text: string | null, planned: boolean): Pointer => ({ kind: 'file', path, text, planned });

/** The same bin the edge runs, for the counts and resolved pointers its verdict leaves out. */
const BIN = fileURLToPath(import.meta.resolve('@robmclarty/keyframes/bin/keyframes.js'));

/** The `--json` report of `keyframes check --strict` on the plan in `dir`. */
const reportOf = (dir: string): { readonly sections: unknown; readonly items: readonly unknown[] } =>
  JSON.parse(spawnSync(process.execPath, [BIN, 'check', dir, '--strict', '--json'], { encoding: 'utf8' }).stdout);

/** The pointer a constraint naming its test and the file it lives in gets, marked `(new)` or not. */
const writes = (planned: boolean): Pointer => file('test/writes.test.ts', 'only the sync worker writes', planned);

/** A test's name with a quote, a backslash and a comma in it, which only quoting keeps whole. */
const AWKWARD = 'keeps "quotes", commas and a \\ backslash';

/** A long run of prose, with words that would read as markdown at the start of a line. */
const PROSE = Array.from({ length: 6 }, (_, index) => `Part ${index + 1} - of the reason, step 1. # and > and * all stay prose`).join(' ');

/** The first `count` words of the prose: an item's text stays inside keyframes' 60-word budget. */
const SHORT = (count: number): string => PROSE.split(' ').slice(0, count).join(' ');

const FULL: Draft = {
  name: 'inkwell',
  intent: "Inkwell keeps one person's notes in step between a phone and a laptop.\n\nIt isn't a team wiki.",
  items: [
    item('principles', 'Local First', 'The device holds the truth; the server only relays.'),
    item('constraints', 'one-writer', 'Only the sync worker writes to the database, per the principle above.', 'two writers made the replay disagree.'),
    item('decisions', 'SQLite', 'Each device keeps its notes in one SQLite file.', 'one file is easy to back up.'),
    item('decisions', 'sqlite', 'The server keeps only the relay queue.', 'it only relays.'),
    item('taste', 'café crème', 'Warm, quiet and never in the way.'),
    item('questions', 'merging', 'How should two edits to the same line merge?'),
    item('ideas', '!!!', 'A read-only link to one note.'),
  ],
  open: [
    { slug: 'appetite', text: 'How much time is it worth?', lean: 'A month of evenings.' },
    { slug: 'audience', text: 'Who else is it for?', lean: null },
    { slug: 'no-gos', text: 'What must it never do?', lean: 'Lose an edit: - never.' },
  ],
};

/** A plan that says what holds its Constraints and its Scenario, and where its Map part lives, none of it built yet. */
const HELD: Draft = {
  name: 'inkwell',
  intent: "Inkwell keeps one person's notes in step between a phone and a laptop.",
  items: [
    {
      ...item('map', 'sync', 'The sync worker, the only part that writes notes.'),
      paths: [
        { path: 'src/sync/', planned: true },
        { path: 'src/sync/worker.ts', planned: true },
      ],
    },
    {
      ...item('constraints', 'one-writer', 'Only the sync worker writes to the database.', 'two writers made the replay disagree.'),
      heldBy: [writes(true)],
    },
    { ...item('constraints', 'small-payloads', 'A sync payload stays under 64 KiB.'), heldBy: [REVIEW] },
    {
      ...item('constraints', 'many-holders', 'Every awkward name still points at its test.'),
      heldBy: [REVIEW, ...['a', 'b', 'c'].map((name) => file(`test/awkward-${name}.test.ts`, `${name} ${AWKWARD}`, true))],
    },
    {
      ...item('scenarios', 'offline-edit', 'Someone edits a note on a plane, and the edit syncs once they land.'),
      heldBy: [file('test/offline.test.ts', null, true), REVIEW],
    },
  ],
  open: [],
};

const DRAFTS: Readonly<Record<string, Draft>> = {
  'only an Intent': { name: 'tiny', intent: 'A one-page tool.', items: [], open: [] },
  'every section, with open slots': FULL,
  'pointers, paths, a Map part and a Scenario': HELD,
  'long text that wraps': {
    name: 'long',
    intent: `# ${PROSE}\n\n${PROSE}`,
    items: [item('principles', 'long', SHORT(55)), item('decisions', 'long', SHORT(55), PROSE)],
    open: [{ slug: 'long', text: `${SHORT(40)}?`, lean: SHORT(15) }],
  },
};

const ROOTS: string[] = [];

/** Emits a draft into a new temp directory as its `keyframes.md`, and returns the directory. */
const stage = (draft: Draft): string => {
  const read = emitKeyframes(draft);
  if (!read.ok) {
    throw new Error(read.problem);
  }
  const root = mkdtempSync(join(tmpdir(), 'storyboard-emit-'));
  ROOTS.push(root);
  writeFileSync(join(root, 'keyframes.md'), read.value);
  return root;
};

afterAll(() => {
  for (const root of ROOTS) {
    rmSync(root, { recursive: true, force: true });
  }
});

describe('keyframes check --strict passes every emitted draft', () => {
  test.each(Object.entries(DRAFTS))('%s exits 0 with nothing found', async (_name, draft) => {
    expect(await check(stage(draft))).toEqual({ kind: 'checked', exit: 0, errors: 0, warnings: 0, notes: 0, findings: [] });
  });

  test('a (new) pointer is planned, review is review, and a (new) path is planned, each read as written, across wrapped lines', () => {
    const root = stage(HELD);
    expect(readFileSync(join(root, 'keyframes.md'), 'utf8')).toMatch(/^ {2}- held-by: review,\n {4}file:test\/awkward-a\.test\.ts#.*,\n {4}file:/m);
    const report = reportOf(root);
    expect(report.sections).toMatchObject({
      map: { items: 1, paths: 2, planned: 2, broken: 0 },
      constraints: { items: 3, linked: 0, planned: 2, review: 1, unlinked: 0, broken: 0 },
      scenarios: { items: 1, linked: 0, planned: 1, review: 0, unlinked: 0, broken: 0 },
    });
    expect(report.items).toContainEqual(
      expect.objectContaining({
        id: 'C3',
        held_by: [
          { pointer: 'review', result: 'review' },
          ...['a', 'b', 'c'].map((name) => ({
            path: `test/awkward-${name}.test.ts`,
            pointer: `file:test/awkward-${name}.test.ts#"${name} ${AWKWARD.replaceAll('\\', '\\\\').replaceAll('"', '\\"')}"`,
            result: 'planned',
          })),
        ],
      }),
    );
  });

  test('the same pointer without (new) is broken, which is why the wiring marks every one the draft writes', async () => {
    const unmarked: Draft = { ...HELD, items: [{ ...item('constraints', 'one-writer', 'Only the sync worker writes.'), heldBy: [writes(false)] }] };
    expect(await check(stage(unmarked))).toMatchObject({
      kind: 'checked',
      exit: 1,
      errors: 1,
      findings: [{ severity: 'error', code: 'broken-pointer' }],
    });
  });

  test('a draft cut for playback still checks clean once its chunks are put back together', async () => {
    const read = emitKeyframes(FULL);
    const chunks = read.ok ? cutPlayback(read.value) : [];
    const joined = chunks.map((chunk) => chunk.split('\n').slice(0, -2).join('\n')).join('\n\n');
    const root = mkdtempSync(join(tmpdir(), 'storyboard-emit-'));
    ROOTS.push(root);
    writeFileSync(join(root, 'keyframes.md'), `${joined}\n`);
    expect(await check(root)).toMatchObject({ kind: 'checked', exit: 0 });
  });
});
