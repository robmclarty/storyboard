import { describe, expect, test } from 'vitest';

import type { Question } from '../brief/index.js';
import { promptFor, type Reply, type Waiting } from '../prompt.js';

// The interactive turn's asking, on scripted lines: no terminal, no model. Each test gives what a
// turn shows and the lines a person types, and holds what goes back to the flow, what was printed
// and each prompt asked under.

/** Asks `shown` with `lines` typed in order, then the end of input, and gives the reply, the prompts and what was printed. */
const asking = async (shown: Waiting, lines: readonly string[], last?: string): Promise<{ readonly reply: Reply; readonly prompts: readonly string[]; readonly printed: string }> => {
  const prompts: string[] = [];
  let printed = '';
  const reply = await promptFor(
    {
      ask: (prompt) => {
        prompts.push(prompt);
        return Promise.resolve(lines[prompts.length - 1] ?? null);
      },
      print: (text) => {
        printed += text;
      },
    },
    shown,
    last,
  );
  return { reply, prompts, printed };
};

/** A question, open and recommending nothing unless told otherwise. */
const question = (id: string, text: string, rest: Partial<Question> = {}): Question => ({ id, slots: [id.replace(/-\d+$/, '')], text, options: [], recommended: null, ...rest });

/** A round of one lens's questions. */
const round = (lens: string, ...questions: readonly Question[]): Waiting => ({ kind: 'questions', lens, questions });

const SIGN = question('done-4', 'What would be the first sign the greeting works for you?', {
  options: ['It greets you every session', 'It makes you smile', 'It runs on its own'],
  recommended: 'It makes you smile',
});

const OPEN = question('principles-5', 'When two good things pull apart, which wins?', { recommended: 'Simple over complete.' });

const INTAKE = round(
  'frame',
  question('intake-1', "What is it, and who's it for?"),
  question('intake-2', "What does done look like, and what's it worth?"),
  question('intake-3', "What mustn't it do?"),
);

const CHUNK: Waiting = { kind: 'chunk', id: 'chunk-2', place: 2, of: 7, text: "## Constraints\n\n- **C1 (never-in-the-way)**: It never blocks the screen.\n\nWhat's wrong or missing?" };

/** The answers a reply carries, failing the test on any other kind. */
const answersOf = (reply: Reply): Readonly<Record<string, string>> => {
  if (reply.kind !== 'answers') {
    throw new Error(`the reply was ${reply.kind}`);
  }
  return reply.answers;
};

describe('a menu', () => {
  test('shows the question under its lens, place and id, the options numbered and the recommended one marked', async () => {
    const { printed, prompts } = await asking(round('frame', OPEN, SIGN), ['Mine.', '']);
    expect(printed).toContain(
      [
        '',
        'Frame, question 2 of 2 (done-4):',
        'What would be the first sign the greeting works for you?',
        '  1. It greets you every session',
        '  2. It makes you smile (recommended)',
        '  3. It runs on its own',
        '',
      ].join('\n'),
    );
    expect(prompts.at(-1)).toBe('A number, your own words, or Enter for 2: ');
  });

  test.each([
    ['a number in range is that option, word for word', '3', 'It runs on its own'],
    ['Enter takes the recommended option, word for word', '', 'It makes you smile'],
    ["any other text is the person's own words", ' It says my name. ', 'It says my name.'],
    ['a number with words is their own words', '3 of them', '3 of them'],
  ])('%s', async (_, typed, answer) => {
    expect((await asking(round('frame', SIGN), [typed])).reply).toEqual({ kind: 'answers', answers: { 'done-4': answer } });
  });

  test.each(['0', '4', '12'])('a bare number out of range, %s, is asked again with a note', async (typed) => {
    const { reply, prompts, printed } = await asking(round('frame', SIGN), [typed, '1']);
    expect(answersOf(reply)).toEqual({ 'done-4': 'It greets you every session' });
    expect(prompts).toHaveLength(2);
    expect(printed).toContain(`There's no option ${typed}: it takes a number from 1 to 3, or your own words.`);
  });

  test('a recommendation outside the options shows beneath them, and Enter takes it', async () => {
    const { reply, prompts, printed } = await asking(round('frame', { ...SIGN, recommended: 'All three.' }), ['']);
    expect(printed).not.toContain('(recommended)');
    expect(printed).toContain('  3. It runs on its own\n  Recommended: All three.\n');
    expect(prompts).toEqual(['A number, your own words, or Enter for the recommended answer: ']);
    expect(answersOf(reply)).toEqual({ 'done-4': 'All three.' });
  });

  test.each(['…', '?', '...'])('own words with no letter or digit, %j, are asked again with a note, and Enter still takes the recommended option', async (typed) => {
    const { reply, prompts, printed } = await asking(round('frame', SIGN), [typed, '']);
    expect(prompts).toHaveLength(2);
    expect(printed.endsWith('That says nothing, and an answer needs words.\n')).toBe(true);
    expect(answersOf(reply)).toEqual({ 'done-4': 'It makes you smile' });
  });

  test('with nothing recommended, an empty line asks again', async () => {
    const { reply, prompts, printed } = await asking(round('frame', { ...SIGN, recommended: null }), ['', '2']);
    expect(prompts).toEqual(['A number, or your own words: ', 'A number, or your own words: ']);
    expect(printed).toContain('Nothing is recommended here');
    expect(answersOf(reply)).toEqual({ 'done-4': 'It makes you smile' });
  });
});

describe('an open question', () => {
  test('keeps its recommendation back: what is typed is the answer', async () => {
    const { reply, prompts, printed } = await asking(round('intent', OPEN), ['Fast over thorough.']);
    expect(printed).toBe('\nIntent, question 1 of 1 (principles-5):\nWhen two good things pull apart, which wins?\n');
    expect(prompts).toEqual(['Your own words, or Enter to see a recommended answer: ']);
    expect(answersOf(reply)).toEqual({ 'principles-5': 'Fast over thorough.' });
  });

  test('an empty line shows the recommendation, and a second one takes it, word for word', async () => {
    const { reply, prompts, printed } = await asking(round('intent', OPEN), ['', '']);
    expect(printed.endsWith('Recommended: Simple over complete.\n')).toBe(true);
    expect(prompts).toEqual(['Your own words, or Enter to see a recommended answer: ', 'Enter takes it, or your own words: ']);
    expect(answersOf(reply)).toEqual({ 'principles-5': 'Simple over complete.' });
  });

  test('a typed answer with no letter or digit is asked again with a note, never sent, and Enter still shows the recommendation', async () => {
    const { reply, prompts, printed } = await asking(round('intent', OPEN), ['…', '', '?', '']);
    expect(prompts).toEqual([
      'Your own words, or Enter to see a recommended answer: ',
      'Your own words, or Enter to see a recommended answer: ',
      'Enter takes it, or your own words: ',
      'Enter takes it, or your own words: ',
    ]);
    expect(printed).toBe(
      [
        '\nIntent, question 1 of 1 (principles-5):\nWhen two good things pull apart, which wins?\n',
        'That says nothing, and an answer needs words.\n',
        'Recommended: Simple over complete.\n',
        'That says nothing, and an answer needs words.\n',
      ].join(''),
    );
    expect(answersOf(reply)).toEqual({ 'principles-5': 'Simple over complete.' });
  });

  test('after the recommendation shows, what is typed is still the answer', async () => {
    expect(answersOf((await asking(round('intent', OPEN), ['', 'Neither.'])).reply)).toEqual({ 'principles-5': 'Neither.' });
  });
});

describe("intake's questions", () => {
  test('are asked one at a time, word for word, and answered together', async () => {
    const { reply, prompts, printed } = await asking(INTAKE, ['A notes app, for me.', 'I stop losing notes.', 'Send a note anywhere.']);
    expect(printed).toBe(
      [
        "\nFrame, question 1 of 3 (intake-1):\nWhat is it, and who's it for?\n",
        "\nFrame, question 2 of 3 (intake-2):\nWhat does done look like, and what's it worth?\n",
        "\nFrame, question 3 of 3 (intake-3):\nWhat mustn't it do?\n",
      ].join(''),
    );
    expect(prompts).toEqual(['Your answer: ', 'Your answer: ', 'Your answer: ']);
    expect(reply).toEqual({ kind: 'answers', answers: { 'intake-1': 'A notes app, for me.', 'intake-2': 'I stop losing notes.', 'intake-3': 'Send a note anywhere.' } });
  });

  test('an empty line asks again, since nothing is recommended', async () => {
    const { reply, prompts, printed } = await asking(round('frame', question('intake-1', 'What is it?')), ['', '  ', 'A notes app.']);
    expect(prompts).toHaveLength(3);
    expect(printed.match(/Nothing is recommended here, so it needs your own words\./g)).toHaveLength(2);
    expect(answersOf(reply)).toEqual({ 'intake-1': 'A notes app.' });
  });

  test('an answer with no letter or digit is asked again with its own note, and a digit alone is an answer', async () => {
    const { reply, prompts, printed } = await asking(round('frame', question('intake-1', 'What is it?'), question('intake-2', 'How many weeks?')), ['…', 'A notes app.', '...', '3']);
    expect(prompts).toHaveLength(4);
    expect(printed.match(/That says nothing, and an answer needs words\./g)).toHaveLength(2);
    expect(printed).not.toContain('Nothing is recommended here');
    expect(answersOf(reply)).toEqual({ 'intake-1': 'A notes app.', 'intake-2': '3' });
  });

  test('a round with no lens is headed by its place alone', async () => {
    expect((await asking(round('', question('intake-1', 'What is it?')), ['It.'])).printed).toBe('\nQuestion 1 of 1 (intake-1):\nWhat is it?\n');
  });
});

describe('a line ending in a backslash', () => {
  test('carries on to the next line, joined with one space', async () => {
    const { reply, prompts } = await asking(round('frame', question('intake-1', 'What is it?')), ['A notes app, \\', '  for me alone, \\', 'on one machine.']);
    expect(prompts).toEqual(['Your answer: ', '… ', '… ']);
    expect(answersOf(reply)).toEqual({ 'intake-1': 'A notes app, for me alone, on one machine.' });
  });

  test('carries on in a reply to a chunk too, and an empty last line ends it', async () => {
    expect(answersOf((await asking(CHUNK, ['C1 should say more:\\', 'it never locks the machine.\\', ''])).reply)).toEqual({
      'chunk-2': 'C1 should say more: it never locks the machine.',
    });
  });

  test('stops when the input ends before the answer does', async () => {
    expect((await asking(CHUNK, ['C1 should say more:\\'])).reply).toEqual({ kind: 'stop' });
  });
});

describe('a chunk', () => {
  test("is printed under its place, with the playback's question as the prompt", async () => {
    const { prompts, printed } = await asking(CHUNK, ['']);
    expect(printed).toBe('\nChunk 2 of 7 of the draft:\n\n## Constraints\n\n- **C1 (never-in-the-way)**: It never blocks the screen.\n\n');
    expect(prompts).toEqual(["What's wrong or missing? Enter passes it: "]);
  });

  test('Enter passes it, as a blank reply under its id', async () => {
    expect((await asking(CHUNK, [''])).reply).toEqual({ kind: 'answers', answers: { 'chunk-2': '' } });
  });

  test('a reply with no letter or digit is still a correction: only answers to questions need words', async () => {
    expect((await asking(CHUNK, ['?'])).reply).toEqual({ kind: 'answers', answers: { 'chunk-2': '?' } });
  });

  test('anything else corrects it', async () => {
    expect((await asking(CHUNK, ['C1 should also say it never locks the machine.'])).reply).toEqual({
      kind: 'answers',
      answers: { 'chunk-2': 'C1 should also say it never locks the machine.' },
    });
  });

  test('of one line is its heading and the prompt', async () => {
    const { prompts, printed } = await asking({ ...CHUNK, text: "What's wrong or missing?" }, ['']);
    expect([printed, prompts]).toEqual(['\nChunk 2 of 7 of the draft:\n', ["What's wrong or missing? Enter passes it: "]]);
  });
});

describe('research', () => {
  const DUE: Waiting = { kind: 'research', message: 'storyboard is about to look on the web.' };

  test('Enter runs it: a turn with no answers', async () => {
    const { reply, prompts, printed } = await asking(DUE, ['']);
    expect(printed).toBe('\nstoryboard is about to look on the web.\n');
    expect(prompts).toEqual(['Enter runs it now, or skip to draft without it: ']);
    expect(reply).toEqual({ kind: 'answers', answers: {} });
  });

  test.each(['skip', ' Skip '])('%j drafts without it', async (typed) => {
    expect((await asking(DUE, [typed])).reply).toEqual({ kind: 'skip' });
  });

  test('anything else is asked again', async () => {
    const { reply, prompts, printed } = await asking(DUE, ['what is this?', '']);
    expect(prompts).toHaveLength(2);
    expect(printed).toContain('It takes Enter, or the word skip.');
    expect(reply).toEqual({ kind: 'answers', answers: {} });
  });
});

describe('the accept', () => {
  const ACCEPT: Waiting = { kind: 'accept', id: 'chunk-7' };

  test.each(['y', 'yes', 'Y', ' Yes '])('%j alone accepts', async (typed) => {
    const { reply, prompts } = await asking(ACCEPT, [typed]);
    expect(prompts).toEqual(['Accept it and write keyframes.md? y, or say what to change: ']);
    expect(reply).toEqual({ kind: 'accept' });
  });

  test.each(['', 'n', 'No'])('%j stops, with nothing accepted', async (typed) => {
    expect((await asking(ACCEPT, [typed])).reply).toEqual({ kind: 'stop' });
  });

  test.each(['yes, but C1 is wrong', 'yep', 'C1 should name its test.'])('%j is a correction of the last chunk, never an accept', async (typed) => {
    expect((await asking(ACCEPT, [typed])).reply).toEqual({ kind: 'answers', answers: { 'chunk-7': typed } });
  });
});

describe('a refused accept', () => {
  const REFUSED: Waiting = { kind: 'refused', problem: "the draft's check isn't clean" };

  test('shows the problem, and an empty line stops', async () => {
    const { reply, prompts, printed } = await asking(REFUSED, [''], 'chunk-7');
    expect(printed).toBe("\nthe draft's check isn't clean\n");
    expect(prompts).toEqual(['What would you change? Enter stops: ']);
    expect(reply).toEqual({ kind: 'stop' });
  });

  test('what they would change is a correction of the last chunk', async () => {
    expect((await asking(REFUSED, ['Cut P1 to one line.'], 'chunk-7')).reply).toEqual({ kind: 'answers', answers: { 'chunk-7': 'Cut P1 to one line.' } });
  });

  test('with no chunk to correct, it shows the problem and stops without asking', async () => {
    const { reply, prompts } = await asking(REFUSED, ['Cut P1.']);
    expect([reply, prompts]).toEqual([{ kind: 'stop' }, []]);
  });
});

describe('the end of input', () => {
  test.each<[string, Waiting]>([
    ['a round', INTAKE],
    ['a menu', round('frame', SIGN)],
    ['a chunk', CHUNK],
    ['research', { kind: 'research', message: 'About to look.' }],
    ['the accept', { kind: 'accept', id: 'chunk-7' }],
    ['a refused accept', { kind: 'refused', problem: 'No.' }],
  ])('stops at %s', async (_, shown) => {
    expect((await asking(shown, [], 'chunk-7')).reply).toEqual({ kind: 'stop' });
  });

  test('part way through a round stops with none of its answers', async () => {
    expect((await asking(INTAKE, ['A notes app.'])).reply).toEqual({ kind: 'stop' });
  });

  test('after an open question showed its recommendation stops, and takes nothing', async () => {
    expect((await asking(round('intent', OPEN), [''])).reply).toEqual({ kind: 'stop' });
  });
});
