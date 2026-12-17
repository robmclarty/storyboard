import { mkdtemp, readFile, readdir, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterEach, beforeEach, expect, test } from 'vitest';

import { run } from '../../src/cli.js';
import { fakeModels } from '../helpers/fake-models.js';

let project = '';

beforeEach(async () => {
  project = await mkdtemp(join(tmpdir(), 'storyboard-survey-'));
  await writeFile(join(project, 'decisions.md'), '- D1: Use SQLite.\n- D2: Use a log file.\n- C1: No runtime dependencies.\n');
  await writeFile(join(project, 'package.json'), '{"dependencies":{"sqlite":"1"}}');
});

afterEach(async () => {
  await rm(project, { recursive: true, force: true });
});

const settings = { STORYBOARD_LOCAL_MODEL: 'test', STORYBOARD_FRONTIER_MODEL: 'test', OLLAMA_HOST: 'localhost' };

const invoke = async (args: string[], stdin = '') => {
  const models = fakeModels();
  let stdout = '';
  let stderr = '';
  const code = await run([...args, '--dir', project], {
    env: args[0] === 'inspect' ? {} : settings,
    cwd: project,
    stdout: (text) => { stdout += text; },
    stderr: (text) => { stderr += text; },
    stdin: () => Promise.resolve(stdin),
  }, {
    models: () => {
      if (args[0] === 'inspect') throw new Error('A local review never opens a model.');
      return models;
    },
    now: () => '2026-12-16T12:00:00.000Z',
  });
  expect([code, stderr]).toEqual([0, '']);
  return { stdout, calls: models.calls };
};

test('inspect makes local proposals without settings or writes', async () => {
  const result = await invoke(['inspect']);
  expect(result.stdout).toContain('Use a log file.');
  expect(result.stdout).toContain('omitted');
  const json = await invoke(['inspect', '--json']);
  expect(JSON.parse(json.stdout)).toMatchObject({
    items: [
      { source: 'decisions.md:1', placement: 'core' },
      { source: 'decisions.md:2', placement: 'core' },
      { source: 'decisions.md:3', placement: 'omitted' },
    ],
  });
  expect((await readdir(project)).toSorted()).toEqual(['decisions.md', 'package.json']);
});

test('an existing-project interview asks about the discrepancy, resumes it verbatim and sends only the question excerpts', async () => {
  const first = await invoke(['turn', 'notes', '--existing', '--json']);
  expect(first.stdout).toContain('package.json declares runtime dependencies');
  expect(first.stdout).not.toContain('Use a log file.');
  expect(first.calls.interpret).toHaveLength(0);
  const evidence = join(project, '.storyboard', 'notes', 'sources.md');
  const before = await readFile(evidence, 'utf8');
  expect(before).toContain('Use a log file.');
  await writeFile(join(project, 'decisions.md'), 'A change since intake.');
  const resumed = await invoke(['turn', 'notes', '--existing', '--json']);
  expect(resumed.stdout).toBe(first.stdout);
  expect(await readFile(evidence, 'utf8')).toBe(before);
  const reply = await invoke(['turn', 'notes', '--json'], JSON.stringify({
    'intake-1': 'Notes for a writer.',
    'intake-2': 'Offline editing within a weekend.',
    'intake-3': 'One dependency is fine. Keep notes offline.',
  }));
  expect(reply.calls.interpret).toHaveLength(1);
  expect(JSON.stringify(reply.calls)).not.toContain('Use a log file.');
  expect(JSON.stringify(reply.calls)).not.toContain('A change since intake.');
});
