import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterEach, beforeEach, describe, expect, test } from 'vitest';

import { readLog, renderBrief, replay, type Read } from '../../src/brief/index.js';
import { run, type Io } from '../../src/cli.js';
import type { Shown } from '../../src/flow.js';
import { AGENT_SNIPPET, check } from '../../src/keyframes.js';
import { LENSES, loadLenses } from '../../src/lens.js';
import { resume } from '../../src/turn.js';
import { fakeModels, type FakeModels } from '../helpers/fake-models.js';

// A whole interview through the command line, as a front end drives it: one `storyboard turn
// --json` per call, the answers piped in, until the person accepts (D10 (one-turn-command)). The
// models are the fake edge (D9 (models-injected)); the session lives only in its files between
// calls, so replaying them at the end must give back the brief the last call left.

/** The settings for the default provider, the claude CLI, which takes no key. */
const ENV = {
  STORYBOARD_LOCAL_MODEL: 'qwen-test:1b',
  OLLAMA_HOST: 'mini.local',
  STORYBOARD_FRONTIER_MODEL: 'claude-test-1',
};

/** The most calls an interview may take before the test calls it stuck. */
const CALLS = 40;

let project = '';

beforeEach(async () => {
  project = await mkdtemp(join(tmpdir(), 'storyboard-e2e-'));
});

afterEach(async () => {
  await rm(project, { recursive: true, force: true });
});

/** Runs `storyboard turn` in the project with `flags` and `stdin` piped in, and gives the exit code and what it printed. */
const say = async (models: FakeModels, stdin: string, ...flags: string[]): Promise<{ readonly code: number; readonly stdout: string }> => {
  let stdout = '';
  const io: Io = {
    stdout: (text) => {
      stdout += text;
    },
    stderr: () => undefined,
    stdin: () => Promise.resolve(stdin),
    env: ENV,
    cwd: project,
  };
  const code = await run(['turn', 'notes', ...flags], io, { models: () => models, now: () => '2026-10-29T12:00:00.000Z' });
  return { code, stdout };
};

/** Runs `storyboard turn --json` in the project with `stdin` piped in, and gives the exit code and what it showed. */
const turn = async (models: FakeModels, stdin: string, ...flags: string[]): Promise<{ readonly code: number; readonly shown: Shown }> => {
  const { code, stdout } = await say(models, stdin, '--json', ...flags);
  return { code, shown: JSON.parse(stdout) as Shown };
};

/** What the person says to what they're shown: an answer to each question, or a pass on a chunk. */
const replyTo = (shown: Shown): string => {
  if (shown.kind === 'questions') {
    return JSON.stringify(Object.fromEntries(shown.questions.map((question) => [question.id, question.recommended ?? `About ${question.slots.join(' and ')}: plainly.`])));
  }
  return shown.kind === 'chunk' ? JSON.stringify({ [shown.id]: '' }) : '';
};

/** Drives the interview from its first call until it asks for the accept, and gives every kind it showed and the lens of each round of questions. */
const toAccept = async (models: FakeModels): Promise<{ readonly kinds: readonly Shown['kind'][]; readonly lenses: readonly string[] }> => {
  const kinds: Shown['kind'][] = [];
  const lenses: string[] = [];
  let { code, shown } = await turn(models, '');
  for (let calls = 1; shown.kind !== 'accept'; calls += 1) {
    expect(code).toBe(0);
    expect(calls).toBeLessThan(CALLS);
    kinds.push(shown.kind);
    if (shown.kind === 'questions') {
      lenses.push(shown.lens);
    }
    ({ code, shown } = await turn(models, replyTo(shown)));
  }
  return { kinds, lenses };
};

/** The value a read gave, failing the test on a refusal. */
const valueOf = <T>(read: Read<T>): T => {
  if (!read.ok) {
    throw new Error(read.problem);
  }
  return read.value;
};

describe('a whole interview through storyboard turn', () => {
  test('runs from the first call to an accepted keyframes.md, and the session replays', async () => {
    const models = fakeModels();
    const { kinds, lenses } = await toAccept(models);
    expect(kinds[0]).toBe('questions');
    expect(kinds).toContain('chunk');
    // Intake and the frame's follow-up rounds all come before any intent round (D1 (frame-first)).
    expect(lenses[0]).toBe('frame');
    expect(lenses.lastIndexOf('frame')).toBeGreaterThan(0);
    expect(lenses.lastIndexOf('frame')).toBeLessThan(lenses.indexOf('intent'));

    const accepted = await turn(models, '', '--accept');
    expect(accepted).toEqual({ code: 0, shown: { kind: 'accepted', path: join(project, 'keyframes.md'), snippet: AGENT_SNIPPET } });
    expect(await check(project)).toMatchObject({ kind: 'checked', exit: 0 });

    const slots = valueOf(await loadLenses(LENSES, ['frame', 'research', 'intent'])).flatMap((lens) => lens.slots);
    const entries = valueOf(readLog(await readFile(join(project, '.storyboard', 'notes', 'answers.jsonl'), 'utf8')));
    expect(await readFile(join(project, '.storyboard', 'notes', 'brief.md'), 'utf8')).toBe(renderBrief(valueOf(replay(slots, entries))));
    expect(valueOf(resume(slots, entries)).next).toEqual({ kind: 'accepted' });
    expect(entries.at(-1)?.call).toBe(kinds.length + 2);

    // At a terminal, the accept gives the plan's path, says where the snippet goes, then gives it (D12 (snippet-on-accept)).
    expect(await say(models, '', '--accept')).toEqual({
      code: 0,
      stdout: [
        `Accepted: the plan is at ${join(project, 'keyframes.md')}.`,
        "Paste keyframes' agent snippet into the file your agents read, such as AGENTS.md, so they read the plan:",
        AGENT_SNIPPET,
      ].join('\n\n'),
    });
  });

  test('as text, each hint says the reply as a JSON object keyed by the id it names, and none shows a value to copy', async () => {
    // The first round after intake is phrased as one question, so a round of one is among the hints.
    const models = fakeModels({ phrase: [[{ slots: ['makes'], text: 'What does someone end up with?', options: [], recommended: 'A file they keep.', findings: [] }]] });
    const hints: string[] = [];
    let { shown } = await turn(models, '');
    for (let calls = 1; shown.kind !== 'accept'; calls += 1) {
      expect(calls).toBeLessThan(CALLS);
      hints.push((await say(models, '')).stdout);
      ({ shown } = await turn(models, replyTo(shown)));
    }
    hints.push((await say(models, '')).stdout);
    expect(hints[0]?.endsWith('\n\nAnswer on stdin as a JSON object keyed by these ids: intake-1, intake-2, intake-3, each value your answer in your own words.\n')).toBe(true);
    expect(hints.some((hint) => hint.endsWith('\n\nAnswer on stdin as a JSON object keyed by this id: makes-2, its value your answer in your own words.\n'))).toBe(true);
    expect(hints.find((hint) => hint.startsWith('Chunk 1 of '))?.endsWith('\n\nReply on stdin as a JSON object keyed by this id: chunk-1. A blank value passes it, and anything else corrects it.\n')).toBe(true);
    expect(hints.at(-1)).toBe(
      `The playback is over with nothing corrected. Run storyboard turn --accept to write keyframes.md, or correct the last chunk on stdin, as a JSON object keyed by this id: ${shown.kind === 'accept' ? shown.id : ''}, its value what to change.\n`,
    );
    expect(hints.join('')).not.toContain('…');
    expect(hints.join('')).not.toContain('{"');
  });

  test('exits 1 on an accept its check refuses, and writes nothing', async () => {
    const long = { section: 'principles' as const, slug: 'long', text: `Local over synced, ${'because it matters '.repeat(20)}`.trim(), because: null };
    const models = fakeModels({ draft: [{ intent: 'Notes for one person.', items: [long], open: [] }, { intent: 'Notes for one person.', items: [long], open: [] }] });
    await toAccept(models);
    const refused = await turn(models, '', '--accept');
    expect(refused.code).toBe(1);
    expect(refused.shown).toMatchObject({ kind: 'refused' });
    await expect(readFile(join(project, 'keyframes.md'), 'utf8')).rejects.toThrow();
  });
});

/** What the person types at each prompt: their own words where nothing is recommended, `y` at the accept, and Enter everywhere else. */
const typed = (prompt: string): string => {
  if (prompt === 'Your answer: ' || prompt === 'A number, or your own words: ') {
    return 'In my own words.';
  }
  return prompt.startsWith('Accept it') ? 'y' : '';
};

/** The same replies as a front end sends them: each question's recommendation, or the same words, and a pass on each chunk. */
const piped = (shown: Shown): string => {
  if (shown.kind === 'questions') {
    return JSON.stringify(Object.fromEntries(shown.questions.map((question) => [question.id, question.recommended ?? 'In my own words.'])));
  }
  return shown.kind === 'chunk' ? JSON.stringify({ [shown.id]: '' }) : '';
};

/** The session's log, as its lines. */
const logOf = async (): Promise<readonly unknown[]> =>
  (await readFile(join(project, '.storyboard', 'notes', 'answers.jsonl'), 'utf8'))
    .trim()
    .split('\n')
    .map((entry) => JSON.parse(entry) as unknown);

/** Runs `storyboard turn` at a terminal where `reply` types a line at each prompt, or ends the input with null. */
const atTerminal = async (models: FakeModels, reply: (prompt: string) => string | null, ...flags: string[]) => {
  const prompts: string[] = [];
  let stdout = '';
  let stderr = '';
  const io: Io = {
    stdout: (text) => {
      stdout += text;
    },
    stderr: (text) => {
      stderr += text;
    },
    stdin: () => Promise.reject(new Error('stdin was read at a terminal')),
    ask: (prompt) => {
      prompts.push(prompt);
      return Promise.resolve(prompts.length > 200 ? null : reply(prompt));
    },
    env: ENV,
    cwd: project,
  };
  const code = await run(['turn', 'notes', ...flags], io, { models: () => models, now: () => '2026-10-29T12:00:00.000Z' });
  return { code, stdout, stderr, prompts };
};

/** The kinds of the session's log entries, in order. */
const kindsOf = async (): Promise<readonly string[]> => (await logOf()).map((entry) => (entry as { kind: string }).kind);

describe('a whole interview at a terminal, in one storyboard turn', () => {
  test('runs to an accepted keyframes.md through the prompts, and logs what the same answers piped as JSON log', async () => {
    const { code, stdout, stderr, prompts } = await atTerminal(fakeModels(), typed);
    expect([code, stderr]).toEqual([0, '']);
    expect(await check(project)).toMatchObject({ kind: 'checked', exit: 0 });
    expect(stdout.endsWith(`Accepted: the plan is at ${join(project, 'keyframes.md')}.\n\nPaste keyframes' agent snippet into the file your agents read, such as AGENTS.md, so they read the plan:\n\n${AGENT_SNIPPET}`)).toBe(true);
    expect(stdout).not.toContain('on stdin');

    // One plain line before each turn says what it's doing: the first before anything is shown, the
    // research after Enter at its stop, the check after the accept, and "Thinking…" before the rest.
    const doing = stdout.split('\n').filter((line) => ['Thinking…', 'Looking on the web, which takes a few minutes…', 'Checking the draft…'].includes(line));
    const turns = new Set((await logOf()).map((entry) => (entry as { call: number }).call)).size;
    expect(doing).toHaveLength(turns);
    expect(doing[0]).toBe('Thinking…');
    expect(doing.filter((line) => line !== 'Thinking…')).toEqual(['Looking on the web, which takes a few minutes…', 'Checking the draft…']);
    expect(stdout.startsWith('Thinking…\n\nFrame, question 1 of 3 (intake-1):')).toBe(true);
    expect(stdout).toContain('Checking the draft…\n\nAccepted: the plan is at ');
    expect(['\r', '\u001B'].some((control) => stdout.includes(control))).toBe(false);

    // Every kind of prompt came up: intake, an open question's two Enters, a menu, the research, a chunk and the accept.
    expect(prompts.slice(0, 3)).toEqual(['Your answer: ', 'Your answer: ', 'Your answer: ']);
    for (const prompt of ['Your own words, or Enter to see a recommended answer: ', 'Enter takes it, or your own words: ', 'Enter runs it now, or skip to draft without it: ', "What's wrong or missing? Enter passes it: "]) {
      expect(prompts).toContain(prompt);
    }
    expect(prompts.some((prompt) => /^A number, your own words, or Enter for \d: $/.test(prompt))).toBe(true);
    expect(prompts.at(-1)).toBe('Accept it and write keyframes.md? y, or say what to change: ');

    const asked = await logOf();
    const plan = await readFile(join(project, 'keyframes.md'), 'utf8');
    await rm(join(project, '.storyboard'), { recursive: true });
    await rm(join(project, 'keyframes.md'));

    // The same interview as one call a turn with JSON on stdin: the log is the same, entry for
    // entry, its `call` numbers and stamps included, since each pass of the loop is one turn.
    const models = fakeModels();
    let { shown } = await turn(models, '');
    for (let calls = 1; shown.kind !== 'accept'; calls += 1) {
      expect(calls).toBeLessThan(CALLS);
      ({ shown } = await turn(models, piped(shown)));
    }
    expect((await turn(models, '', '--accept')).shown.kind).toBe('accepted');
    expect(asked).toEqual(await logOf());
    expect(plan).toBe(await readFile(join(project, 'keyframes.md'), 'utf8'));
  });

  test('skip at the research drafts without it, as --done does', async () => {
    const models = fakeModels();
    const { code, stdout, prompts } = await atTerminal(models, (prompt) => (prompt.startsWith('Enter runs it now') ? 'skip' : typed(prompt)));
    expect(code).toBe(0);
    expect(stdout).not.toContain('Looking on the web');
    expect(prompts.filter((prompt) => prompt.startsWith('Enter runs it now'))).toHaveLength(1);
    expect(models.calls.research).toEqual([]);
    const kinds = await kindsOf();
    expect(kinds).toContain('done');
    expect(kinds).not.toContain('researched');
    expect(kinds.at(-1)).toBe('accepted');
  });

  test('--done drafts on the first turn, and the end of input stops with exit 0 and the session where it was', async () => {
    const models = fakeModels();
    await turn(models, '');
    await turn(models, '{"intake-1": "A notes app.", "intake-2": "No lost notes.", "intake-3": "Sync."}');
    const { code, stdout, prompts } = await atTerminal(models, () => null, '--done');
    expect(code).toBe(0);
    expect(prompts).toEqual(["What's wrong or missing? Enter passes it: "]);
    expect(stdout).toContain('\nChunk 1 of ');
    expect(stdout.endsWith('Stopped, with nothing sent for this round. Run storyboard turn to pick it up here.\n')).toBe(true);
    expect((await turn(models, '')).shown).toMatchObject({ kind: 'chunk', place: 1 });
  });

  test('a correction at the accept goes under the last chunk played, and the interview carries on to an accept', async () => {
    let accepts = 0;
    const { code, prompts } = await atTerminal(fakeModels(), (prompt) => {
      if (!prompt.startsWith('Accept it')) {
        return typed(prompt);
      }
      accepts += 1;
      return accepts === 1 ? 'The Intent should say it is for one person.' : 'y';
    });
    expect(code).toBe(0);
    expect(accepts).toBe(2);
    expect(prompts.at(-1)).toBe('Accept it and write keyframes.md? y, or say what to change: ');
    const kinds = await kindsOf();
    expect(kinds.filter((kind) => kind === 'corrected')).toHaveLength(1);
    expect(kinds.at(-1)).toBe('accepted');
  });

  test('exits 1 when the person stops at an accept the check refused, and writes nothing', async () => {
    const long = { section: 'principles' as const, slug: 'long', text: `Local over synced, ${'because it matters '.repeat(20)}`.trim(), because: null };
    const models = fakeModels({ draft: [{ intent: 'Notes for one person.', items: [long], open: [] }, { intent: 'Notes for one person.', items: [long], open: [] }] });
    const { code, stdout, prompts } = await atTerminal(models, typed);
    expect(code).toBe(1);
    expect(prompts.slice(-2)).toEqual(['Accept it and write keyframes.md? y, or say what to change: ', 'What would you change? Enter stops: ']);
    expect(stdout).not.toContain('Stopped');
    await expect(readFile(join(project, 'keyframes.md'), 'utf8')).rejects.toThrow();
    expect((await turn(models, '')).shown.kind).toBe('accept');
  });

  test("exits 2 when a turn can't go on, saying why", async () => {
    const { code, stderr, prompts } = await atTerminal(fakeModels({ interpret: [{ fail: 'the model gave no reading' }] }), typed);
    expect(code).toBe(2);
    expect(stderr).toContain('storyboard: ');
    expect(stderr).toContain('the model gave no reading');
    expect(prompts).toEqual(['Your answer: ', 'Your answer: ', 'Your answer: ']);
  });
});
