import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterAll, beforeAll, describe, expect, test } from 'vitest';

import { run } from '../../src/cli.js';
import { fakeModels, type FakeModels, type Script } from '../helpers/fake-models.js';

// A front end that shows the staged plan before its accept, such as Storyboard Studio, reads
// `storyboard preview --json`, the revision it sends back, and the progress a turn reports. The
// README's table of fields is that contract: this drives real sessions through the CLI and holds
// what it prints to the table, as the turn contract does for the skill.

/** The README's section on the preview, up to the next heading. */
const SECTION = (() => {
  const readme = readFileSync(new URL('../../README.md', import.meta.url), 'utf8');
  const [, after = ''] = readme.split('### Read the exact plan before accepting it\n');
  return after.split('\n#')[0] ?? '';
})();

const ENV = { STORYBOARD_LOCAL_MODEL: 'qwen-test:1b', OLLAMA_HOST: 'mini.local', STORYBOARD_FRONTIER_MODEL: 'claude-test-1' };

const ANSWERS = '{"intake-1": "Notes for one writer.", "intake-2": "A writer finds a note. Two weekends.", "intake-3": "Never send a note anywhere."}';

type Json = Readonly<Record<string, unknown>>;

/** The fields the README's preview table names, by the object they're in: the preview itself, or its `check`. */
const documented = (): { readonly own: readonly string[]; readonly check: readonly string[] } => {
  const names = [...SECTION.matchAll(/^\| `((?:check\.)?[a-z]+)` \| /gm)].map((match) => match[1] ?? '');
  return { own: names.filter((name) => !name.includes('.')), check: names.filter((name) => name.includes('.')).map((name) => name.slice('check.'.length)) };
};

/** One command in `project`: its exit code, the one object it printed, and the objects it wrote to stderr. */
const command = async (project: string, args: readonly string[], { models, stdin = '' }: { models?: FakeModels; stdin?: string } = {}) => {
  let stdout = '';
  let stderr = '';
  const code = await run([...args, '--json'], {
    stdout: (text) => { stdout += text; },
    stderr: (text) => { stderr += text; },
    stdin: () => Promise.resolve(stdin),
    // A preview is local, so it has to work with none of the model settings.
    env: models ? ENV : {},
    cwd: project,
  }, {
    models: () => {
      if (!models) throw new Error('A preview never opens a model.');
      return models;
    },
    now: () => '2026-12-23T12:00:00.000Z',
  });
  expect(stdout.trim().split('\n')).toHaveLength(1);
  return { code, shown: JSON.parse(stdout) as Json, stderr };
};

/** The progress lines a turn wrote, each one an object on a line of its own. */
const steps = (stderr: string): readonly Json[] => stderr.split('\n').filter(Boolean).map((line) => JSON.parse(line) as Json);

/** A quick session in `project`, passed through to the end of its playback, and the progress of the turn that drafted it. */
const reviewed = async (project: string, script: Script) => {
  const models = fakeModels(script);
  await command(project, ['turn', '--quick', '--no-input'], { models });
  const drafted = await command(project, ['turn', '--progress'], { models, stdin: ANSWERS });
  let { shown } = drafted;
  while (shown['kind'] === 'chunk') {
    ({ shown } = await command(project, ['turn'], { models, stdin: JSON.stringify({ [String(shown['id'])]: '' }) }));
  }
  expect(shown['kind']).toBe('accept');
  return { models, progress: steps(drafted.stderr) };
};

/** A draft whose check fails twice, so its one retry doesn't save it. */
const FAILING: Script = {
  draft: [0, 1].map(() => ({
    intent: 'Notes for one writer.',
    items: [{ section: 'principles' as const, slug: 'cites', text: 'Simple over complete, as [D9 (sync)] settles.', because: null }],
    open: [],
  })),
};

describe('storyboard preview --json, as a front end reads it', () => {
  const projects: string[] = [];
  let clean: Json = {};
  let failing: Json = {};
  let progress: readonly Json[] = [];
  let project = '';

  const folder = async (): Promise<string> => {
    const made = await mkdtemp(join(tmpdir(), 'storyboard-preview-'));
    projects.push(made);
    return made;
  };

  beforeAll(async () => {
    project = await folder();
    ({ progress } = await reviewed(project, {}));
    clean = (await command(project, ['preview', '--dir', project])).shown;
    const broken = await folder();
    await reviewed(broken, FAILING);
    failing = (await command(broken, ['preview'])).shown;
  });

  afterAll(async () => {
    await Promise.all(projects.map((made) => rm(made, { recursive: true, force: true })));
  });

  test("carries exactly the fields the README's table names", () => {
    const { own, check } = documented();
    expect(own.length).toBeGreaterThan(0);
    for (const shown of [clean, failing]) {
      expect(Object.keys(shown).toSorted()).toEqual([...own, 'check'].toSorted());
      expect(Object.keys(shown['check'] as object).toSorted()).toEqual([...check].toSorted());
    }
  });

  test('gives the staged file word for word, where it would go, and a revision that names those bytes', async () => {
    const slug = project.split('/').at(-1) ?? '';
    const staged = await readFile(join(project, '.storyboard', slug, 'draft', 'keyframes.md'), 'utf8');
    expect(clean).toMatchObject({
      kind: 'preview', text: staged, path: join(project, 'keyframes.md'), exists: false,
      revision: createHash('sha256').update(staged).digest('hex'),
      check: { verdict: 'passed', problem: null },
    });
  });

  test("gives a failed check's problem and findings, each with its line, severity and message", () => {
    expect(failing).toMatchObject({ kind: 'preview', check: { verdict: 'failed', problem: expect.stringContaining('keyframes check') } });
    const { findings } = failing['check'] as { findings: readonly Json[] };
    expect(findings.length).toBeGreaterThan(0);
    for (const finding of findings) {
      expect(Object.keys(finding).toSorted()).toEqual(['code', 'line', 'message', 'severity']);
    }
  });

  test('prints a problem as an error object and exits 2, before there is a reviewed draft', async () => {
    const early = await folder();
    await command(early, ['turn', '--no-input'], { models: fakeModels() });
    const { code, shown, stderr } = await command(early, ['preview']);
    expect(code).toBe(2);
    expect(shown).toEqual({ kind: 'error', problem: expect.stringContaining("there's no reviewed draft to preview") });
    expect(stderr).toContain("there's no reviewed draft to preview");
  });

  test("a turn's progress is an object a line on stderr, each a kind and its text", () => {
    expect(progress.map((step) => Object.keys(step))).toEqual(progress.map(() => ['kind', 'text']));
    expect(progress.map((step) => step['kind'])).toEqual(progress.map(() => 'progress'));
    const texts = progress.map((step) => String(step['text']));
    expect(texts[0]).toBe('Reading your answers…');
    expect(texts.at(-1)).toBe('Drafting keyframes.md…');
  });

  test('without --progress a turn writes nothing to stderr', async () => {
    const quiet = await command(await folder(), ['turn', '--quick'], { models: fakeModels(), stdin: '' });
    expect(quiet.stderr).toBe('');
  });
});
