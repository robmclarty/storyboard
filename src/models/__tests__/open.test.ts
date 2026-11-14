import { describe, expect, test } from 'vitest';

import { modelsOn, openModels, settingsOf, type Models, type Provider, type Settings } from '../index.js';
import { engineConfig } from '../open.js';
import { FRONTIER, LOCAL, offline, problemOf, stubEngine, stubModels, valueOf } from './stub.js';

offline();

/** The local model's settings, which every provider needs. */
const LOCAL_ENV = { STORYBOARD_LOCAL_MODEL: 'qwen3.6:35b', OLLAMA_HOST: 'mini.local' };

/** The environment for the default provider, the claude CLI, which takes no key. */
const ENV = { ...LOCAL_ENV, STORYBOARD_FRONTIER_MODEL: 'opus' };

const LOCAL_SETTINGS: Settings['local'] = { host: 'http://mini.local:11434', model: 'qwen3.6:35b' };

const SETTINGS: Settings = { local: LOCAL_SETTINGS, frontier: { provider: 'claude-cli', model: 'opus' } };

/** A slot as the calls take it. */
const SLOT = { id: 'problem', holds: 'The problem', clear: 'Who and why.', status: 'missing', value: [] } as const;

describe('settingsOf', () => {
  test('reaches the frontier through the claude CLI when no provider is named, asking for no key', () => {
    expect(valueOf(settingsOf(ENV))).toEqual(SETTINGS);
    expect(valueOf(settingsOf({ ...ENV, STORYBOARD_FRONTIER_PROVIDER: '  ' }))).toEqual(SETTINGS);
  });

  test.each([
    ['claude-cli', {}, { provider: 'claude-cli', model: 'claude-opus-5-5' }],
    ['anthropic', { ANTHROPIC_API_KEY: 'sk-ant' }, { provider: 'anthropic', model: 'claude-opus-5-5', key: 'sk-ant' }],
    ['openrouter', { OPENROUTER_API_KEY: 'sk-or' }, { provider: 'openrouter', model: 'claude-opus-5-5', key: 'sk-or' }],
  ])('reads the provider %s and its own settings', (provider, keys, frontier) => {
    const env = { ...LOCAL_ENV, STORYBOARD_FRONTIER_PROVIDER: ` ${provider} `, STORYBOARD_FRONTIER_MODEL: 'claude-opus-5-5', ...keys };
    expect(valueOf(settingsOf(env))).toEqual({ local: LOCAL_SETTINGS, frontier });
  });

  test("keeps no key the provider doesn't take, even when one is set", () => {
    const env = { ...ENV, ANTHROPIC_API_KEY: 'sk-ant', OPENROUTER_API_KEY: 'sk-or' };
    expect(valueOf(settingsOf(env)).frontier).toEqual({ provider: 'claude-cli', model: 'opus' });
    expect(valueOf(settingsOf({ ...env, STORYBOARD_FRONTIER_PROVIDER: 'openrouter' })).frontier).toEqual({ provider: 'openrouter', model: 'opus', key: 'sk-or' });
  });

  test.each(['bedrock', 'Anthropic', 'claude_cli'])('refuses the provider %j, naming the three it takes', (provider) => {
    expect(problemOf(settingsOf({ ...ENV, STORYBOARD_FRONTIER_PROVIDER: provider }))).toBe(
      `STORYBOARD_FRONTIER_PROVIDER is "${provider}", and storyboard reaches the frontier model through one of: claude-cli, anthropic, openrouter`,
    );
  });

  test.each([
    ['mini.local', 'http://mini.local:11434'],
    ['127.0.0.1:11500', 'http://127.0.0.1:11500'],
    ['0.0.0.0', 'http://0.0.0.0:11434'],
    ['http://mini.local:8080', 'http://mini.local:8080'],
    ['https://ollama.example.com', 'https://ollama.example.com'],
    ['  mini.local  ', 'http://mini.local:11434'],
  ])('reads OLLAMA_HOST %j the way Ollama does, as %s', (host, url) => {
    expect(valueOf(settingsOf({ ...ENV, OLLAMA_HOST: host })).local.host).toBe(url);
  });

  test('names every setting that is missing or blank, and what each is for', () => {
    const env = { ...ENV, STORYBOARD_FRONTIER_PROVIDER: 'anthropic', STORYBOARD_LOCAL_MODEL: undefined, ANTHROPIC_API_KEY: ' ' };
    const problem = problemOf(settingsOf(env));
    expect(problem).toContain('storyboard needs these settings in the environment');
    expect(problem).toContain('STORYBOARD_LOCAL_MODEL: the local model, such as qwen3:4b-instruct\n');
    expect(problem).toContain("ANTHROPIC_API_KEY: the key for Anthropic's API");
    expect(problem).not.toContain('OLLAMA_HOST');
    expect(problem).not.toContain('STORYBOARD_FRONTIER_MODEL');
  });

  test.each([
    ['claude-cli', 'the frontier model, as the claude CLI names it, such as opus or claude-opus-5-5', []],
    ['anthropic', "the frontier model, in Anthropic's ids, such as claude-opus-5-5", ["ANTHROPIC_API_KEY: the key for Anthropic's API"]],
    ['openrouter', "the frontier model, in OpenRouter's ids, such as anthropic/claude-opus-5.5", ["OPENROUTER_API_KEY: the key for OpenRouter's API"]],
  ])("names only the settings %s needs, its model in that provider's ids", (provider, model, keys) => {
    const problem = problemOf(settingsOf({ ...LOCAL_ENV, STORYBOARD_FRONTIER_PROVIDER: provider }));
    expect(problem.split('\n').slice(1)).toEqual([`  STORYBOARD_FRONTIER_MODEL: ${model}`, ...keys.map((line) => `  ${line}`)]);
  });

  test('names one missing setting on its own', () => {
    const { OLLAMA_HOST: _, ...rest } = ENV;
    expect(problemOf(settingsOf(rest))).toBe(
      "storyboard needs this setting in the environment:\n  OLLAMA_HOST: where Ollama runs, such as mini.local, or 127.0.0.1:11434 when it's this machine",
    );
  });
});

describe('the engine', () => {
  test.each<[string, Settings['frontier'], Readonly<Record<string, unknown>>]>([
    ['the claude CLI on the login, with no key and no settings files', SETTINGS.frontier, { claude_cli: { auth_mode: 'oauth', setting_sources: [] } }],
    ['Anthropic on the native transport', { provider: 'anthropic', model: 'claude-opus-5-5', key: 'sk-ant' }, { anthropic: { api_key: 'sk-ant', transport: 'native' } }],
    ['OpenRouter on the native transport', { provider: 'openrouter', model: 'anthropic/claude-opus-5.5', key: 'sk-or' }, { openrouter: { api_key: 'sk-or', transport: 'native' } }],
  ])('is one engine with Ollama on the native transport, and %s', (_, frontier, provider) => {
    expect(engineConfig({ local: LOCAL_SETTINGS, frontier })).toEqual({
      providers: { ollama: { base_url: 'http://mini.local:11434', transport: 'native' }, ...provider },
    });
  });

  test.each<Settings['frontier']>([SETTINGS.frontier, { provider: 'anthropic', model: 'c', key: 'sk-ant' }, { provider: 'openrouter', model: 'c', key: 'sk-or' }])(
    'opens and closes on $provider without reaching a model',
    async (frontier) => {
      const models = openModels({ local: LOCAL_SETTINGS, frontier });
      expect(Object.keys(models).toSorted()).toEqual(['classify', 'dispose', 'draft', 'interpret', 'phrase', 'research']);
      await models.dispose();
      await models.dispose();
    },
  );

  test.each<[Provider, string]>([
    ['claude-cli', 'claude_cli'],
    ['anthropic', 'anthropic'],
    ['openrouter', 'openrouter'],
  ])('puts classify on the local model and the other three on %s, each with its schema', async (provider, engine) => {
    const replies: Readonly<Record<string, unknown>> = {
      classify: { work: 'library', size: 'medium' },
      interpret: { updates: [] },
      phrase: { questions: [{ slots: ['problem'], kind: 'open', text: 'Who has it?', options: [], recommended: 'You.' }] },
      draft: { intent: 'Notes.', items: [], open: [] },
    };
    const stub = stubEngine(replies);
    const models: Models = modelsOn(stub.engine, { local: LOCAL, frontier: { provider, model: FRONTIER } });
    valueOf(await models.classify([]));
    valueOf(await models.interpret({ slots: [SLOT], said: [] }));
    valueOf(await models.phrase({ round: ['problem'], slots: [SLOT], bank: [], asked: [], findings: [] }));
    valueOf(
      await models.draft({ work: null, size: null, slots: [], open: [], rubric: 'Rubric.', previous: null, corrections: [], findings: [], sources: [] }),
    );
    expect(stub.seen.map(({ name, provider: reached, model }) => [name, reached, model])).toEqual([
      ['classify', 'ollama', LOCAL],
      ['interpret', engine, FRONTIER],
      ['phrase', engine, FRONTIER],
      ['draft', engine, FRONTIER],
    ]);
    expect(stub.seen.every(({ schema }) => schema !== undefined)).toBe(true);
  });

  test('gives the claude CLI no tools on every call: none of its own, and no MCP servers', async () => {
    const { models, seen } = stubModels('interpret', { updates: [] }, 'claude-cli');
    valueOf(await models.interpret({ slots: [SLOT], said: [] }));
    expect(seen[0]?.tools ?? []).toEqual([]);
    expect(seen[0]?.provider_options).toEqual({ claude_cli: { extra_args: ['--strict-mcp-config', '--tools', ''] } });
  });

  test.each<Provider>(['anthropic', 'openrouter'])('gives %s no options of the claude CLI', async (provider) => {
    const { models, seen } = stubModels('interpret', { updates: [] }, provider);
    valueOf(await models.interpret({ slots: [SLOT], said: [] }));
    expect(seen[0]?.provider_options).toBeUndefined();
  });

  test('keeps classify off the claude CLI options, on the local model', async () => {
    const { models, seen } = stubModels('classify', { work: 'library', size: 'small' }, 'claude-cli');
    valueOf(await models.classify([]));
    expect(seen[0]).toMatchObject({ provider: 'ollama', provider_options: undefined });
  });
});
