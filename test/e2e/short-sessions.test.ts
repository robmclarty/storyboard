import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterEach, beforeEach, expect, test } from 'vitest';

import { run } from '../../src/cli.js';
import { fakeModels } from '../helpers/fake-models.js';

let cwd = '';
let models = fakeModels();
const env = { STORYBOARD_LOCAL_MODEL: 'test', STORYBOARD_FRONTIER_MODEL: 'test', OLLAMA_HOST: 'localhost' };
const notes = ['Notes for one writer.', 'A writer can retrieve a note. One week.', 'No syncing.'];
const folder = () => join(cwd, '.storyboard', 'notes');
const log = () => readFile(join(folder(), 'answers.jsonl'), 'utf8');

beforeEach(async () => {
  cwd = await mkdtemp(join(tmpdir(), 'storyboard-break-'));
  models = fakeModels();
});

afterEach(async () => {
  await rm(cwd, { recursive: true, force: true });
});

const command = async (args: string[], lines: string[] = [], stdin = '') => {
  let stdout = '';
  let stderr = '';
  const prompts: string[] = [];
  const code = await run(args, {
    cwd, env: args[0] === 'turn' ? env : {},
    stdin: () => Promise.resolve(stdin),
    ask: (prompt) => {
      prompts.push(prompt);
      return Promise.resolve(lines[prompts.length - 1] ?? null);
    },
    stdout: (text) => { stdout += text; },
    stderr: (text) => { stderr += text; },
  }, {
    models: () => {
      if (args[0] !== 'turn') throw new Error('Unexpected model use');
      return models;
    },
    now: () => new Date().toISOString(),
  });
  return { code, stdout, stderr, prompts };
};

test('pause, rate and resume a quick interview with no repeated question, search or extra prompt', async () => {
  const first = await command(['turn', 'notes', '--quick'], [notes[0] ?? '', '/rate 4 Too abstract', '/pause']);
  expect(first.stdout).toContain('Paused. Resume with storyboard turn notes');
  expect(first.stdout).toContain('Rating saved locally.');
  expect(models.calls.interpret).toHaveLength(0);
  const before = await log();
  expect(before).not.toContain('Too abstract');
  expect(JSON.parse((await command(['status', 'notes', '--json'])).stdout)).toMatchObject({
    saved: 1, next: 'answer', quick: true, ratings: [{ annoyance: 4, stage: 'answer', note: 'Too abstract' }],
  });
  expect((await command(['rate', '9', 'notes'])).code).toBe(2);
  expect((await command(['rate', '2', 'notes', '--note', 'Short enough'])).code).toBe(0);
  const paused = await command(['status', 'notes']);
  expect(paused.stdout).toContain('Annoyance · 2/5');
  expect(paused.stdout).toContain('Last answer · Notes for one writer.');
  expect(paused.stdout).toContain('Quick interview · 1 of 3 answers saved');
  expect(paused.stdout).toContain('Next · What would make it a success');
  expect(paused.stdout).not.toContain('Still open');
  expect(await log()).toBe(before);
  const again = await command(['turn', 'notes'], notes.slice(1));
  expect(again.code).toBe(0);
  expect(again.stdout).toContain('Last answer · Notes for one writer.');
  expect(again.stdout).not.toContain('intake-1');
  expect(again.stdout).toContain('Working brief');
  expect(again.stdout).toContain('## Constraints');
  expect(models.calls.interpret[0]?.said.map((a) => a.answer)).toEqual(notes);
  expect(JSON.stringify(models.calls)).not.toContain('Too abstract');
  expect(models.calls.research).toHaveLength(0);
  expect(models.calls.phrase).toHaveLength(0);
  expect(models.calls.draft).toHaveLength(1);
  expect(JSON.parse((await command(['status', 'notes', '--json'])).stdout)).toMatchObject({
    saved: 0, next: 'play', metrics: { answered: 3, offered: 3, drafts: 1, rounds: 1, secondsToAccept: null },
  });
  expect(await readFile(join(folder(), 'pending.json'), 'utf8')).toBe('{}');
});

test('a failed interpretation keeps all completed answers available to retry', async () => {
  models = fakeModels({ interpret: [{ fail: 'Unavailable' }] });
  expect((await command(['turn', 'notes', '--quick'], notes)).code).toBe(2);
  const retry = await command(['turn', 'notes']);
  expect(retry.prompts[0]).toContain("What's wrong or missing?");
  expect(models.calls.interpret[1]?.said.map((a) => a.answer)).toEqual(notes);
});

test('an early draft includes the partial round and never records the control word', async () => {
  const result = await command(['turn', 'notes'], ['A planner', '/draft']);
  expect(result.stdout).toContain('Chunk 1');
  expect(models.calls.interpret[0]?.said.map((a) => a.answer)).toEqual(['A planner']);
  expect(await log()).not.toContain('/draft');
});

test('a checkpoint is safe to resume and correct before skipping research or drafting', async () => {
  const waiting = await command(['turn', 'notes'], [...notes, 'My notes.', 'A journal.', 'An empty folder.', '/pause']);
  expect(waiting.stdout).toContain('Working brief');
  expect(waiting.stdout).toContain('Limits · No syncing.');
  expect((await command(['turn', 'notes', '--no-input'])).stdout).toContain('Working brief');
  const before = await log();
  expect((await command(['turn', 'notes', '--accept'])).code).toBe(2);
  expect(await log()).toBe(before);
  expect(models.calls.research).toHaveLength(0);
  const corrected = fakeModels({ interpret: [[{ slot: 'audience', status: 'clear', value: ['Novelists only.'] }]] });
  models = corrected;
  const resumed = await command(['turn', 'notes'], ['Novelists only.', '/pause']);
  expect(resumed.stdout).toContain('Who · Novelists only.');
  expect(await log()).toContain('"kind":"reframed"');
  const next = await command(['turn', 'notes', '--json', '--skip-research']);
  expect(JSON.parse(next.stdout)).toMatchObject({ kind: 'questions', lens: 'intent' });
  expect(models.calls.research).toHaveLength(0);
  expect(models.calls.phrase[0]?.slots.find((slot) => slot.id === 'audience')?.value).toEqual(['Novelists only.']);
  expect((await command(['status', 'notes'])).stdout).toContain('Skipped web research.');
});

test('a spec lifts accepted scenarios and asks only for gaps, then publishes the preview once', async () => {
  models = fakeModels({ draft: [{
    intent: 'Private notes.',
    items: [{ section: 'scenarios', slug: 'search', text: 'The writer finds a note.', because: null }],
    open: [],
  }] });
  expect((await command(['spec', 'notes'])).code).toBe(2);
  const ready = await command(['turn', 'notes', '--quick'], [...notes, '', '', 'y']);
  expect(ready.stdout).toContain('Accepted:');
  expect((await command(['spec', 'notes', '--accept'])).code).toBe(2);
  const rated = await command(['spec', 'notes', '--ask'], ['/rate 4 Too many prompts', '/pause']);
  expect(rated.stdout).not.toContain('Too many prompts');
  expect((await command(['status', 'notes', '--json'])).stdout).toContain('"stage":"spec"');
  const preview = await command(['spec', 'notes', '--ask'], ['Keep the note.', 'No sync.', 'pnpm check']);
  expect(preview.stderr).toBe('');
  expect(preview.prompts).toHaveLength(3);
  expect(preview.stdout).toContain('S1 (search)');
  expect(preview.stdout).toContain('pnpm check');
  expect(preview.stdout).toContain('Keep the note.');
  expect((await command(['spec', 'notes', '--ask'])).prompts).toEqual([]);
  await writeFile(join(folder(), 'spec.md'), 'Changed after review.');
  expect((await command(['spec', 'notes', '--accept'])).code).toBe(2);
  expect((await command(['spec', 'notes'])).stdout).toEqual(preview.stdout);
  const root = join(cwd, 'keyframes.md');
  const plan = await readFile(root);
  await writeFile(root, 'New project decisions.');
  expect((await command(['spec', 'notes', '--accept'])).stderr).toContain('published root');
  // A part's Map entry, added by hand in storyboard's words, leaves the root standing for a spec.
  await writeFile(root, `${plan.toString()}\n## Map\n\n- **M1 (sync)**: The sync rules, in their own plan.\n  - paths: docs/plans/sync/\n`);
  expect((await command(['spec', 'notes', '--accept'])).code).toBe(0);
  expect(await readFile(join(cwd, 'spec.md'), 'utf8')).toBe(preview.stdout);
  expect((await command(['spec', 'notes', '--accept'])).code).toBe(2);
});

test('explicit source selections stay with intake when a project changes during a break', async () => {
  await writeFile(join(cwd, 'decisions.md'), '- C4: Never print a note.\n- D9: Superseded choice.\n');
  const args = ['turn', 'notes', '--existing', '--quick', '--json', '--from'];
  expect((await command([...args, 'D9'])).code).toBe(2);
  const intake = await command([...args, 'C4']);
  expect(intake.stdout).toContain('Selected for the root plan');
  await writeFile(join(cwd, 'decisions.md'), 'New wording.');
  const resumed = await command(['turn', 'notes'], notes);
  expect(resumed.code).toBe(0);
  expect(models.calls.draft[0]?.confirmed).toEqual([{ source: 'decisions.md:1', text: 'C4: Never print a note.' }]);
  expect(await readFile(join(folder(), 'sources.md'), 'utf8')).toContain('Unmapped');
});

test('switching from a paused terminal to JSON preserves earlier answers and only asks for the rest', async () => {
  await command(['turn', 'notes', '--quick'], ['A private journal.', '/pause']);
  const waiting = await command(['turn', 'notes', '--json']);
  expect(waiting.stdout).not.toContain('intake-1');
  expect(waiting.stdout).toContain('intake-2');
  const draft = await command(['turn', 'notes', '--json'], [], '{"intake-2":"One week.","intake-3":"Never lose a page."}');
  expect(draft.code).toBe(0);
  expect(models.calls.interpret[0]?.said.map((a) => a.answer)).toEqual(['A private journal.', 'One week.', 'Never lose a page.']);
});

test('done after a break submits the saved answer while quick never silently changes an existing session', async () => {
  await command(['turn', 'notes'], ['A reader.', '/pause']);
  expect((await command(['turn', 'notes', '--quick'])).stderr).toContain('--done');
  const draft = await command(['turn', 'notes', '--done']);
  expect(draft.stdout).toContain('Chunk 1');
  expect(models.calls.interpret[0]?.said.map((a) => a.answer)).toEqual(['A reader.']);
});
