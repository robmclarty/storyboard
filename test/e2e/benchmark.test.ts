import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { expect, test } from 'vitest';

import { run } from '../../src/cli.js';
import { fakeModels } from '../helpers/fake-models.js';
import { assess, interview, scenarios } from './benchmark.js';

test('the benchmark counts facts in their own sections and flags only selected unsupported claims', () => {
  const example = scenarios[0];
  const draft = [
    '# greeting',
    '## Intent',
    'The desktop avatar greets you. It has one\nday of work. It runs on Linux.',
    '## Constraints',
    'Never block the screen.',
    '## Questions',
    'Will different gags slow startup? Does it show the weather?',
  ].join('\n');
  expect(assess(example, draft)).toEqual({
    intent: { matched: 3, total: 4, missing: ['novelty'] },
    constraints: { matched: 1, total: 2, missing: ['startup'] },
    checkForUnsupportedClaims: ['platform'],
  });
});

test('the scorer flags unsupported details from the first live benchmark even with all keywords present', () => {
  const example = scenarios[0];
  const draft = [
    '## Intent',
    example.answers[0],
    example.answers[1],
    'Today there’s nothing like\nit when I start work, with no file or page to hand over.',
    '## Constraints',
    example.answers[2],
  ].join('\n');
  expect(assess(example, draft)).toEqual({
    intent: { matched: 4, total: 4, missing: [] },
    constraints: { matched: 2, total: 2, missing: [] },
    checkForUnsupportedClaims: ['currentRoutine', 'handoff'],
  });
});

test('the person using the avatar may be different from the person who made it', () => {
  const draft = '## Intent\nAn avatar for the person who made it.';
  expect(assess(scenarios[0], draft).checkForUnsupportedClaims).toEqual(['maker']);
});

test.each(scenarios)('the $slug benchmark stops at first draft after three answers, with no research or acceptance', async (scenario) => {
  const cwd = await mkdtemp(join(tmpdir(), 'storyboard-benchmark-test-'));
  try {
    const models = fakeModels();
    const env = { STORYBOARD_LOCAL_MODEL: 'fake', OLLAMA_HOST: 'localhost', STORYBOARD_FRONTIER_MODEL: 'fake' };
    const report = await interview(scenario, cwd, run, { models: () => models, now: () => new Date().toISOString() }, env);
    expect(report.intent.missing).toEqual([]);
    expect(report.constraints.missing).toEqual([]);
    expect(report.checkForUnsupportedClaims).toEqual([]);
    expect(models.calls.research).toHaveLength(0);
    expect(models.calls.interpret[0]?.said.map((answer) => answer.answer)).toEqual(scenario.answers);
    await expect(readFile(join(cwd, 'keyframes.md'))).rejects.toMatchObject({ code: 'ENOENT' });
  } finally {
    await rm(cwd, { recursive: true, force: true });
  }
});
