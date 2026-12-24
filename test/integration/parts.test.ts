import { mkdir, mkdtemp, readFile, rm, symlink, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterEach, beforeEach, expect, test } from 'vitest';

import type { Read } from '../../src/brief/index.js';
import { run } from '../../src/cli.js';
import { runTurn } from '../../src/flow.js';
import { check } from '../../src/keyframes.js';
import { partPlan } from '../../src/parts.js';
import { fakeModels } from '../helpers/fake-models.js';

let project = '';

beforeEach(async () => {
  project = await mkdtemp(join(tmpdir(), 'storyboard-parts-'));
});

afterEach(async () => {
  await rm(project, { recursive: true, force: true });
});

const valueOf = <T>(read: Read<T>): T => {
  if (!read.ok) throw new Error(read.problem);
  return read.value;
};

const sources = [
  '- **D1 (database)**: Use SQLite.',
  '  - because: Keep backups to one file.',
  '- C2: Never merge two writers.',
  '- C3: Stop after an interrupted sync.',
  '- C4: Keep notes offline.',
  '- D5: Pick a color.',
];

const acceptRoot = async () => {
  const models = fakeModels();
  const turn = (answers: Record<string, string>, accept = false) =>
    runTurn({ models, now: () => '2026-12-16T12:00:00.000Z' }, { project, slug: 'notes', answers, done: false, accept, quick: true });
  await turn({});
  let shown = valueOf(await turn({ 'intake-1': 'Notes.', 'intake-2': 'One day.', 'intake-3': 'Keep notes offline.' }));
  while (shown.kind === 'chunk') shown = valueOf(await turn({ [shown.id]: '' }));
  expect(valueOf(await turn({}, true)).kind).toBe('accepted');
};

const part = (overrides: Partial<Parameters<typeof partPlan>[0]> = {}) => partPlan({
  project, slug: 'notes', concern: 'sync', why: 'Sync has its own retry rules.',
  from: ['D1', 'C2', 'C3'], accept: false, ...overrides,
});

test('reviews a cross-cutting concern and keeps an item trace in the session alone', async () => {
  expect(await part()).toMatchObject({ ok: false });
  await acceptRoot();
  const folder = join(project, 'docs', 'plans', 'sync');
  const plan = join(folder, 'keyframes.md');
  const file = join(project, 'decisions.md');
  await writeFile(file, sources.join('\n'));
  expect(await part({ accept: true })).toMatchObject({ ok: false, problem: expect.stringContaining('Preview') });
  const preview = valueOf(await part());
  expect(preview).toContain('docs/plans/sync/keyframes.md');
  expect(preview).toContain('[root plan](../../../keyframes.md)');
  expect(preview).toContain('because: Keep backups to one file.');
  expect(preview).not.toContain('decisions.md');
  expect(preview).toContain('- **M1 (sync)**: The sync rules, in their own plan.\n  - paths: docs/plans/sync/\n');
  expect(preview).toContain('Until then the root check passes whatever this part says.');
  await expect(readFile(plan)).rejects.toMatchObject({ code: 'ENOENT' });
  const trace = await readFile(join(project, '.storyboard', 'notes', 'parts', 'sync', 'sources.md'), 'utf8');
  expect(trace).toContain('| D1 (database) | decisions.md:1 |');
  expect(trace).toContain('| C1 (never-merge-two-writers) | decisions.md:3 |');
  expect(await part({ why: 'Changed.', accept: true })).toMatchObject({ ok: false });
  await writeFile(file, '\n' + sources.join('\n'));
  expect(await part({ accept: true })).toMatchObject({ ok: false });
  await writeFile(file, sources.join('\n'));
  expect(valueOf(await part({ accept: true })).split('\n')[0]).toBe(plan);
  expect(await check(folder)).toMatchObject({ exit: 0 });
  expect(await part({ accept: true })).toMatchObject({ ok: false });
  expect(await readFile(file, 'utf8')).toBe(sources.join('\n'));
});

test('a single component keeps the plan beside its own sources', async () => {
  await acceptRoot();
  const folder = join(project, 'src', 'engine');
  await mkdir(folder, { recursive: true });
  await writeFile(join(folder, 'README.md'), sources.join('\n'));
  const preview = valueOf(await part({ why: undefined }));
  expect(preview).toContain('src/engine/keyframes.md');
  expect(preview).toContain('[root plan](../../keyframes.md)');
  expect(valueOf(await part({ why: undefined, accept: true })).split('\n')[0]).toBe(join(folder, 'keyframes.md'));
  expect(await check(folder)).toMatchObject({ exit: 0 });
});

test('the command previews and accepts with repeatable --from flags and no model settings', async () => {
  await acceptRoot();
  await writeFile(join(project, 'decisions.md'), sources.join('\n'));
  const args = ['part', 'sync', 'notes', '--from', 'decisions.md:1', '--from', 'C2', '--from', 'C3', '--why', 'Sync is independent.'];
  let output = '';
  const invoke = (argv: string[]) => run(argv, {
    env: {}, cwd: project, stdout: (text) => { output += text; },
    stderr: (problem) => { throw new Error(problem); },
    stdin: () => Promise.reject(new Error('Parts need no input.')),
  }, {
    models: () => { throw new Error('A part needs no model.'); },
    now: () => '2026-12-16T12:00:00.000Z',
  });
  expect(await invoke(args)).toBe(0);
  expect(output).toContain('Sync is independent.');
  expect(await invoke([...args, '--accept'])).toBe(0);
  expect(output).toContain(join(project, 'docs', 'plans', 'sync', 'keyframes.md'));
});

test('keeps decisions without reasons, root duplicates and unsafe paths out of a part', async () => {
  await acceptRoot();
  await writeFile(join(project, 'decisions.md'), sources.join('\n'));
  expect(await part({ concern: '../notes' })).toMatchObject({ ok: false });
  expect(await part({ from: ['C2', 'C3', 'C4'] })).toMatchObject({ ok: false, problem: expect.stringContaining('distinct') });
  expect(await part({ from: ['C2', 'C3', 'D5'] })).toMatchObject({ ok: false, problem: expect.stringContaining('reason') });
  const other = join(project, 'other');
  await mkdir(other);
  await symlink(other, join(project, 'docs'));
  valueOf(await part());
  expect(await part({ accept: true })).toMatchObject({ ok: false });
  await expect(readFile(join(other, 'plans', 'sync', 'keyframes.md'))).rejects.toMatchObject({ code: 'ENOENT' });
  await writeFile(join(project, 'keyframes.md'), 'Manually changed.');
  expect(await part()).toMatchObject({ ok: false, problem: expect.stringContaining('published root') });
});
