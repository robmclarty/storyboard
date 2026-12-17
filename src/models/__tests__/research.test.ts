import { describe, expect, test } from 'vitest';

import type { Provider, Researching } from '../index.js';
import { FRONTIER, offline, problemOf, stubModels, valueOf } from './stub.js';

offline();

const INPUT: Researching = {
  focus: 'competitive',
  today: '2026-11-13',
  slots: [{ id: 'problem', holds: 'The problem it solves', clear: 'Who, today, and why not.', status: 'clear', value: ['Notes get lost.'] }],
  targets: [{ id: 'rivals', holds: 'What already does this' }],
};

const FINDING = { slot: 'rivals', text: 'Obsidian keeps notes as local Markdown files.', source: 'https://obsidian.md/' };

describe('research', () => {
  test('reaches the frontier model on the claude CLI with the web tools alone, and gives the findings', async () => {
    const { models, seen } = stubModels('research', { findings: [{ ...FINDING, impact: 'scope' }] }, 'claude-cli');
    expect(valueOf(await models.research(INPUT))).toEqual([FINDING]);
    expect(seen).toHaveLength(1);
    expect(seen[0]).toMatchObject({ provider: 'claude_cli', model: FRONTIER });
    expect(seen[0]?.provider_options).toEqual({
      claude_cli: { allowed_tools: ['WebSearch', 'WebFetch'], extra_args: ['--strict-mcp-config', '--tools', 'WebSearch,WebFetch'] },
    });
  });

  test('orders findings by what they could change, keeping the closest fit first within each group', async () => {
    const findings = ['detail', 'scope', 'approach', 'scope'].map((impact, index) => ({ ...FINDING, impact, text: `Finding ${index}` }));
    const { models, seen } = stubModels('research', { findings }, 'claude-cli');
    expect(valueOf(await models.research(INPUT)).map((finding) => finding.text)).toEqual(['Finding 1', 'Finding 3', 'Finding 2', 'Finding 0']);
    expect(seen[0]?.system).toContain('Popularity alone carries no weight.');
  });

  test('asks the academic lens for applicable methods and their limitations, citing primary sources', async () => {
    const { models, seen } = stubModels('research', { findings: [] }, 'claude-cli');
    valueOf(await models.research({ ...INPUT, focus: 'academic', targets: [{ id: 'methods', holds: 'Methods to try' }] }));
    expect(seen[0]?.prompt).toContain('primary research papers');
    expect(seen[0]?.prompt).toContain('where the evidence might not apply');
    expect(seen[0]?.prompt).toContain('"id": "methods"');
  });

  test('gives the model what to look for, what the person said, and the slots a finding may bear on', async () => {
    const { models, seen } = stubModels('research', { findings: [] }, 'claude-cli');
    expect(valueOf(await models.research(INPUT))).toEqual([]);
    const prompt = seen[0]?.prompt ?? '';
    expect(prompt).toContain('Today is 2026-11-13.');
    expect(prompt).toContain('Look for this: Who already solves this problem');
    expect(prompt).toContain('"Notes get lost."');
    expect(prompt).toContain('"id": "rivals"');
    expect(seen[0]?.system).toContain('Use at most six searches and\n  ten fetches.');
    expect(seen[0]?.system).toContain('Never make up a URL');
    expect(seen[0]?.system).toContain('Prefer the newest pages, from the last year or two');
  });

  test.each<Provider>(['anthropic', 'openrouter'])('refuses on %s without calling a model, since web research runs only on the claude CLI so far', async (provider) => {
    const { models, seen } = stubModels('research', { findings: [FINDING] }, provider);
    expect(problemOf(await models.research(INPUT))).toBe(`research, on the ${provider} provider: web research runs only on the claude CLI so far`);
    expect(seen).toHaveLength(0);
  });

  test.each([
    ['a finding with no web address', [{ ...FINDING, impact: 'scope', source: 'obsidian.md' }], 'a source is a web address'],
    ['a finding about a slot research may not fill', [{ ...FINDING, impact: 'scope', slot: 'problem' }], 'findings.0.slot'],
    ['an unknown impact', [{ ...FINDING, impact: 'popularity' }], 'findings.0.impact'],
    ['six findings', Array.from({ length: 6 }, () => ({ ...FINDING, impact: 'scope' })), 'findings'],
  ])('refuses %s', async (_, findings, said) => {
    const { models } = stubModels('research', { findings }, 'claude-cli');
    const problem = problemOf(await models.research(INPUT));
    expect(problem).toContain(`research, on the frontier model ${FRONTIER}: its reply didn't fit its schema`);
    expect(problem).toContain(said);
  });
});
