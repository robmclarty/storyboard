import { create_engine, type Engine, type EngineConfig, type ProviderConfigMap } from 'fascicle';

import type { Read } from '../brief/index.js';
import type { Reach } from './call.js';
import { classifyOn } from './classify.js';
import { draftOn } from './draft.js';
import { interpretOn } from './interpret.js';
import { phraseOn } from './phrase.js';
import { researchOn } from './research.js';

// The models edge, the only door to a model: one fascicle engine, with Ollama for the local model
// on fascicle's native transport (D7 (native-transports)), and the frontier model on the provider
// the person picks (D21 (frontier-provider)): the claude CLI on their Claude login by default, or
// Anthropic's or OpenRouter's API on the native transport, each with its own key. None needs an
// AI SDK. The claude process fascicle starts for the CLI is a model call, so it belongs to this
// door. The model ids are settings, since the local one differs between machines and the frontier
// one between providers. The wiring and the CLI take the five calls as one value, so a test hands
// them a fake in its place (D9 (models-injected)).

/** The five calls, and a way to let the engine go. */
export type Models = {
  readonly classify: ReturnType<typeof classifyOn>;
  readonly interpret: ReturnType<typeof interpretOn>;
  readonly phrase: ReturnType<typeof phraseOn>;
  readonly research: ReturnType<typeof researchOn>;
  readonly draft: ReturnType<typeof draftOn>;
  /** Lets the engine go. Calling it twice is harmless. */
  readonly dispose: () => Promise<void>;
};

/**
 * Each provider the frontier model can be reached through: fascicle's name for it, how its models
 * are named, and the key it takes, if it takes one. The claude CLI takes none: it runs on the
 * person's own login.
 */
const PROVIDERS = {
  'claude-cli': {
    engine: 'claude_cli',
    model: 'the frontier model, as the claude CLI names it, such as opus or claude-opus-5-5',
    key: undefined,
  },
  anthropic: {
    engine: 'anthropic',
    model: "the frontier model, in Anthropic's ids, such as claude-opus-5-5",
    key: ['ANTHROPIC_API_KEY', "the key for Anthropic's API"],
  },
  openrouter: {
    engine: 'openrouter',
    model: "the frontier model, in OpenRouter's ids, such as anthropic/claude-opus-5.5",
    key: ['OPENROUTER_API_KEY', "the key for OpenRouter's API"],
  },
} as const satisfies Readonly<
  Record<string, { readonly engine: Reach['provider']; readonly model: string; readonly key: readonly [string, string] | undefined }>
>;

/** A provider the frontier model can be reached through. */
export type Provider = keyof typeof PROVIDERS;

/** The provider the frontier model is reached through when the environment names none. */
const DEFAULT_PROVIDER: Provider = 'claude-cli';

/** Where each model is, and which it is. */
export type Settings = {
  readonly local: { readonly host: string; readonly model: string };
  /** The frontier model, the provider it's reached through, and that provider's key when it takes one. */
  readonly frontier:
    | { readonly provider: 'claude-cli'; readonly model: string }
    | { readonly provider: 'anthropic' | 'openrouter'; readonly model: string; readonly key: string };
};

/** Whether `name` is a provider the frontier model can be reached through. */
const isProvider = (name: string): name is Provider => Object.hasOwn(PROVIDERS, name);

/** The settings `provider` needs from the environment, by the variable each is read from, and what each is for. */
const variablesOf = (provider: Provider): readonly (readonly [string, string])[] => {
  const { model, key } = PROVIDERS[provider];
  return [
    ['STORYBOARD_LOCAL_MODEL', 'the local model, such as qwen3:4b-instruct'],
    ['OLLAMA_HOST', "where Ollama runs, such as mini.local, or 127.0.0.1:11434 when it's this machine"],
    ['STORYBOARD_FRONTIER_MODEL', model],
    ...(key === undefined ? [] : [key]),
  ];
};

/** The port Ollama listens on when its host names none. */
const OLLAMA_PORT = '11434';

/**
 * Ollama's host as a URL, read the way Ollama reads `OLLAMA_HOST`: with no scheme, it's http on
 * Ollama's port unless one is given, and with one, it's taken as it is.
 */
const ollamaUrl = (host: string): string => {
  if (/^[a-z][a-z0-9+.-]*:\/\//i.test(host)) {
    return host;
  }
  const [hostport = ''] = host.split('/');
  return /:\d+$/.test(hostport) ? `http://${hostport}` : `http://${hostport}:${OLLAMA_PORT}`;
};

/**
 * Reads the settings from the environment `env`. `STORYBOARD_FRONTIER_PROVIDER` picks the frontier's
 * provider, the claude CLI when it's unset, and a provider outside the three is refused. Then it
 * refuses with every setting that provider needs and isn't set, and what each is for, so one run
 * says all that's missing; a key the provider doesn't take is never asked for.
 */
export const settingsOf = (env: Readonly<Record<string, string | undefined>>): Read<Settings> => {
  const value = (name: string): string => env[name]?.trim() ?? '';
  const named = value('STORYBOARD_FRONTIER_PROVIDER');
  const provider = named === '' ? DEFAULT_PROVIDER : named;
  if (!isProvider(provider)) {
    const known = Object.keys(PROVIDERS).join(', ');
    return { ok: false, problem: `STORYBOARD_FRONTIER_PROVIDER is "${provider}", and storyboard reaches the frontier model through one of: ${known}` };
  }
  const missing = variablesOf(provider).filter(([name]) => value(name) === '');
  if (missing.length > 0) {
    const lines = missing.map(([name, meaning]) => `  ${name}: ${meaning}`).join('\n');
    return { ok: false, problem: `storyboard needs ${missing.length === 1 ? 'this setting' : 'these settings'} in the environment:\n${lines}` };
  }
  const model = value('STORYBOARD_FRONTIER_MODEL');
  return {
    ok: true,
    value: {
      local: { host: ollamaUrl(value('OLLAMA_HOST')), model: value('STORYBOARD_LOCAL_MODEL') },
      frontier: provider === 'claude-cli' ? { provider, model } : { provider, model, key: value(PROVIDERS[provider].key[0]) },
    },
  };
};

/**
 * The frontier's provider as the engine is configured with it. The claude CLI runs on the person's
 * login: fascicle hands it their environment but never an API key, and it reads no settings file,
 * so neither the project's hooks nor its CLAUDE.md reach a call. The others are the native
 * transport with the key.
 */
const frontierConfig = (frontier: Settings['frontier']): ProviderConfigMap => {
  if (frontier.provider === 'claude-cli') {
    return { claude_cli: { auth_mode: 'oauth', setting_sources: [] } };
  }
  if (frontier.provider === 'anthropic') {
    return { anthropic: { api_key: frontier.key, transport: 'native' } };
  }
  return { openrouter: { api_key: frontier.key, transport: 'native' } };
};

/** The engine's config: Ollama on the native transport, and the frontier's provider. */
export const engineConfig = ({ local, frontier }: Settings): EngineConfig => ({
  providers: {
    ollama: { base_url: local.host, transport: 'native' },
    ...frontierConfig(frontier),
  },
});

/** Which model each call on `engine` reaches: the local model's id, and the frontier's provider and id. */
type Reaching = { readonly local: string; readonly frontier: { readonly provider: Provider; readonly model: string } };

/** The five calls on `engine`, `classify` on the local model and the rest on the frontier one. */
export const modelsOn = (engine: Engine, { local, frontier }: Reaching): Models => {
  const reach: Reach = { provider: PROVIDERS[frontier.provider].engine, model: frontier.model };
  return {
    classify: classifyOn(engine, local),
    interpret: interpretOn(engine, reach),
    phrase: phraseOn(engine, reach),
    research: researchOn(engine, reach),
    draft: draftOn(engine, reach),
    dispose: () => engine.dispose(),
  };
};

/** Builds the one engine from the settings, and gives its five calls. Nothing reaches a model until a call runs. */
export const openModels = (settings: Settings): Models =>
  modelsOn(create_engine(engineConfig(settings)), { local: settings.local.model, frontier: settings.frontier });
