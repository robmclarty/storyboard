import { execFile } from 'node:child_process';
import { appendFile, mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

import { afterEach, beforeEach, expect, test } from 'vitest';

import { run } from '../../src/cli.js';
import { runTurn } from '../../src/flow.js';
import { fakeModels } from '../helpers/fake-models.js';

// Whether a part plan storyboard writes is one that `keyframes check --strict`, run from the
// project's root as a gate runs it, reads and passes.

let project = '';

beforeEach(async () => {
  project = await mkdtemp(join(tmpdir(), 'storyboard-reach-'));
});

afterEach(async () => {
  await rm(project, { recursive: true, force: true });
});

const now = () => '2026-12-16T12:00:00.000Z';
const BIN = fileURLToPath(import.meta.resolve('@robmclarty/keyframes/bin/keyframes.js'));
const BROKEN = '\nSee [C9 (no-such-rule)].\n';

const rootCheck = (): Promise<{ exit: unknown; output: string }> =>
  new Promise((done) => {
    execFile(process.execPath, [BIN, 'check', '--strict'], { cwd: project, encoding: 'utf8' }, (error, stdout, stderr) =>
      done({ exit: error === null ? 0 : error.code, output: stdout + stderr }));
  });

const acceptRoot = async () => {
  const models = fakeModels();
  const turn = (answers: Record<string, string>, accept = false) =>
    runTurn({ models, now }, { project, slug: 'notes', answers, done: false, accept, quick: true });
  await turn({});
  let shown = await turn({ 'intake-1': 'Notes.', 'intake-2': 'One day.', 'intake-3': 'Keep notes offline.' });
  while (shown.ok && shown.value.kind === 'chunk') shown = await turn({ [shown.value.id]: '' });
  expect(await turn({}, true)).toMatchObject({ ok: true, value: { kind: 'accepted' } });
};

/** `storyboard part … --accept` as the terminal runs it, giving what it printed. */
const acceptPart = async (concern: string, from: readonly string[]): Promise<string> => {
  const args = ['part', concern, 'notes', ...from.flatMap((source) => ['--from', source])];
  let output = '';
  for (const argv of [args, [...args, '--accept']]) {
    output = '';
    expect(await run(argv, {
      env: {}, cwd: project, stdout: (text) => { output += text; },
      stderr: (problem) => { throw new Error(problem); },
      stdin: () => Promise.reject(new Error('Parts need no input.')),
    }, { models: () => { throw new Error('A part needs no model.'); }, now })).toBe(0);
  }
  return output;
};

const sync = async () => {
  await writeFile(join(project, 'decisions.md'), [
    '- **D1 (database)**: Use SQLite.', '  - because: Keep backups to one file.',
    '- C2: Never merge two writers.', '- C3: Stop after an interrupted sync.',
  ].join('\n'));
  return acceptPart('sync', ['D1', 'C2', 'C3']);
};

const engine = async () => {
  await mkdir(join(project, 'src', 'engine'), { recursive: true });
  await writeFile(join(project, 'src', 'engine', 'README.md'), [
    '- C1: Parse one note at a time.', '- C2: Refuse a note over a megabyte.', '- C3: Never rewrite a note in place.',
  ].join('\n'));
  return acceptPart('engine', ['src/engine/README.md:1', 'src/engine/README.md:2', 'src/engine/README.md:3']);
};

/** The person's part of it: paste the proposed entry into the root's Map. */
const addToMap = async (output: string) => {
  const entry = /^- \*\*M\d+ .*\n {2}- paths: .*\n/m.exec(output)?.[0] ?? '';
  expect(entry).not.toBe('');
  const path = join(project, 'keyframes.md');
  const root = await readFile(path, 'utf8');
  const last = [...root.matchAll(/^ {2}- paths: .*\n/gm)].at(-1);
  const at = last ? last.index + last[0].length : root.search(/^## (?!Intent|Principles)/m);
  const added = last ? entry : `## Map\n\n${entry}\n`;
  await writeFile(path, at < 0 ? `${root}\n${added}` : root.slice(0, at) + added + root.slice(at));
};

test('the root check reads a part once the proposed line is in the Map, and not before', async () => {
  await acceptRoot();
  const first = await sync();
  const plan = join(project, 'docs', 'plans', 'sync', 'keyframes.md');
  const written = await readFile(plan, 'utf8');

  // Before: a broken part passes the project's gate, since nothing reads it.
  await appendFile(plan, BROKEN);
  expect(await rootCheck()).toMatchObject({ exit: 0 });

  await addToMap(first);
  expect(await rootCheck()).toMatchObject({ exit: 1, output: expect.stringContaining('broken-citation') });
  await writeFile(plan, written);
  expect(await rootCheck()).toMatchObject({ exit: 0, output: expect.stringContaining('docs/plans/sync/keyframes.md') });

  // The added line doesn't stop a further part.
  const second = await engine();
  expect(second).toContain('- **M2 (engine)**');
  expect(second).toContain('add this under `## Map` in keyframes.md');
  await addToMap(second);
  expect(await rootCheck()).toMatchObject({ exit: 0, output: expect.stringContaining('src/engine/keyframes.md') });
});

test('a part beside a mapped folder fails the root check until the Map names it', async () => {
  await acceptRoot();
  const output = await engine();
  // The person maps another folder by hand, beside the part's.
  await mkdir(join(project, 'src', 'store'), { recursive: true });
  const root = join(project, 'keyframes.md');
  await appendFile(root, '\n## Map\n\n- **M9 (store)**: Where notes are kept.\n  - paths: src/store/\n');
  expect(await rootCheck()).toMatchObject({
    exit: 1,
    output: expect.stringContaining('src/engine/keyframes.md isn\'t reached by any part; add one with "paths: src/engine/", or fold it into this plan'),
  });
  await addToMap(output);
  expect(await rootCheck()).toMatchObject({ exit: 0 });
});

test('a Map at the end of the root, with no final newline, still takes a further part', async () => {
  await acceptRoot();
  const entry = /^- \*\*M1 .*\n {2}- paths: .*$/m.exec(await sync())?.[0];
  const root = join(project, 'keyframes.md');
  await appendFile(root, `\n## Map\n\n${entry}`);
  expect(await engine()).toContain('- **M2 (engine)**');
  expect(await rootCheck()).toMatchObject({ exit: 0 });
});
