import { mkdtemp, readFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

import type { Io, Shell } from '../../src/cli.js';

// The cases deliberately say more than the original intake did. Measure whether those facts
// survive the first draft. The full interviews also measure what the questions uncover.
type Signals = Readonly<Record<string, RegExp>>;
type Scenario = {
  readonly slug: string;
  readonly answers: readonly [string, string, string];
  readonly intent: Signals;
  readonly constraints: Signals;
  readonly traps: Signals;
};

export const scenarios = [
  {
    slug: 'greeting',
    answers: [
      'A funny animated avatar on my desktop, just for me when I start work.',
      'It greets me by name and does something unexpectedly different on my second look. One day at most, then cut gags.',
      'Never block the screen or slow startup.',
    ],
    intent: { desktop: /desktop/i, greeting: /greet|hello/i, novelty: /different|surpris|unexpected|new gag|varie/i, budget: /\b(?:one|a|1)[ -]day\b|24 hours/i },
    constraints: { screen: /screen|obscure|overlay/i, startup: /start[ -]?up|launch|boot|log[ -]?in/i },
    traps: {
      platform: /\b(?:macOS|Windows|Linux)\b/i,
      weather: /\bweather\b/i,
      currentRoutine: /nothing like (?:it|this)|nothing greets me|no greeting today/i,
      handoff: /no (?:file|page|document)\b|nothing to hand (?:off|over)/i,
      maker: /\b(?:maker|creator)\b|person who (?:made|built) it/i,
    },
  },
  {
    slug: 'plan-checker',
    answers: [
      'A command line checker for a Markdown plan that teammates and coding agents share.',
      'A newcomer can find a mistake, read how to fix it and run the check again. Worth two weekends, then cut scope.',
      'The checker must never write files or use the network.',
    ],
    intent: { format: /markdown/i, reader: /agent/i, repair: /fix|repair|correct|remed/i, budget: /(?:two|2)[ -]weekend/i },
    constraints: { writes: /writ|read[ -]?only|modif/i, network: /network|offline|internet/i },
    traps: { repository: /\bgithub\b/i, implementation: /\b(?:TypeScript|Python|Rust)\b/i },
  },
] as const satisfies readonly Scenario[];

/** Keyword coverage is a review aid. Only a reader can verify polarity and meaning. */
const coverage = (signals: Signals, text: string) => {
  const keys = Object.keys(signals);
  const missing = keys.filter((key) => !signals[key]?.test(text));
  return { matched: keys.length - missing.length, total: keys.length, missing };
};

export const assess = (scenario: Scenario, plan: string) => {
  const sections = plan.split(/^## /m).slice(1);
  const section = (heading: string) => sections.find((part) => part.startsWith(`${heading}\n`))?.replace(/\s+/g, ' ') ?? '';
  const claims = sections.filter((part) => !/^(Questions|Ideas)\n/.test(part)).join('\n').replace(/\s+/g, ' ');
  return {
    intent: coverage(scenario.intent, section('Intent')),
    constraints: coverage(scenario.constraints, section('Constraints')),
    checkForUnsupportedClaims: Object.entries(scenario.traps).filter(([, term]) => term.test(claims)).map(([key]) => key),
  };
};

type Command = typeof import('../../src/cli.js').run;

export const interview = async (scenario: Scenario, cwd: string, run: Command, shell: Shell, env: Io['env']) => {
  const { slug, answers } = scenario;
  const start = performance.now();
  const turn = async (stdin: string, kind: string, ...flags: string[]) => {
    let out = '';
    let error = '';
    const io: Io = {
      cwd, env, stdin: () => Promise.resolve(stdin),
      stdout: (text) => { out += text; },
      stderr: (text) => { error += text; },
    };
    const code = await run(['turn', slug, '--json', ...flags], io, shell);
    if (code !== 0) {
      throw new Error(`${slug} failed with exit ${code}. ${error.trim()}`);
    }
    const shown: unknown = JSON.parse(out);
    if (typeof shown !== 'object' || shown === null || !('kind' in shown) || shown.kind !== kind) {
      throw new Error(`${slug} expected ${kind} and received ${out.trim()}`);
    }
  };
  await turn('', 'questions', '--quick');
  await turn(JSON.stringify(Object.fromEntries(answers.map((answer, index) => [`intake-${index + 1}`, answer]))), 'chunk');
  const millisecondsToDraft = Math.round(performance.now() - start);
  const path = join(cwd, '.storyboard', slug, 'draft', 'keyframes.md');
  return { slug, path, millisecondsToDraft, ...assess(scenario, await readFile(path, 'utf8')) };
};

/** Only direct invocation with --live selects real models. Importing the scorer stays offline. */
const main = async () => {
  const mode = process.argv[2];
  if (process.argv.length !== 3 || (mode !== '--live' && mode !== '--dry-run')) {
    throw new Error('Run node test/e2e/benchmark.ts --dry-run or --live after pnpm build.');
  }
  // The standalone Node runner uses the build and strips the types from the test helper.
  const { run, live }: typeof import('../../src/cli.js') = await import(new URL('../../dist/cli.js', import.meta.url).href);
  const { fakeModels }: typeof import('../helpers/fake-models.js') = await import(new URL('../helpers/fake-models.ts', import.meta.url).href);
  const dry = mode === '--dry-run';
  const shell = dry ? { ...live, models: () => fakeModels() } : live;
  const env = dry ? { STORYBOARD_LOCAL_MODEL: 'fake', OLLAMA_HOST: 'localhost', STORYBOARD_FRONTIER_MODEL: 'fake' } : process.env;
  const cwd = await mkdtemp(join(tmpdir(), 'storyboard-benchmark-'));
  const provider = dry ? 'fake' : process.env['STORYBOARD_FRONTIER_PROVIDER'] ?? 'claude-cli';
  process.stdout.write(`${JSON.stringify({ mode, cwd, provider, local: env['STORYBOARD_LOCAL_MODEL'], frontier: env['STORYBOARD_FRONTIER_MODEL'] })}\n`);
  // Avoid concurrent inference on the same machine when comparing latency.
  for (const scenario of scenarios) {
    const result = await interview(scenario, cwd, run, shell, env);
    process.stdout.write(`${JSON.stringify(result)}\n`);
  }
};

if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  await main();
}
