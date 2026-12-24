import { mkdtemp, readdir, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterEach, beforeEach, describe, expect, test } from 'vitest';

import { run } from '../cli.js';
import type { Drafted, Drafting, Interpreting, Models } from '../models/index.js';

// Previewing a plan that was already accepted: `storyboard preview` shows it again only while the
// published keyframes.md is still the bytes that were accepted, and says why when it isn't. Every
// call here goes through the CLI, onto the real store, log and `keyframes check`. The models are a
// small fake that only a quick session's first draft needs, and a preview must never call them.

const ENV = { STORYBOARD_LOCAL_MODEL: 'test', STORYBOARD_FRONTIER_MODEL: 'test', OLLAMA_HOST: 'localhost' };
const ANSWERS = { 'intake-1': 'Notes for one writer.', 'intake-2': 'A writer finds a note. Two weekends.', 'intake-3': 'Never send a note anywhere.' };

type Update = Extract<Awaited<ReturnType<Models['interpret']>>, { ok: true }>['value'][number];
type Item = Drafted['items'][number];

const SECTIONS = ['principles', 'constraints', 'decisions', 'taste', 'questions', 'ideas'] as const;
const sectionOf = (lands: string): Item['section'] | undefined => SECTIONS.find((section) => section === lands);

/** Each answer as the whole value of the slots its question asked about, Clear. */
const echo = ({ said }: Interpreting): readonly Update[] => {
  const values = new Map<string, string[]>();
  for (const { about, answer } of said) {
    for (const slot of about) values.set(slot, [...(values.get(slot) ?? []), answer]);
  }
  return [...values].map(([slot, value]) => ({ slot, status: 'clear', value }));
};

/** Every Clear slot's statements as items in its section, and a question for each open slot. */
const itemize = ({ slots, open }: Drafting): Drafted => {
  const intent = slots.filter((slot) => slot.lands === 'intent').flatMap((slot) => slot.value);
  return {
    intent: intent.length === 0 ? 'Nothing is known of it yet.' : intent.join(' '),
    items: slots.flatMap((slot) => {
      const section = sectionOf(slot.lands);
      if (section === undefined || slot.status !== 'clear') return [];
      return slot.value.map((text, index) => ({ section, slug: `${slot.id}-${index + 1}`, text, because: section === 'decisions' ? 'The person said so.' : null, heldBy: null }));
    }),
    open: open.map(({ slot }) => ({ slot, slug: `open-${slot}`, text: `What's still open about ${slot}?`, from: null })),
  };
};

/** How many times any model was asked anything. */
let calls = 0;

/** A call a quick session never makes. */
const never = (problem: string) => {
  calls += 1;
  return Promise.resolve({ ok: false as const, problem });
};

const models: Models = {
  classify: () => {
    calls += 1;
    return Promise.resolve({ ok: true as const, value: { work: 'product' as const, size: 'medium' as const } });
  },
  interpret: (input) => {
    calls += 1;
    return Promise.resolve({ ok: true as const, value: echo(input) });
  },
  phrase: () => never('A quick session asks nothing after intake.'),
  research: () => never('A quick session does no research.'),
  draft: (input) => {
    calls += 1;
    return Promise.resolve({ ok: true as const, value: itemize(input) });
  },
  dispose: () => Promise.resolve(),
};

type Shown = { readonly kind: string; readonly id?: string; readonly problem?: string; readonly text?: string; readonly revision?: string; readonly path?: string; readonly exists?: boolean; readonly next?: string };

let project = '';
const root = () => join(project, 'keyframes.md');
const staged = () => join(project, '.storyboard', 'notes', 'draft', 'keyframes.md');
const logFile = () => join(project, '.storyboard', 'notes', 'answers.jsonl');

beforeEach(async () => {
  project = await mkdtemp(join(tmpdir(), 'storyboard-review-'));
  calls = 0;
});

afterEach(async () => {
  await rm(project, { recursive: true, force: true });
});

/** One command of the session "notes", and the object it prints. */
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

/** A quick session, answered, reviewed to the end and accepted by the revision its preview showed. Gives that revision. */
const accepted = async (): Promise<string> => {
  await command(['turn', '--quick', '--no-input']);
  let { shown } = await command(['turn'], ANSWERS);
  while (shown.kind === 'chunk') {
    ({ shown } = await command(['turn'], { [shown.id ?? '']: '' }));
  }
  expect(shown.kind).toBe('accept');
  const { revision = '' } = (await command(['preview'])).shown;
  expect((await command(['turn', '--accept', '--revision', revision])).shown.kind).toBe('accepted');
  return revision;
};

/** Every path in the project with its bytes, so a write of any kind shows. */
const files = async (): Promise<readonly string[]> => {
  const names = (await readdir(project, { recursive: true })).toSorted();
  return Promise.all(names.map(async (name) => {
    const path = join(project, name);
    return (await stat(path)).isDirectory() ? `${name}/` : `${name} ${(await readFile(path)).toString('base64')}`;
  }));
};

/** Where the session says it is. */
const next = async (): Promise<string | undefined> => (await command(['status'])).shown.next;

/** Previews, expecting a refusal in exactly these words, and checks the preview moved nothing and wrote nothing. */
const refusedAs = async (problem: string): Promise<void> => {
  const before = await files();
  const asked = calls;
  expect(await command(['preview'])).toEqual({ code: 2, shown: { kind: 'error', problem } });
  expect(await files()).toEqual(before);
  expect(await next()).toBe('accepted');
  expect(calls).toBe(asked);
};

describe('previewing a plan that was accepted', () => {
  test('shows the published bytes under the revision they were accepted by, and moves nothing, writes nothing and asks no model', async () => {
    const revision = await accepted();
    const before = await files();
    const asked = calls;
    const { code, shown } = await command(['preview']);
    expect(code).toBe(0);
    expect(shown).toMatchObject({ kind: 'preview', revision, path: root(), exists: true });
    expect(shown.text).toBe(await readFile(root(), 'utf8'));
    expect(await files()).toEqual(before);
    expect(await next()).toBe('accepted');
    expect(calls).toBe(asked);
  });

  test('as text, says it is the accepted plan and that it still passes its check, with nothing about accepting it', async () => {
    await accepted();
    let stdout = '';
    const code = await run(['preview', 'notes'], {
      stdout: (text) => { stdout += text; },
      stderr: () => undefined,
      stdin: () => Promise.resolve(''),
      env: {},
      cwd: project,
    }, { models: () => models, now: () => '2026-12-23T12:00:00.000Z' });
    expect(code).toBe(0);
    const tail = stdout.slice(stdout.lastIndexOf('\n---\n') + 5);
    expect(tail.startsWith(`This is the accepted plan, exactly as it is at ${root()}.\nkeyframes check still passes it.\n`)).toBe(true);
    expect(tail).not.toMatch(/accepting|--accept/i);
    // The JSON is as it was: no field says it was accepted.
    expect(Object.keys((await command(['preview'])).shown).toSorted()).toEqual(['check', 'exists', 'kind', 'path', 'revision', 'text']);
  });

  test('accepting again after it writes nothing, and any other revision is refused', async () => {
    const revision = await accepted();
    expect((await command(['preview'])).code).toBe(0);
    const before = await files();
    expect((await command(['turn', '--accept', '--revision', revision])).shown).toMatchObject({ kind: 'accepted', path: root() });
    expect((await command(['turn', '--accept', '--revision', '0'.repeat(64)])).shown).toMatchObject({ kind: 'refused' });
    expect(await files()).toEqual(before);
  });

  test('is refused once the published plan has been edited', async () => {
    await accepted();
    await writeFile(root(), `${await readFile(root(), 'utf8')}\nSlipped in.\n`);
    await refusedAs('keyframes.md has changed since it was accepted.');
  });

  test('is refused, in its own words, once the published plan is gone', async () => {
    await accepted();
    await rm(root());
    await refusedAs('keyframes.md is no longer in the project.');
  });

  test('is refused when the staged copy its check reads has changed, though the published plan has not', async () => {
    await accepted();
    await writeFile(staged(), `${await readFile(staged(), 'utf8')}\nSlipped in.\n`);
    await refusedAs('The staged copy of the accepted plan has changed, so its check cannot be shown.');
  });

  test('is refused plainly for a session an older version accepted, which kept no copy of the plan', async () => {
    await accepted();
    // An older log's drafts carried their chunks alone.
    const lines = (await readFile(logFile(), 'utf8')).split('\n').filter(Boolean).map((line) => {
      const fields = Object.entries(JSON.parse(line) as Record<string, unknown>);
      const drafted = fields.some(([name, value]) => name === 'kind' && value === 'drafted');
      return JSON.stringify(Object.fromEntries(drafted ? fields.filter(([name]) => name !== 'plan' && name !== 'asides') : fields));
    });
    expect(lines.join('\n')).not.toContain('"plan"');
    await writeFile(logFile(), `${lines.join('\n')}\n`);
    await refusedAs('This plan was accepted by an older version of storyboard, which kept no copy of it to compare keyframes.md with.');
  });
});
