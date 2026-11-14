import {
  claude_cli_error,
  incomplete_generation_error,
  model_step,
  provider_auth_error,
  provider_error,
  rate_limit_error,
  run,
  schema_validation_error,
  turn_timeout_error,
  type Engine,
  type SchemaIssue,
  type ToolSchema,
} from 'fascicle';

import type { Read } from '../brief/index.js';

// Every call runs one `model_step`: a system prompt whose first line names the call, a zod schema
// the engine holds the reply to, and the user message assembled for it. A reply that fails its
// schema, after the engine's one repair pass, comes back as a refusal, never as a value the edge
// guessed at. So does a model that can't be reached. Anything else is a bug, and throws.

/**
 * Which model a call reaches and the model's id: Ollama for the local model, and for the frontier
 * one the provider the settings chose, by the name fascicle gives it (D21 (frontier-provider)).
 */
export type Reach = { readonly provider: 'ollama' | 'claude_cli' | 'anthropic' | 'openrouter'; readonly model: string };

/**
 * What every call on the claude CLI runs it with: no built-in tools and no MCP servers, so it can
 * only answer, and never read the project (D21 (frontier-provider)).
 */
const NO_TOOLS = { claude_cli: { extra_args: ['--strict-mcp-config', '--tools', ''] } };

/** The web's two tools, by the claude CLI's names, and nothing that reads a file. */
const WEB = ['WebSearch', 'WebFetch'];

/**
 * What a research call on the claude CLI runs it with: the web's two tools alone, offered and
 * allowed, so it can search and fetch but never read the project, and no MCP servers. Every other
 * call keeps `NO_TOOLS` (D21 (frontier-provider), and its exception for research).
 */
const WEB_TOOLS = { claude_cli: { allowed_tools: WEB, extra_args: ['--strict-mcp-config', '--tools', WEB.join(',')] } };

/** One call to a model, as a `model_step` is configured. */
type Call<T> = Reach & {
  readonly engine: Engine;
  /** The call's name, which is also the first line of its system prompt after `storyboard/`. */
  readonly id: string;
  readonly system: string;
  readonly schema: ToolSchema<T>;
  readonly max_tokens?: number;
  /** Whether it may search and fetch the web: only research's calls, and only on the claude CLI. */
  readonly web?: true;
};

/** How many issues a refusal names before it stops. */
const ISSUES = 3;

/** A schema issue, such as `updates.0.status: Invalid option`. */
const issueOf = ({ path, message }: SchemaIssue): string =>
  path === undefined || path.length === 0 ? message : `${path.map(String).join('.')}: ${message}`;

/** What went wrong, for a refusal, when the error is one a model call can meet; undefined for a bug. */
const problemOf = (error: unknown): string | undefined => {
  if (error instanceof schema_validation_error) {
    const issues = error.schema_issues.slice(0, ISSUES).map(issueOf).join('; ');
    return `its reply didn't fit its schema: ${issues === '' ? error.message : issues}`;
  }
  if (error instanceof incomplete_generation_error) {
    return `its reply stopped before it was whole (${error.finish_reason})`;
  }
  if (error instanceof provider_auth_error) {
    return error.provider === 'claude_cli' ? `the claude CLI isn't logged in: ${error.message}` : `the provider refused its key: ${error.message}`;
  }
  if (error instanceof claude_cli_error) {
    return `the claude CLI didn't answer (${error.reason}): ${error.message}`;
  }
  if (error instanceof rate_limit_error) {
    return `the provider is limiting its rate: ${error.message}`;
  }
  if (error instanceof provider_error || error instanceof turn_timeout_error) {
    return `it couldn't be reached: ${error.message}`;
  }
  return undefined;
};

/** Where a call went, for a refusal: `classify, on the local model qwen3:4b-instruct`. */
const whereOf = ({ id, provider, model }: Reach & { readonly id: string }): string =>
  `${id}, on the ${provider === 'ollama' ? 'local' : 'frontier'} model ${model}`;

/** Runs one call with `prompt` as its user message, giving the reply its schema holds it to. */
export const ask = async <T>(call: Call<T>, prompt: string): Promise<Read<T>> => {
  const { web, ...options } = call;
  const tools = web === true ? WEB_TOOLS : NO_TOOLS;
  const step = model_step({ ...options, schema_repair_attempts: 1, ...(call.provider === 'claude_cli' ? { provider_options: tools } : {}) });
  try {
    return { ok: true, value: await run(step, prompt, { install_signal_handlers: false }) };
  } catch (error) {
    const problem = problemOf(error);
    if (problem === undefined) {
      throw error;
    }
    return { ok: false, problem: `${whereOf(call)}: ${problem}` };
  }
};

/** A value as indented JSON, for a user message. */
export const json = (value: unknown): string => JSON.stringify(value, null, 2);
