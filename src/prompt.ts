import { saysNothing } from './brief/index.js';
import type { Shown } from './flow.js';

// The interactive turn's asking (docs/specs/interactive_turn.md). Given what a turn shows and a
// way to ask for a line, it asks the person and gives back what they said in the shape the flow
// takes: the answers keyed by id, or that they accepted, skipped the research or stopped. It
// imports no Node API, so the bin gives it the real line reader and a test gives it scripted
// lines. An answer taken by Enter or by number is the recommendation's or the option's text, word
// for word, so the log reads exactly as if it had been typed. A typed answer to a question with no
// letter or digit in it, such as "…" or "?", is asked again here, since the flow would refuse the
// turn it was sent with.

/** Asks for one line under `prompt`, and gives it, or null at the end of input. */
export type Ask = (prompt: string) => Promise<string | null>;

/** The terminal as the asking uses it: a line asked for, and text printed above the prompt. */
export type Terminal = {
  readonly ask: Ask;
  readonly print: (text: string) => void;
  /** A checkpoint belongs only to the waiting question IDs. */
  readonly saved?: Readonly<Record<string, string>>;
  readonly remember?: (answers: Readonly<Record<string, string>>) => Promise<void>;
};

/** What a turn shows that waits on the person. An accepted plan and a session with no planner wait on nothing. */
export type Waiting = Exclude<Shown, { readonly kind: 'accepted' | 'no-planner' }>;

/** What the person said to what a turn showed. */
export type Reply =
  /** Answers by id, for the next turn: a round's, a reply to a chunk, or none at all, which runs the research. */
  | { readonly kind: 'answers'; readonly answers: Readonly<Record<string, string>> }
  /** They accepted the draft. */
  | { readonly kind: 'accept' }
  | { readonly kind: 'draft'; readonly answers: Readonly<Record<string, string>> }
  /** Continue with intent, without going online. */
  | { readonly kind: 'skip' }
  /** They stopped: the end of input, or an empty line where nothing is taken by default. */
  | { readonly kind: 'stop' };

const STOP: Reply = { kind: 'stop' };

/** The prompt for the rest of an answer whose line ended in a backslash. */
const MORE = '… ';

/**
 * One answer: a line, trimmed, or null at the end of input. A line ending in `\` carries on to
 * the next, and the lines are joined with one space.
 */
const line = async (ask: Ask, prompt: string): Promise<string | null> => {
  const parts: string[] = [];
  for (let next = await ask(prompt); ; next = await ask(MORE)) {
    if (next === null) {
      return null;
    }
    const text = next.trim();
    if (!text.endsWith('\\')) {
      return [...parts, text].filter((part) => part !== '').join(' ');
    }
    parts.push(text.slice(0, -1).trim());
  }
};

/** The note for a typed answer that says nothing, which is asked again rather than sent and refused. */
const WORDLESS = 'Please include a word or number.';

/** A line typed at a question: empty, or an answer that says something. One with no letter or digit is asked again, with a note. */
const typed = async ({ ask, print }: Terminal, prompt: string): Promise<string | null> => {
  for (;;) {
    const said = await line(ask, prompt);
    if (said === null || said === '' || !saysNothing(said)) {
      return said;
    }
    print(`${WORDLESS}\n`);
  }
};

/** An answer in the person's own words, asked for again while the line is empty. */
const words = async (terminal: Terminal, prompt: string): Promise<string | null> => {
  for (;;) {
    const said = await typed(terminal, prompt);
    if (said !== '') {
      return said;
    }
    terminal.print('Nothing is recommended here, so it needs your own words.\n');
  }
};

/** An open question's answer. Its recommendation shows only after an empty line, and a second one takes it. */
const open = async (terminal: Terminal, recommended: string | null): Promise<string | null> => {
  if (recommended === null) {
    return words(terminal, 'Your answer: ');
  }
  const first = await typed(terminal, 'Your own words, or Enter to see a recommended answer: ');
  if (first !== '') {
    return first;
  }
  terminal.print(`Recommended: ${recommended}\n`);
  const second = await typed(terminal, 'Enter takes it, or your own words: ');
  return second === '' ? recommended : second;
};

/** What a line said at a menu: an answer, or a note saying why it's asked again. */
const picked = (said: string, options: readonly string[], recommended: string | null): { readonly answer: string } | { readonly note: string } => {
  if (said === '') {
    return recommended === null ? { note: 'Nothing is recommended here, so it needs a number or your own words.' } : { answer: recommended };
  }
  if (saysNothing(said)) {
    return { note: WORDLESS };
  }
  if (!/^\d+$/.test(said)) {
    return { answer: said };
  }
  const option = options[Number(said) - 1];
  return option === undefined ? { note: `There's no option ${said}: it takes a number from 1 to ${options.length}, or your own words.` } : { answer: option };
};

/** A menu's answer: a number in range is that option, Enter is the recommended answer, and any other text is the person's own words. */
const menu = async ({ ask, print }: Terminal, options: readonly string[], recommended: string | null): Promise<string | null> => {
  const marked = recommended === null ? -1 : options.indexOf(recommended);
  const numbered = options.map((option, index) => `  ${index + 1}. ${option}${index === marked ? ' (recommended)' : ''}`);
  const lean = recommended === null || marked >= 0 ? [] : [`  Recommended: ${recommended}`];
  print(`${[...numbered, ...lean].join('\n')}\n`);
  const enter = marked >= 0 ? `, or Enter for ${marked + 1}` : ', or Enter for the recommended answer';
  const prompt = recommended === null ? 'A number, or your own words: ' : `A number, your own words${enter}: `;
  for (;;) {
    const said = await line(ask, prompt);
    if (said === null) {
      return null;
    }
    const pick = picked(said, options, recommended);
    if ('answer' in pick) {
      return pick.answer;
    }
    print(`${pick.note}\n`);
  }
};

/** A round of questions, one at a time: its answers together, once the last is answered. */
const round = async (terminal: Terminal, { lens, questions }: Extract<Shown, { kind: 'questions' }>): Promise<Reply> => {
  const answers: (readonly [string, string])[] = [];
  for (const [index, question] of questions.entries()) {
    const saved = terminal.saved?.[question.id];
    if (saved !== undefined) {
      answers.push([question.id, saved]);
      continue;
    }
    const place = `question ${index + 1} of ${questions.length} (${question.id}):`;
    const heading = lens === '' ? `Q${place.slice(1)}` : `${lens.charAt(0).toUpperCase()}${lens.slice(1)}, ${place}`;
    terminal.print(`\n${heading}\n${question.text}\n`);
    const said = question.options.length === 0 ? await open(terminal, question.recommended) : await menu(terminal, question.options, question.recommended);
    if (said === null || said === '/pause') {
      return STOP;
    }
    if (said === '/draft') {
      if (answers.length === 0 && question.recommended === null) {
        terminal.print('Give the first answer before drafting.\n');
        return round(terminal, { kind: 'questions', lens, questions });
      }
      return { kind: 'draft', answers: Object.fromEntries(answers) };
    }
    answers.push([question.id, said]);
    await terminal.remember?.(Object.fromEntries(answers));
  }
  return { kind: 'answers', answers: Object.fromEntries(answers) };
};

/** A chunk of the draft, its last line, the playback's question, as the prompt: Enter passes it, and anything else corrects it. */
const chunk = async ({ ask, print }: Terminal, { id, place, of, text }: Extract<Shown, { kind: 'chunk' }>): Promise<Reply> => {
  const lines = text.split('\n');
  const body = lines.slice(0, -1).join('\n').trim();
  print(`\nChunk ${place} of ${of} of the draft:\n${body === '' ? '' : `\n${body}\n\n`}`);
  const said = await line(ask, `${lines.at(-1) ?? ''} Enter passes it: `);
  return said === null || said === '/pause' ? STOP : { kind: 'answers', answers: { [id]: said } };
};

/** Review the frame at the existing research stop. A correction returns to this prompt. */
const research = async ({ ask, print }: Terminal, message: string): Promise<Reply> => {
  print(`\n${message}\n`);
  for (;;) {
    const said = await line(ask, 'Enter searches, skip continues without a search, /draft drafts now, or type a correction: ');
    if (said === null || said === '/pause') {
      return STOP;
    }
    if (said === '') {
      return { kind: 'answers', answers: {} };
    }
    if (said.toLowerCase() === 'skip') {
      return { kind: 'skip' };
    }
    if (said === '/draft') {
      return { kind: 'draft', answers: {} };
    }
    if (!saysNothing(said)) {
      return { kind: 'answers', answers: { frame: said } };
    }
    print(`${WORDLESS}\n`);
  }
};

/** The accept: only `y` or `yes` accepts, an empty line or a `no` stops, and anything else corrects the last chunk, under `id`. */
const accept = async ({ ask, print }: Terminal, id: string): Promise<Reply> => {
  print('\nThe playback is over with nothing corrected.\n');
  const said = await line(ask, 'Accept it and write keyframes.md? y, or say what to change: ');
  if (said === null || ['', 'n', 'no', '/pause'].includes(said.toLowerCase())) {
    return STOP;
  }
  return ['y', 'yes'].includes(said.toLowerCase()) ? { kind: 'accept' } : { kind: 'answers', answers: { [id]: said } };
};

/** A refused accept: the problem, then what they'd change, as a correction of the last chunk, under `id`. An empty line stops. */
const refusal = async ({ ask, print }: Terminal, problem: string, id: string | undefined): Promise<Reply> => {
  print(`\n${problem}\n`);
  if (id === undefined) {
    return STOP;
  }
  const said = await line(ask, 'What would you change? Enter stops: ');
  return said === null || said === '' || said === '/pause' ? STOP : { kind: 'answers', answers: { [id]: said } };
};

/**
 * Asks the person what a turn shows, and gives what they said. `last` is the id of the last chunk
 * played, as the accept gave it, which a refused accept's correction goes under.
 */
export const promptFor = (terminal: Terminal, shown: Waiting, last?: string): Promise<Reply> => {
  switch (shown.kind) {
    case 'questions':
      return round(terminal, shown);
    case 'chunk':
      return chunk(terminal, shown);
    case 'research':
      return research(terminal, shown.message);
    case 'accept':
      return accept(terminal, shown.id);
    case 'refused':
      return refusal(terminal, shown.problem, last);
    default:
      return Promise.resolve(STOP);
  }
};
