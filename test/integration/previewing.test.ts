import { mkdtemp, readdir, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterEach, beforeEach, describe, expect, test } from 'vitest';

import { run } from '../../src/cli.js';
import { fakeModels, type FakeModels, type Script } from '../helpers/fake-models.js';

// Two clients on one session: what a person reviewed is what gets published, or nothing is. One
// client previews the staged plan and accepts by its revision. The other corrects the session in
// between, edits the staged file, or gets there first, and the accept refuses rather than publish
// on the strength of an older review. A turn that waited on a model while another client moved the
// session on adds nothing, so the log still replays. The models are the fake edge; the store, the
// log and `keyframes check` are the real ones.

const ENV = { STORYBOARD_LOCAL_MODEL: 'test', STORYBOARD_FRONTIER_MODEL: 'test', OLLAMA_HOST: 'localhost' };
const ANSWERS = { 'intake-1': 'Notes for one writer.', 'intake-2': 'A writer finds a note. Two weekends.', 'intake-3': 'Never send a note anywhere.' };

type Shown = { readonly kind: string; readonly id?: string; readonly problem?: string; readonly text?: string; readonly revision?: string; readonly path?: string; readonly exists?: boolean };

let project = '';
const root = () => join(project, 'keyframes.md');
const staged = () => join(project, '.storyboard', 'notes', 'draft', 'keyframes.md');
const log = () => readFile(join(project, '.storyboard', 'notes', 'answers.jsonl'), 'utf8');

beforeEach(async () => {
  project = await mkdtemp(join(tmpdir(), 'storyboard-previewing-'));
});

afterEach(async () => {
  await rm(project, { recursive: true, force: true });
});

/** A client of the session "notes", with models of its own, and the object each of its commands prints. */
const client = (script: Script = {}, wrap: (models: FakeModels) => FakeModels = (models) => models) => {
  const models = wrap(fakeModels(script));
  const command = async (args: readonly string[], answers: Readonly<Record<string, string>> = {}) => {
    let stdout = '';
    const code = await run([args[0] ?? '', 'notes', ...args.slice(1), '--json'], {
      stdout: (text) => { stdout += text; },
      stderr: () => undefined,
      stdin: () => Promise.resolve(Object.keys(answers).length === 0 ? '' : JSON.stringify(answers)),
      env: args[0] === 'turn' ? ENV : {},
      cwd: project,
    }, { models: () => models, now: () => '2026-12-23T12:00:00.000Z' });
    return { code, shown: JSON.parse(stdout) as Shown };
  };
  /** Passes chunks until the playback asks for the accept. */
  const passAll = async (): Promise<void> => {
    let { shown } = await command(['turn', '--no-input']);
    while (shown.kind === 'chunk') {
      ({ shown } = await command(['turn'], { [shown.id ?? '']: '' }));
    }
    expect(shown.kind).toBe('accept');
  };
  return {
    models,
    command,
    passAll,
    /** Starts a quick session, answers it and reviews its draft to the end. */
    review: async (): Promise<void> => {
      await command(['turn', '--quick', '--no-input']);
      await command(['turn'], ANSWERS);
      await passAll();
    },
    preview: () => command(['preview']),
    accept: (revision = '') => command(['turn', '--accept', '--revision', revision]),
  };
};

/** Every file in the project, with when it last changed. */
const files = async (): Promise<readonly string[]> => {
  const names = await readdir(project, { recursive: true });
  return Promise.all(names.toSorted().map(async (name) => `${name} ${(await stat(join(project, name))).mtimeMs}`));
};

/** What a client that lost the race is told, and that nothing was published. */
const refusedAs = async (result: { readonly code: number; readonly shown: Shown }, code: number, problem: string): Promise<void> => {
  expect(result).toMatchObject({ code, shown: { problem: expect.stringContaining(problem) } });
  await expect(readFile(root(), 'utf8')).rejects.toThrow();
};

describe('a preview', () => {
  test('writes nothing, and its accept publishes exactly the text it showed', async () => {
    const studio = client();
    await studio.review();
    const before = await files();
    const { code, shown } = await studio.preview();
    expect(code).toBe(0);
    expect(await files()).toEqual(before);
    expect((await studio.accept(shown.revision)).shown).toMatchObject({ kind: 'accepted', path: root() });
    expect(await readFile(root(), 'utf8')).toBe(shown.text);
  });

  test('says when a plan is already there, which the accept leaves as it was', async () => {
    const studio = client();
    await studio.review();
    await writeFile(root(), '# mine\n');
    const { shown } = await studio.preview();
    expect(shown.exists).toBe(true);
    expect(await studio.accept(shown.revision)).toMatchObject({ code: 1, shown: { kind: 'refused', problem: expect.stringContaining('never writes over one') } });
    expect(await readFile(root(), 'utf8')).toBe('# mine\n');
  });
});

describe('a second client between the preview and the accept', () => {
  test('that corrects the plan leaves nothing to accept, and the old revision is still refused once it has been reviewed again', async () => {
    const studio = client();
    await studio.review();
    const seen = (await studio.preview()).shown;

    const terminal = client({ interpret: [[{ slot: 'done', status: 'clear', value: ['A writer finds a note. Two Saturdays.'] }]] });
    const waiting = (await terminal.command(['turn', '--no-input'])).shown;
    await terminal.command(['turn'], { [waiting.id ?? '']: 'I meant two Saturdays.' });
    await refusedAs(await studio.accept(seen.revision), 2, "there's no draft to accept yet");

    await terminal.passAll();
    await refusedAs(await studio.accept(seen.revision), 1, 'no longer the one you reviewed');

    const fresh = (await studio.preview()).shown;
    expect(fresh.text).toContain('Two Saturdays');
    expect(fresh.revision).not.toBe(seen.revision);
    expect((await studio.accept(fresh.revision)).code).toBe(0);
    expect(await readFile(root(), 'utf8')).toBe(fresh.text);
  });

  test('that edits the staged file by hand stops both the preview and the accept', async () => {
    const studio = client();
    await studio.review();
    const { revision } = (await studio.preview()).shown;
    await writeFile(staged(), `${await readFile(staged(), 'utf8')}\nSlipped in.\n`);
    await refusedAs(await studio.preview(), 2, 'changed after review');
    await refusedAs(await studio.accept(revision), 1, 'changed after review');
  });

  test('that accepts first leaves the same revision accepted, and any other one refused', async () => {
    const studio = client();
    await studio.review();
    const { revision } = (await studio.preview()).shown;
    expect((await client().command(['turn', '--accept'])).shown.kind).toBe('accepted');
    const before = await log();
    expect(await studio.accept(revision)).toMatchObject({ code: 0, shown: { kind: 'accepted', path: root() } });
    expect(await studio.accept('0'.repeat(64))).toMatchObject({ code: 1, shown: { kind: 'refused' } });
    expect(await log()).toBe(before);
  });
});

test('an accept with no revision still works as it did, for the clients that send none', async () => {
  const studio = client();
  await studio.review();
  expect((await studio.command(['turn', '--accept'])).shown).toMatchObject({ kind: 'accepted', path: root() });
});

test('a turn that waited on a model while another client answered adds nothing, and the log still replays', async () => {
  const other = client();
  await other.command(['turn', '--quick', '--no-input']);
  // The slow client's model answers only once the other client has submitted the same round.
  const slow = client({}, (models) => ({
    ...models,
    interpret: async (input) => {
      await other.command(['turn'], ANSWERS);
      return models.interpret(input);
    },
  }));
  const lost = await slow.command(['turn'], { 'intake-1': 'Something else.' });
  expect(lost).toMatchObject({ code: 2, shown: { kind: 'error', problem: expect.stringContaining('moved this session on') } });
  expect(await log()).not.toContain('Something else.');
  expect((await slow.command(['status'])).shown).toMatchObject({ next: 'play', answers: Object.entries(ANSWERS).map(([id, text]) => ({ id, text, sent: true })) });
});

test("status gives what the person said beside its question, and marks an answer whose round still waits", async () => {
  const studio = client();
  await studio.command(['turn', '--quick', '--no-input']);
  await writeFile(join(project, '.storyboard', 'notes', 'pending.json'), JSON.stringify({ 'intake-1': 'Notes for one writer.' }));
  expect((await studio.command(['status'])).shown).toMatchObject({
    next: 'answer', saved: 1, answers: [{ id: 'intake-1', question: "What is it, and who's it for?", text: 'Notes for one writer.', sent: false }],
  });
});
