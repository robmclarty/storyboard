import { readFileSync } from 'node:fs';
import { basename, resolve } from 'node:path';
import { parseArgs } from 'node:util';

import { lastSaved, type Read } from './brief/index.js';
import type { Preview } from './draft.js';
import { loadSession, runTurn, type Request, type Shown } from './flow.js';
import { openModels, settingsOf, type Models, type Settings } from './models/index.js';
import { partPlan } from './parts.js';
import { renderSurvey } from './place.js';
import { readRepo } from './repo.js';
import { previewStaged, rate, spec, status } from './review.js';
import { openStore, savedRound, type Store } from './store.js';
import { promptFor, type Ask, type Reply, type Terminal } from './prompt.js';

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
                  [--quick] [--skip-research] [--existing [--from <source>]]
                  [--progress] [--revision <revision>]
  storyboard preview [slug] [--dir <project>] [--json]
  storyboard inspect [--dir <project>] [--json]
  storyboard part <concern> [slug] --from <source> --from <source> --from <source>
                  [--why <purpose>] [--accept] [--dir <project>]
  storyboard status [slug] [--dir <project>] [--json]
  storyboard rate <1-5> [slug] [--note <text>] [--dir <project>]
  storyboard spec [slug] [--ask | --accept] [--dir <project>]
  storyboard --help | --version
`;

const HELP = `storyboard turns an interview into a reviewed plan and an optional behavior spec.

${USAGE}
storyboard turn runs the interview for the session <slug>, which is the project folder's name
unless you give one. Its files are in <project>/.storyboard/<slug>/.

At a terminal it asks: it shows what's waiting, reads each reply as a line, and goes on turn
after turn until the draft is accepted, a turn can't go on, or you stop with Ctrl-D or /pause.
Each completed answer is saved locally. At a question /draft uses the answers so far.
Use status to see progress without advancing. /rate scores annoyance from 1 (frictionless) to
5 (very annoying) at any time. After acceptance, spec previews a behavior spec.
Use spec --ask for gaps and spec --accept to publish the preview.

  a menu           a number is that option, Enter is the recommended one, and any other text is
                   your own words
  an open question type your answer; an empty line shows the recommended answer, and a second
                   one takes it
  research         Enter searches, skip keeps interviewing, or type a correction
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

  --from <source>  select a standing core rule by file:line or unique ID at intake
  --quick          start with three questions then draft, without research
  --skip-research  at the checkpoint, continue with intent without searching
  --existing       start with evidence from this project (a short excerpt and part
                   names may reach the models with your answers). Use inspect locally first.
  --dir <project>  the project being planned (default: this folder)
  --json           print what comes next as JSON, for a front end
  --progress       with --json, say what it's doing on stderr while a turn runs, as a JSON
                   object a line
  --done           stop asking and draft now; at a terminal, for the first turn only
  --accept         write the draft to <project>/keyframes.md, when its check is clean
  --revision <r>   with --accept, write the draft only when it's still the one preview showed
  --no-input       never ask, even at a terminal: print what's waiting and exit

storyboard preview shows the staged plan once its playback has ended: the exact text, where an
accept would write it, what keyframes check makes of it and the revision that names it. After the
accept it shows the accepted plan the same way, but only while keyframes.md is still exactly what
was accepted. It needs no model, writes nothing and never moves the session on.

It reaches a local model on Ollama, and a frontier model through the provider you choose. It
reads these settings from the environment:

  STORYBOARD_METHODS            set to 1 to include research on methods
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
  readonly revision: string | undefined;
  readonly progress: boolean;
  readonly noInput: boolean;
  readonly from: readonly string[];
  readonly quick: boolean;
  readonly existing: boolean;
  readonly skipResearch: boolean;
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
        from: { type: 'string', multiple: true },
        quick: { type: 'boolean', default: false },
        existing: { type: 'boolean', default: false },
        'skip-research': { type: 'boolean', default: false },
        accept: { type: 'boolean', default: false },
        revision: { type: 'string' },
        progress: { type: 'boolean', default: false },
        'no-input': { type: 'boolean', default: false },
      },
    });
    if (values.from && !values.existing) return 'Select sources with --existing --from <path:line>.';
    if (values.revision !== undefined && !values.accept) return 'Use --revision with --accept, to accept the plan a preview showed.';
    if (values.progress && !values.json) return 'Use --progress with --json. At a terminal the interview says what it is doing already.';
    if (positionals.length > 1) {
      return `turn takes one slug at most, and was given ${positionals.length}: ${positionals.join(' ')}`;
    }
    return {
      slug: positionals[0], dir: values.dir, json: values.json, done: values.done, accept: values.accept, noInput: values['no-input'],
      revision: values.revision, progress: values.progress,
      from: values.from ?? [], quick: values.quick, existing: values.existing, skipResearch: values['skip-research'],
    };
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
      return shown.message;
    case 'research':
      return `${shown.message}\nRun the next turn to search, --skip-research to keep interviewing without it, or --done to draft. Send a correction under "frame".`;
    default:
      return '';
  }
};

/** What the person sends with one turn: their answers, and whether they said done or accepted. */
type Said = Pick<Request, 'answers' | 'done' | 'accept' | 'revision' | 'skipResearch' | 'waitForResearch'>;

/** A turn that carries nothing but `answers`. */
const sending = (answers: Said['answers']): Said => ({ answers, done: false, accept: false });

/** What the next turn sends for what the person said at a prompt. */
const saidOf = (reply: Exclude<Reply, { kind: 'stop' }>): Said => {
  switch (reply.kind) {
    case 'answers':
      return sending(reply.answers);
    case 'accept':
      return { ...sending({}), accept: true };
    case 'draft':
      return { ...sending(reply.answers), done: true };
    default:
      return { ...sending({}), skipResearch: true };
  }
};

/**
 * The interview at a terminal: a turn, what it shows asked at a prompt, and the reply sent with
 * the next turn, until the draft is accepted, no planner is needed, a turn can't go on or the
 * person stops. Stopping exits 0, or 1 when what they stopped at was a refused accept. A turn can
 * take minutes, so one plain line before each says what it's doing; only this path prints it.
 */
const converse = async (
  terminal: Terminal,
  store: Store,
  resumeCommand: string,
  first: Said,
  once: (said: Said) => Promise<Read<Shown>>,
  fail: (problem: string) => number,
): Promise<number> => {
  let said = first;
  let firstRound = true;
  let last: string | undefined;
  for (;;) {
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
    let input = terminal;
    if (value.kind === 'questions') {
      const saved = await savedRound(store, value.questions.map((question) => question.id));
      if (!saved.ok) return fail(saved.problem);
      const count = Object.keys(saved.value).length;
      if (firstRound) {
        terminal.print('Answers save as you go. /pause to stop · /draft for a plan · /rate for feedback\n');
        firstRound = false;
      }
      if (count) terminal.print(`${lastSaved(saved.value)}\n`);
      input = {
        ...terminal, saved: saved.value,
        remember: async (answers) => {
          const written = await store.save('pending.json', JSON.stringify(answers));
          if (!written.ok) throw new Error(written.problem);
        },
      };
    }
    const reply = await promptFor(input, value, last);
    if (reply.kind === 'stop') {
      terminal.print(value.kind === 'refused' ? '' : `Paused. Resume with ${resumeCommand}\n`);
      return value.kind === 'refused' ? 1 : 0;
    }
    said = saidOf(reply);
  }
};

// A rating never reaches the interview, including at a correction or a spec prompt.
const withRatings = (ask: Ask, print: Io['stdout'], key: Pick<Request, 'project' | 'slug'>, now: Shell['now'], stage?: 'spec'): Ask =>
  async (label) => {
    for (;;) {
      const line = await ask(label);
      const command = line === null ? null : /^\s*\/rate(?:\s+(\S+)(?:\s+(.+))?)?\s*$/.exec(line);
      if (!command) return line;
      const result = await rate(key, command[1] ?? '', command[2], now(), stage);
      print(`${result.ok ? result.value : result.problem}\n`);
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
  const store = openStore(project, slug);
  if (!store.ok) return fail(store.problem);
  const first: Said = {
    answers, done: parsed.done, accept: parsed.accept, skipResearch: parsed.skipResearch,
    waitForResearch: ask !== undefined || parsed.noInput,
    ...(parsed.revision === undefined ? {} : { revision: parsed.revision }),
  };
  // A person at the terminal reads each step as a line. A front end that asked for them gets each
  // as an object on stderr, so stdout still holds the one object the turn prints.
  const asLine = (line: string): void => io.stdout(`${line}\n`);
  const asObject = (text: string): void => io.stderr(`${JSON.stringify({ kind: 'progress', text })}\n`);
  const steps = ask || parsed.progress ? { progress: ask ? asLine : asObject } : {};
  // The models are opened once and let go once, however many turns the call runs.
  const models = shell.models(settings.value);
  const once = (said: Said): Promise<Read<Shown>> => runTurn(
    { models, now: shell.now, ...steps },
    {
      project, slug, ...said, interactive: ask !== undefined, from: said === first ? parsed.from : [],
      existing: parsed.existing, quick: parsed.quick, methods: io.env['STORYBOARD_METHODS'] === '1',
    },
  );
  try {
    if (ask !== undefined) {
      const resumeCommand = commandFor(parsed.slug, parsed.dir);
      const prompt = withRatings(ask, io.stdout, { project, slug }, shell.now);
      return await converse({ ask: prompt, print: io.stdout }, store.value, resumeCommand, first, once, fail);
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
  if (['rate', 'status', 'inspect', 'spec', 'part', 'preview'].includes(argv[0] ?? '')) {
    return local(argv, io, shell.now);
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

const quote = (arg: string) => /^[\w./-]+$/.test(arg) ? arg : `'${arg.replaceAll("'", "'\\''")}'`;

/** Print the actual session and project for resuming, including names with spaces. */
const commandFor = (slug?: string, dir?: string): string => {
  return ['storyboard turn', ...(dir ? ['--dir', quote(dir)] : []), ...(slug ? [quote(slug)] : [])].join(' ');
};

/**
 * A previewed plan as text: the plan itself, then what a person needs to know before accepting it,
 * or, for the plan that was already accepted, that it is that plan and whether it still passes.
 */
const previewText = ({ text, path, exists, check, revision }: Preview, accepted: boolean, accept: string): string => {
  const findings = check.findings.map(({ line, severity, message }) => `- Line ${line}, ${severity}: ${message}`);
  if (accepted) {
    // A check that reached no verdict didn't fail it, so it says the plan couldn't be checked.
    const now = check.verdict === 'unavailable' ? "It couldn't be checked now" : "It doesn't pass keyframes check now";
    return [
      text.trimEnd(),
      '---',
      `This is the accepted plan, exactly as it is at ${path}.`,
      check.problem === null ? 'keyframes check still passes it.' : `${now}: ${check.problem}.`,
      ...findings,
    ].join('\n');
  }
  return [
    text.trimEnd(),
    '---',
    check.problem === null ? 'keyframes check passes it.' : `It can't be accepted: ${check.problem}.`,
    ...findings,
    exists ? `There's already a file at ${path}, and accepting never writes over one.` : `Accepting writes it to ${path}. To accept exactly this text, run`,
    ...(exists ? [] : [`  ${accept} --accept --revision ${revision}`]),
  ].join('\n');
};

/** These operations are local even when no model settings exist. */
const local = async (argv: readonly string[], io: Io, now: Shell['now']): Promise<number> => {
  const command = argv[0];
  const fail = (problem: string): number => {
    io.stderr(`storyboard: ${problem}\n`);
    // A front end reads a preview as it reads a turn, so it gets the problem as an object too.
    if (command === 'preview' && argv.includes('--json')) {
      io.stdout(`${JSON.stringify({ kind: 'error', problem })}\n`);
    }
    return 2;
  };
  const print = (text: string): number => {
    io.stdout(`${text.trimEnd()}\n`);
    return 0;
  };
  try {
    const { positionals, values } = parseArgs({
      args: argv.slice(1), allowPositionals: true,
      options: {
        dir: { type: 'string' }, json: { type: 'boolean' }, note: { type: 'string' },
        from: { type: 'string', multiple: true }, why: { type: 'string' },
        ask: { type: 'boolean' }, accept: { type: 'boolean' },
      },
    });
    const project = resolve(io.cwd, values.dir ?? '.');
    const concern = command === 'part' ? positionals.shift() : undefined;
    const score = command === 'rate' ? positionals.shift() : undefined;
    if (positionals.length > (command === 'inspect' ? 0 : 1)
      || (values.note !== undefined && command !== 'rate')
      || ((values.from || values.why !== undefined) && command !== 'part')
      || (values.ask && command !== 'spec')
      || (values.accept && command !== 'spec' && command !== 'part')
      || (values.json && command !== 'inspect' && command !== 'status' && command !== 'preview')) return fail(USAGE);
    const key = { project, slug: positionals[0] ?? basename(project) };
    switch (command) {
      case 'part': {
        const result = await partPlan({ ...key, concern: concern ?? '', from: values.from ?? [], why: values.why, accept: values.accept ?? false });
        return result.ok ? print(result.value) : fail(result.problem);
      }
      case 'inspect': {
        const survey = await readRepo(project);
        return survey.ok ? print(values.json ? JSON.stringify(survey.value) : renderSurvey(survey.value)) : fail(survey.problem);
      }
      case 'rate': {
        const saved = await rate(key, score ?? '', values.note, now());
        return saved.ok ? print(saved.value) : fail(saved.problem);
      }
      case 'preview': {
        const staged = await previewStaged(key);
        if (!staged.ok) return fail(staged.problem);
        const { preview, accepted } = staged.value;
        return print(values.json ? JSON.stringify({ kind: 'preview', ...preview }) : previewText(preview, accepted, commandFor(positionals[0], values.dir)));
      }
      case 'status': {
        const report = await status(key);
        return report.ok ? print(values.json ? JSON.stringify(report.value.details) : report.value.text) : fail(report.problem);
      }
      default: {
        if (values.ask && (!io.ask || values.accept)) return fail('Use spec --ask at a terminal, then --accept separately.');
        const loaded = await loadSession(key);
        if (!loaded.ok) return fail(loaded.problem);
        const result = await spec({ ...loaded.value, accept: values.accept ?? false, ...(values.ask && io.ask ? { ask: withRatings(io.ask, io.stdout, key, now, 'spec') } : {}) });
        return result.ok ? print(result.value) : fail(result.problem);
      }
    }
  } catch (error) {
    return fail(error instanceof Error ? error.message : String(error));
  }
};
