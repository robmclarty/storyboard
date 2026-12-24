import { readFileSync } from 'node:fs';
import { mkdir, mkdtemp, readdir, readFile, rm, symlink, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { basename, join } from 'node:path';

import { make_stub_engine } from 'fascicle/testing';
import { afterEach, beforeEach, describe, expect, test } from 'vitest';

import { live, run, type Io, type Shell } from '../cli.js';
import { modelsOn, type Settings } from '../models/index.js';

// The CLI's own work: its arguments, stdin, settings and output. The interview itself is the e2e
// test's. No call here reaches a model: the shell's models run on a stub engine with no replies, so
// a call that reached one would fail.

/** The settings for the default provider, the claude CLI, which takes no key. */
const ENV = {
  STORYBOARD_LOCAL_MODEL: 'qwen-test:1b',
  OLLAMA_HOST: 'mini.local',
  STORYBOARD_FRONTIER_MODEL: 'claude-test-1',
};

let cwd = '';
let disposed = 0;
let opened: Settings[] = [];

/** A shell whose models can't answer, counting how often they're let go and keeping the settings they were opened with. */
const shell: Shell = {
  models: (settings) => {
    opened.push(settings);
    const models = modelsOn(make_stub_engine([]), { local: 'qwen-test:1b', frontier: settings.frontier });
    return {
      ...models,
      dispose: async () => {
        disposed += 1;
        await models.dispose();
      },
    };
  },
  now: () => '2026-10-29T12:00:00.000Z',
};

/** A person at a terminal who types `lines` in order, then ends the input, and every prompt they were asked under. */
const typing = (...lines: readonly string[]): { readonly ask: NonNullable<Io['ask']>; readonly prompts: string[] } => {
  const prompts: string[] = [];
  return {
    prompts,
    ask: (prompt) => {
      prompts.push(prompt);
      return Promise.resolve(lines[prompts.length - 1] ?? null);
    },
  };
};

/** Runs the CLI with `argv`, stdin and the environment given, at a terminal when `ask` is, and collects what it wrote and its exit code. */
const capture = async (argv: readonly string[], { stdin = '', env = ENV, ask }: { stdin?: string; env?: Io['env']; ask?: NonNullable<Io['ask']> } = {}) => {
  let stdout = '';
  let stderr = '';
  const io: Io = {
    stdout: (text) => {
      stdout += text;
    },
    stderr: (text) => {
      stderr += text;
    },
    stdin: () => Promise.resolve(stdin),
    ...(ask === undefined ? {} : { ask }),
    env,
    cwd,
  };
  const code = await run(argv, io, shell);
  return { code, stdout, stderr };
};

beforeEach(async () => {
  cwd = await mkdtemp(join(tmpdir(), 'storyboard-cli-'));
  disposed = 0;
  opened = [];
});

afterEach(async () => {
  await rm(cwd, { recursive: true, force: true });
});

describe('run', () => {
  test.each([[], ['--help'], ['-h'], ['help'], ['turn', '--help']])('prints help for %j and exits 0', async (...argv) => {
    const { code, stdout, stderr } = await capture(argv);
    expect(code).toBe(0);
    expect(stdout).toContain('Usage:');
    expect(stdout).toContain('storyboard turn [slug] [--dir <project>] [--json] [--done] [--accept] [--no-input]');
    expect(stdout).toContain('--no-input       never ask, even at a terminal');
    expect(stdout).toContain('A line ending in \\ carries on to the next, and the lines are joined with\none space.');
    expect(stdout).toContain('STORYBOARD_LOCAL_MODEL        the local model, such as qwen3:4b-instruct');
    expect(stdout).not.toContain('…');
    expect(stdout).toContain('STORYBOARD_FRONTIER_PROVIDER  claude-cli (the default), anthropic or openrouter');
    expect(stdout).toContain('STORYBOARD_FRONTIER_MODEL');
    expect(stdout).toContain('OPENROUTER_API_KEY');
    expect(stdout).toContain('claude-cli runs the claude command on your Claude login, with no tools, so it needs no key.');
    expect(stderr).toBe('');
  });

  test('prints the version in package.json', async () => {
    const pkg = JSON.parse(readFileSync(new URL('../../package.json', import.meta.url), 'utf8')) as { version: string };
    expect(await capture(['--version'])).toEqual({ code: 0, stdout: `${pkg.version}\n`, stderr: '' });
  });

  test('names an unknown argument on stderr and exits 2', async () => {
    const { code, stdout, stderr } = await capture(['interview']);
    expect(code).toBe(2);
    expect(stdout).toBe('');
    expect(stderr).toContain('unknown argument "interview"');
  });
});

test.each([
  ['turn', 'inkwell', '--json'], ['turn', 'inkwell', '--accept'], ['status', 'inkwell'], ['rate', '4', 'inkwell'], ['preview', 'inkwell', '--json'], ['spec', 'inkwell'],
])('%s stops at a link among the session files, before it reads or writes one', async (...argv) => {
  const folder = join(cwd, '.storyboard/inkwell');
  await mkdir(folder, { recursive: true });
  await writeFile(join(cwd, 'mine.txt'), 'mine\n');
  for (const name of ['answers.jsonl', 'brief.md']) {
    await symlink(join(cwd, 'mine.txt'), join(folder, name));
    const problem = `${join(folder, name)} must be a plain file, not a link.`;
    const { code, stdout, stderr } = await capture(argv);
    expect({ code, stderr }).toEqual({ code: 2, stderr: `storyboard: ${problem}\n` });
    expect(stdout).toBe(argv.includes('--json') ? `${JSON.stringify({ kind: 'error', problem })}\n` : '');
    await rm(join(folder, name));
  }
  expect(await readFile(join(cwd, 'mine.txt'), 'utf8')).toBe('mine\n');
  expect((await readdir(cwd, { recursive: true })).toSorted()).toEqual(['.storyboard', '.storyboard/inkwell', 'mine.txt']);
});

describe('storyboard turn', () => {
  test.each([
    [['turn', '--revision', 'abc'], 'Use --revision with --accept'],
    [['turn', '--progress'], 'Use --progress with --json'],
    [['preview', '--accept'], 'Usage:'],
  ])('refuses %j, which would do nothing, and exits 2', async (argv, problem) => {
    const { code, stdout, stderr } = await capture(argv);
    expect([code, stdout]).toEqual([2, '']);
    expect(stderr).toContain(problem);
    expect(await readdir(cwd)).toEqual([]);
  });

  test("asks intake's questions on the first call, in a session named for the project's folder", async () => {
    const { code, stdout, stderr } = await capture(['turn']);
    expect([code, stderr]).toEqual([0, '']);
    expect(stdout).toContain("intake-1: What is it, and who's it for?");
    expect(stdout).toContain('Answer on stdin as a JSON object keyed by these ids: intake-1, intake-2, intake-3, each value your answer in your own words.');
    expect(await readdir(join(cwd, '.storyboard'))).toEqual([basename(cwd)]);
    expect(disposed).toBe(1);
  });

  test('opens the models on the claude CLI by default, with no key', async () => {
    expect((await capture(['turn'])).code).toBe(0);
    expect(opened.map((settings) => settings.frontier)).toEqual([{ provider: 'claude-cli', model: 'claude-test-1' }]);
  });

  test.each([
    ['anthropic', 'ANTHROPIC_API_KEY'],
    ['openrouter', 'OPENROUTER_API_KEY'],
  ])('opens the models on %s with its key', async (provider, key) => {
    expect((await capture(['turn'], { env: { ...ENV, STORYBOARD_FRONTIER_PROVIDER: provider, [key]: 'sk-test' } })).code).toBe(0);
    expect(opened.map((settings) => settings.frontier)).toEqual([{ provider, model: 'claude-test-1', key: 'sk-test' }]);
  });

  test('takes the slug and the project folder it is given, the folder against where it runs', async () => {
    await mkdir(join(cwd, 'plans'));
    expect((await capture(['turn', 'inkwell', '--dir', 'plans'])).code).toBe(0);
    expect(await readdir(join(cwd, 'plans', '.storyboard'))).toEqual(['inkwell']);
  });

  test('prints what comes next as one JSON object under --json', async () => {
    const { code, stdout } = await capture(['turn', 'inkwell', '--json']);
    expect(code).toBe(0);
    const shown = JSON.parse(stdout) as { kind: string; lens: string; questions: { id: string }[] };
    expect([shown.kind, shown.lens, shown.questions.map((question) => question.id)]).toEqual(['questions', 'frame', ['intake-1', 'intake-2', 'intake-3']]);
  });

  test('exits 2 naming every model setting that is missing, before it writes anything', async () => {
    const env = { OLLAMA_HOST: 'mini.local', STORYBOARD_LOCAL_MODEL: 'q', STORYBOARD_FRONTIER_PROVIDER: 'anthropic' };
    const { code, stdout, stderr } = await capture(['turn'], { env });
    expect([code, stdout]).toEqual([2, '']);
    expect(stderr).toContain('storyboard: storyboard needs these settings in the environment:');
    expect(stderr).toContain('STORYBOARD_FRONTIER_MODEL');
    expect(stderr).toContain('ANTHROPIC_API_KEY');
    expect(stderr).not.toContain('OPENROUTER_API_KEY');
    expect(await readdir(cwd)).toEqual([]);
    expect(opened).toEqual([]);
  });

  test('exits 2 on a provider outside the three, naming them', async () => {
    const { code, stderr } = await capture(['turn'], { env: { ...ENV, STORYBOARD_FRONTIER_PROVIDER: 'bedrock' } });
    expect(code).toBe(2);
    expect(stderr).toBe('storyboard: STORYBOARD_FRONTIER_PROVIDER is "bedrock", and storyboard reaches the frontier model through one of: claude-cli, anthropic, openrouter\n');
    expect(await readdir(cwd)).toEqual([]);
  });

  test('says what went wrong as JSON too under --json', async () => {
    const { code, stdout } = await capture(['turn', '--json'], { env: {} });
    expect(code).toBe(2);
    expect(JSON.parse(stdout)).toMatchObject({ kind: 'error' });
  });

  test.each([
    ['not JSON', 'yes', "stdin isn't JSON: answers come as a JSON object keyed by the id of what was shown, each value text\n"],
    ['a list', '["yes"]', "stdin isn't a JSON object: answers come keyed by the id of what was shown, each value text\n"],
    ['an answer that is not text', '{"intake-1": 3}', 'the answer under "intake-1" isn\'t text'],
  ])('exits 2 on stdin that is %s', async (_, stdin, said) => {
    const { code, stderr } = await capture(['turn'], { stdin });
    expect(code).toBe(2);
    expect(stderr).toContain(said);
  });

  test('exits 2 on a turn that cannot go on, saying why', async () => {
    const { code, stderr } = await capture(['turn'], { stdin: '{"intake-1": "A notes app."}' });
    expect(code).toBe(2);
    expect(stderr).toBe("storyboard: no questions are waiting for answers, so these can't be taken: intake-1\n");
  });

  test('exits 2 on an answer that says nothing, as an error under --json, and the round still waits', async () => {
    const waiting = await capture(['turn', '--json']);
    const { code, stdout, stderr } = await capture(['turn', '--json'], { stdin: '{"intake-1": "A notes app.", "intake-2": "…", "intake-3": "Sync."}' });
    const problem = 'the answer to intake-2 says nothing: an answer needs words, so nothing was taken, and the same questions are still waiting: intake-1, intake-2, intake-3';
    expect(code).toBe(2);
    expect(stderr).toBe(`storyboard: ${problem}\n`);
    expect(JSON.parse(stdout)).toEqual({ kind: 'error', problem });
    expect(await capture(['turn', '--json'])).toEqual(waiting);
  });

  test.each([
    [['turn', '--dry'], "Unknown option '--dry'"],
    [['turn', 'one', 'two'], 'turn takes one slug at most, and was given 2: one two'],
  ])('exits 2 on the arguments %j', async (argv, said) => {
    const { code, stderr } = await capture(argv);
    expect(code).toBe(2);
    expect(stderr).toContain(said);
    expect(stderr).toContain('Usage:');
  });

  test.each<Settings['frontier']>([
    { provider: 'claude-cli', model: 'opus' },
    { provider: 'anthropic', model: 'c', key: 'sk-test' },
    { provider: 'openrouter', model: 'c', key: 'sk-test' },
  ])('the live shell builds the real models on $provider without reaching one', async (frontier) => {
    const models = live.models({ local: { host: 'http://mini.local:11434', model: 'q' }, frontier });
    await models.dispose();
    expect(typeof live.now()).toBe('string');
  });
});

describe('storyboard turn at a terminal', () => {
  test('asks what the first turn shows, and stops at the end of input with exit 0', async () => {
    const person = typing();
    const { code, stdout, stderr } = await capture(['turn'], { ask: person.ask });
    expect([code, stderr]).toEqual([0, '']);
    expect(person.prompts).toEqual(['Your answer: ']);
    expect(stdout).toBe(
      "Answers save as you go. /pause to stop · /draft for a plan · /rate for feedback\n\nFrame, question 1 of 3 (intake-1):\nWhat is it, and who's it for?\nPaused. Resume with storyboard turn\n",
    );
    expect(stdout).not.toContain('on stdin');
    expect(disposed).toBe(1);
  });

  test('never reads stdin, since nothing is piped in at a terminal', async () => {
    const person = typing();
    expect((await capture(['turn'], { ask: person.ask, stdin: 'not JSON' })).code).toBe(0);
    expect(person.prompts).toHaveLength(1);
  });

  test("sends a round's answers as one turn once its last question is answered, and lets the models go once when that turn fails", async () => {
    const person = typing('A notes app, for me.', 'I stop losing notes.', 'Send a note anywhere.');
    // The stub engine has no replies, so the turn that takes the answers throws at its first model call.
    await expect(capture(['turn'], { ask: person.ask })).rejects.toThrow('no canned response');
    expect(person.prompts).toEqual(['Your answer: ', 'Your answer: ', 'Your answer: ']);
    expect(disposed).toBe(1);
  });

  test.each([['--json'], ['--no-input'], ['--accept'], ['--json', '--no-input']])('never asks under %s, and prints what it prints with no terminal', async (...flags) => {
    const piped = await capture(['turn', ...flags]);
    await rm(join(cwd, '.storyboard'), { recursive: true, force: true });
    const person = typing('A notes app.');
    expect(await capture(['turn', ...flags], { ask: person.ask })).toEqual(piped);
    expect(person.prompts).toEqual([]);
    expect(`${piped.stdout}${piped.stderr}`).not.toContain('…');
  });

  test('with no terminal, a turn with nothing piped in prints what is waiting and exits', async () => {
    const { code, stdout } = await capture(['turn'], { stdin: '' });
    expect(code).toBe(0);
    expect(stdout).toContain('Answer on stdin as a JSON object keyed by these ids: intake-1, intake-2, intake-3, each value your answer in your own words.');
    expect(stdout).not.toContain('Your answer');
    expect(stdout).not.toContain('Thinking');
  });

  test('exits 2 on a done during intake, as it does with no terminal', async () => {
    const person = typing();
    const { code, stderr } = await capture(['turn', '--done'], { ask: person.ask });
    expect([code, person.prompts]).toEqual([2, []]);
    expect(stderr).toContain("can't come during intake");
  });
});
