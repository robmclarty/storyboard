import { readFileSync } from 'node:fs';
import { basename, resolve } from 'node:path';
import { parseArgs } from 'node:util';

import type { Read } from './brief/index.js';
import { runTurn, type Request, type Shown } from './flow.js';
import { openModels, settingsOf, type Models, type Settings } from './models/index.js';
import { promptFor, type Ask, type Reply, type Terminal, type Waiting } from './prompt.js';

/** Where the CLI reads and writes: stdout for what was asked for, stderr for usage problems and errors. */
export type Io = {
  readonly stdout: (text: string) => void;
  readonly stderr: (text: string) => void;
  /** Everything piped in on stdin, or nothing when nothing was. */
  readonly stdin: () => Promise<string>;
  /**
   * Asks the person for one line under a prompt, and gives it, or null at the end of input. It's
   * here only when stdin and stdout are both a terminal, so its presence is how the CLI knows it
   * may prompt, and nothing is piped in when it is.
   */
  readonly ask?: Ask;
  readonly env: Readonly<Record<string, string | undefined>>;
  /** The folder the command runs in, which is the project unless `--dir` names another. */
  readonly cwd: string;
};

/** What the CLI reaches beyond its io: the models, built from the settings, and the clock (D9 (models-injected)). */
export type Shell = {
  readonly models: (settings: Settings) => Models;
  /** The time, as the log stamps it. */
  readonly now: () => string;
};

/** The real models, on the engine the settings describe, and the real clock. The bin passes this. */
export const live: Shell = { models: openModels, now: () => new Date().toISOString() };

const USAGE = `Usage:
  storyboard turn [slug] [--dir <project>] [--json] [--done] [--accept] [--no-input]
  storyboard --help | --version
`;

const HELP = `storyboard interviews a person broad to narrow, then drafts the intent, spec, design and
map the rest of the toolchain builds from.

${USAGE}
storyboard turn runs the interview for the session <slug>, which is the project folder's name
unless you give one. Its files are in <project>/.storyboard/<slug>/.

At a terminal it asks: it shows what's waiting, reads each reply as a line, and goes on turn
after turn until the draft is accepted, a turn can't go on, or you stop with Ctrl-D. Stopping
loses only the replies typed for the round in hand, and the next storyboard turn shows that
round again.

  a menu           a number is that option, Enter is the recommended one, and any other text is
                   your own words
  an open question type your answer; an empty line shows the recommended answer, and a second
                   one takes it
  research         Enter runs it, and skip drafts without it
  a chunk          Enter passes it, and anything else corrects it
  the accept       only y or yes accepts; an empty line, or no, stops with nothing accepted,
                   and anything else corrects the last chunk

An answer is one line. A line ending in \\ carries on to the next, and the lines are joined with
one space.

Anywhere else it runs one turn and prints what comes next: when stdin or stdout isn't a
terminal, or with --json, --accept or --no-input. Answers then come in on stdin as a JSON object
keyed by the id of what was shown: a question's, or a chunk's while the draft plays back. A blank
reply to a chunk passes it, and anything else corrects it. With no answers, it shows what's
waiting again. An answer to a question needs words: one with no letter or digit in it is refused,
and the round still waits.

  --dir <project>  the project being planned (default: this folder)
  --json           print what comes next as JSON, for a front end
  --done           stop asking and draft now; at a terminal, for the first turn only
  --accept         write the draft to <project>/keyframes.md, when its check is clean
  --no-input       never ask, even at a terminal: print what's waiting and exit

It reaches a local model on Ollama, and a frontier model through the provider you choose. It
reads these settings from the environment:

  STORYBOARD_LOCAL_MODEL        the local model, such as qwen3:4b-instruct
  OLLAMA_HOST                   where Ollama runs, such as mini.local
  STORYBOARD_FRONTIER_PROVIDER  claude-cli (the default), anthropic or openrouter
  STORYBOARD_FRONTIER_MODEL     the frontier model, in that provider's ids: such as opus for
                                claude-cli, claude-opus-5-5 for anthropic, or
                                anthropic/claude-opus-5.5 for openrouter
  ANTHROPIC_API_KEY             the key for Anthropic's API, for anthropic alone
  OPENROUTER_API_KEY            the key for OpenRouter's API, for openrouter alone

claude-cli runs the claude command on your Claude login, with no tools, so it needs no key.

Exit codes:
  0  success, and an interview stopped at a prompt
  1  the accept was refused: the draft's check isn't clean, or keyframes.md is already there
  2  a usage problem, a missing setting, a turn that can't go on, or an unexpected error
`;

/** The package's version, if package.json has one. It sits one level above both src/ and dist/. */
const version = (): string | undefined => {
  const pkg: unknown = JSON.parse(readFileSync(new URL('../package.json', import.meta.url), 'utf8'));
  return typeof pkg === 'object' && pkg !== null && 'version' in pkg && typeof pkg.version === 'string'
    ? pkg.version
    : undefined;
};

/** What `storyboard turn` was asked to do. */
type Turn = {
  readonly slug: string | undefined;
  readonly dir: string | undefined;
  readonly json: boolean;
  readonly done: boolean;
  readonly accept: boolean;
  readonly noInput: boolean;
};

/** Reads the arguments after `turn`, or says what's wrong with them. */
const turnArgs = (args: readonly string[]): Turn | string => {
  try {
    const { values, positionals } = parseArgs({
      args: [...args],
      allowPositionals: true,
      strict: true,
      options: {
        dir: { type: 'string' },
        json: { type: 'boolean', default: false },
        done: { type: 'boolean', default: false },
        accept: { type: 'boolean', default: false },
        'no-input': { type: 'boolean', default: false },
      },
    });
    if (positionals.length > 1) {
      return `turn takes one slug at most, and was given ${positionals.length}: ${positionals.join(' ')}`;
    }
    return { slug: positionals[0], dir: values.dir, json: values.json, done: values.done, accept: values.accept, noInput: values['no-input'] };
  } catch (error) {
    return error instanceof Error ? error.message : String(error);
  }
};

/** The answers piped in: a JSON object of text by id, or nothing at all. */
const answersOf = (text: string): Readonly<Record<string, string>> | string => {
  if (text.trim() === '') {
    return {};
  }
  let raw: unknown;
  try {
    raw = JSON.parse(text);
  } catch {
    return "stdin isn't JSON: answers come as a JSON object keyed by the id of what was shown, each value text";
  }
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) {
    return "stdin isn't a JSON object: answers come keyed by the id of what was shown, each value text";
  }
  const answers = Object.entries(raw);
  const odd = answers.find(([, value]) => typeof value !== 'string');
  if (odd !== undefined) {
    return `the answer under "${odd[0]}" isn't text`;
  }
  return Object.fromEntries(answers.flatMap(([id, value]) => (typeof value === 'string' ? [[id, value]] : [])));
};

/** A word with its first letter in uppercase. */
const capital = (word: string): string => `${word.charAt(0).toUpperCase()}${word.slice(1)}`;

/**
 * A round of questions as text: each id and question, a menu's options with the recommended one
 * marked. The hint says the answers' shape in words and names the ids, and shows no value: the
 * first live run's intake answers were a shown "…" sent as it stood.
 */
const questionsText = ({ lens, questions }: Extract<Shown, { kind: 'questions' }>): string => {
  const blocks = questions.map(({ id, text, options, recommended }) => {
    const menu = options.map((option) => `  - ${option}${option === recommended ? ' (recommended)' : ''}`);
    const lean = recommended === null || options.includes(recommended) ? [] : [`  Recommended: ${recommended}`];
    return [`${id}: ${text}`, ...menu, ...lean].join('\n');
  });
  const ids = questions.map((question) => question.id).join(', ');
  const hint =
    questions.length === 1
      ? `Answer on stdin as a JSON object keyed by this id: ${ids}, its value your answer in your own words.`
      : `Answer on stdin as a JSON object keyed by these ids: ${ids}, each value your answer in your own words.`;
  return [`${capital(lens)}, ${questions.length === 1 ? 'one question' : `${questions.length} questions`}:`, ...blocks, hint].join('\n\n');
};

/** What a turn shows, as text for a person at a terminal. */
const textOf = (shown: Shown): string => {
  switch (shown.kind) {
    case 'questions':
      return questionsText(shown);
    case 'chunk':
      return [
        `Chunk ${shown.place} of ${shown.of} of the draft:`,
        shown.text,
        `Reply on stdin as a JSON object keyed by this id: ${shown.id}. A blank value passes it, and anything else corrects it.`,
      ].join('\n\n');
    case 'accept':
      return `The playback is over with nothing corrected. Run storyboard turn --accept to write keyframes.md, or correct the last chunk on stdin, as a JSON object keyed by this id: ${shown.id}, its value what to change.`;
    case 'accepted':
      return [
        `Accepted: the plan is at ${shown.path}.`,
        "Paste keyframes' agent snippet into the file your agents read, such as AGENTS.md, so they read the plan:",
        shown.snippet.trimEnd(),
      ].join('\n\n');
    case 'refused':
      return shown.problem;
    case 'no-planner':
    case 'research':
      return shown.message;
    default:
      return '';
  }
};

/** What the person sends with one turn: their answers, and whether they said done or accepted. */
type Said = Pick<Request, 'answers' | 'done' | 'accept'>;

/** A turn that carries nothing but `answers`. */
const sending = (answers: Said['answers']): Said => ({ answers, done: false, accept: false });

/** What the next turn sends for what the person said at a prompt. Skipping the research is saying done. */
const saidOf = (reply: Exclude<Reply, { kind: 'stop' }>): Said => {
  switch (reply.kind) {
    case 'answers':
      return sending(reply.answers);
    case 'accept':
      return { ...sending({}), accept: true };
    default:
      return { ...sending({}), done: true };
  }
};

/** What the terminal says a turn is doing while it runs, when the shell can't tell more. */
const THINKING = 'Thinking…';

/**
 * What the turn after a reply is doing, as far as the shell can know without asking the flow:
 * Enter at the research stop runs the research, an accept checks the draft, and anything else is
 * a model reading, asking or drafting.
 */
const doingAfter = (shown: Waiting, reply: Exclude<Reply, { kind: 'stop' }>): string => {
  if (reply.kind === 'accept') {
    return 'Checking the draft…';
  }
  return shown.kind === 'research' && reply.kind === 'answers' ? 'Looking on the web, which takes a few minutes…' : THINKING;
};

/**
 * The interview at a terminal: a turn, what it shows asked at a prompt, and the reply sent with
 * the next turn, until the draft is accepted, no planner is needed, a turn can't go on or the
 * person stops. Stopping exits 0, or 1 when what they stopped at was a refused accept. A turn can
 * take minutes, so one plain line before each says what it's doing; only this path prints it.
 */
const converse = async (
  terminal: Terminal,
  first: Said,
  once: (said: Said) => Promise<Read<Shown>>,
  fail: (problem: string) => number,
): Promise<number> => {
  let said = first;
  let doing = THINKING;
  let last: string | undefined;
  for (;;) {
    terminal.print(`${doing}\n`);
    const shown = await once(said);
    if (!shown.ok) {
      return fail(shown.problem);
    }
    const { value } = shown;
    if (value.kind === 'accepted' || value.kind === 'no-planner') {
      terminal.print(`\n${textOf(value)}\n`);
      return 0;
    }
    last = value.kind === 'accept' ? value.id : last;
    const reply = await promptFor(terminal, value, last);
    if (reply.kind === 'stop') {
      terminal.print(value.kind === 'refused' ? '' : 'Stopped, with nothing sent for this round. Run storyboard turn to pick it up here.\n');
      return value.kind === 'refused' ? 1 : 0;
    }
    doing = doingAfter(value, reply);
    said = saidOf(reply);
  }
};

/** Runs `storyboard turn` with what follows it, and returns its exit code. */
const turn = async (args: readonly string[], io: Io, shell: Shell): Promise<number> => {
  const parsed = turnArgs(args);
  if (typeof parsed === 'string') {
    io.stderr(`storyboard: ${parsed}\n\n${USAGE}`);
    return 2;
  }
  const fail = (problem: string): number => {
    io.stderr(`storyboard: ${problem}\n`);
    if (parsed.json) {
      io.stdout(`${JSON.stringify({ kind: 'error', problem })}\n`);
    }
    return 2;
  };
  const settings = settingsOf(io.env);
  if (!settings.ok) {
    return fail(settings.problem);
  }
  // It asks only at a terminal, which is what `ask` being there means, and never under a flag
  // that says one turn: `--json`, `--accept` or `--no-input`. Asking, nothing is piped in.
  const ask = parsed.json || parsed.accept || parsed.noInput ? undefined : io.ask;
  const answers = ask === undefined ? answersOf(await io.stdin()) : {};
  if (typeof answers === 'string') {
    return fail(answers);
  }
  const project = resolve(io.cwd, parsed.dir ?? '.');
  const slug = parsed.slug ?? basename(project);
  const first: Said = { answers, done: parsed.done, accept: parsed.accept };
  // The models are opened once and let go once, however many turns the call runs.
  const models = shell.models(settings.value);
  const once = (said: Said): Promise<Read<Shown>> => runTurn({ models, now: shell.now }, { project, slug, ...said });
  try {
    if (ask !== undefined) {
      return await converse({ ask, print: io.stdout }, first, once, fail);
    }
    const shown = await once(first);
    if (!shown.ok) {
      return fail(shown.problem);
    }
    io.stdout(parsed.json ? `${JSON.stringify(shown.value)}\n` : `${textOf(shown.value)}\n`);
    return shown.value.kind === 'refused' ? 1 : 0;
  } finally {
    await models.dispose();
  }
};

/**
 * Runs one command line and returns its exit code. It never exits the process itself, so the
 * bin, a test or another host can each decide what to do with the code.
 */
export const run = async (argv: readonly string[], io: Io, shell: Shell): Promise<number> => {
  if (argv.length === 0 || argv[0] === 'help' || argv.includes('--help') || argv.includes('-h')) {
    io.stdout(HELP);
    return 0;
  }
  if (argv[0] === 'turn') {
    return turn(argv.slice(1), io, shell);
  }
  if (argv.includes('--version')) {
    const found = version();
    if (found === undefined) {
      io.stderr('storyboard: package.json has no version\n');
      return 2;
    }
    io.stdout(`${found}\n`);
    return 0;
  }
  io.stderr(`storyboard: unknown argument "${argv[0] ?? ''}"\n\n${USAGE}`);
  return 2;
};
