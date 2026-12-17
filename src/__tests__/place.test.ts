import { describe, expect, test } from 'vitest';

import type { Question } from '../brief/index.js';
import { confirmedSources, existingQuestions, partSources, place, renderSurvey } from '../place.js';

const INTAKE: readonly Question[] = ['What?', 'When?', 'What must never happen?'].map((text, index) => ({
  id: `intake-${index + 1}`, slots: ['problem'], text, recommended: null, options: [],
}));

const listed = (files: Record<string, string>, complete = ['']) =>
  place({ files: new Map(Object.entries(files)), paths: new Set(['src', 'src/api', 'test']), folders: new Set(['src', 'src/api', 'test']), complete: new Set(complete), notes: [] });

describe('placement proposals', () => {
  test('requires an explicit unique source and never treats history, a missing target or a partial quote as a rule', () => {
    const survey = listed({
      'decisions.md': [
        '- C1: Keep notes offline.',
        '- C2: Superseded.',
        '- C3: Missing pointer file:gone.ts',
        '- S1: Type a word and see a matching note.',
        `- C4: ${'Very long. '.repeat(40)}`,
      ].join('\n'),
      'docs/constraints.md': '- C1: Never overwrite.',
      'keyframes.md': '- S1: Already in the plan.',
    });
    expect(confirmedSources(['docs/constraints.md:1', 'S1'], survey)).toEqual({
      ok: true,
      value: [
        { source: 'docs/constraints.md:1', text: 'C1: Never overwrite.' },
        { source: 'decisions.md:4', text: 'S1: Type a word and see a matching note.' },
      ],
    });
    for (const id of ['C1', 'C2', 'C3', 'C4', 'unknown', 'keyframes.md:1']) {
      expect(confirmedSources([id], survey).ok).toBe(false);
    }
    expect(confirmedSources(['S1', 'decisions.md:4'], survey).ok).toBe(false);
    expect(partSources(['decisions.md:1', 'docs/constraints.md:1'], survey).ok).toBe(false);
    expect(partSources(['decisions.md:1', 'docs/constraints.md:1', 'S1'], survey).ok).toBe(false);
  });

  test('shows the evidence and puts history and conflicts aside', () => {
    const survey = listed({
      'docs/decisions.md': [
        '# Decisions',
        '',
        '- **D1 (storage)**: Use SQLite.',
        '- **D2 (retired)**: Superseded by D1.',
        '## Constraints',
        '- **C1 (offline)**: No runtime dependencies.',
        '- **C2 (no-sync)**: Never sync.',
        '  - held-by: file:test/sync.test.ts#"stays offline"',
        '- **C3 (no-write)**: No writes.',
        '  - held-by: file:test/write.test.ts#"does not write" (new)',
        '## Scenarios',
        '- Someone writes a note | it appears.',
        '```',
        '- Example only.',
        '```',
      ].join('\n'),
      'package.json': '{"dependencies":{"sqlite":"1"}}',
    }, ['', 'test']);
    expect(survey.items.map((item) => item.placement)).toEqual(['core', 'log', 'omitted', 'omitted', 'core', 'core']);
    expect(survey.items[3]?.reason).toBe('test/sync.test.ts is missing');
    const rendered = renderSurvey(survey);
    expect(rendered).toContain('docs/decisions.md:3');
    expect(rendered).toContain('package.json declares runtime dependencies');
    expect(rendered).toContain('Someone writes a note \\| it appears.');
    expect(rendered).not.toContain('Example only.');
    const questions = existingQuestions(survey, INTAKE);
    expect(questions).toHaveLength(3);
    expect(questions[0]?.text).toContain('src/api');
    expect(questions[2]?.text).toContain('docs/decisions.md:6');
    expect(questions[2]?.text).toContain('set aside');
    expect(questions.map(({ text: _text, ...other }) => other)).toEqual(INTAKE.map(({ text: _text, ...other }) => other));
  });

  test('a partial inventory never implies that an unvisited path is missing', () => {
    const survey = listed({ 'README.md': '- C1: Saves work.\n  - held-by: file:test/save.test.ts' });
    expect(survey.items[0]?.placement).toBe('core');
  });

  test('keeps the status of a standalone decision record, including a rejected one', () => {
    const survey = listed({
      'docs/adr/0001-storage.md': '# 0001 Use SQLite\n\n## Status\n\nAccepted\n\n## Rationale\n\nOne file.',
      'docs/adr/0002-cloud.md': '# ADR-2 Upload notes\n\n**Status:** Rejected',
      'docs/decisions/3-search.md': '# Index all notes\n\nStatus: Proposed',
    });
    expect(survey.items).toMatchObject([
      { placement: 'core', hasWhy: true, text: '[Accepted] 0001 Use SQLite' },
      { placement: 'log', text: '[Rejected] ADR-2 Upload notes' },
      { placement: 'log', reason: 'Awaiting a decision' },
    ]);
  });

  test('a scoped document earns a proposed part after three current rules', () => {
    const survey = listed({
      'src/api/README.md': '## Decisions\n- Use JSON because clients expect it.\n- Keep requests small.\n## Constraints\n- No writes.',
      'src/other/README.md': '## Constraints\n- No access.\n- No writes.',
    });
    expect(survey.items.map((item) => item.placement)).toEqual(['part', 'part', 'part', 'core', 'core']);
    const last = existingQuestions(survey, INTAKE).at(-1);
    expect(last?.text).toContain('Keep requests small.');
    expect(last?.text).toContain('why?');
  });

  test('no decision candidates leaves room for the original question', () => {
    const survey = listed({ 'package.json': 'broken' });
    expect(existingQuestions(survey, INTAKE).at(-1)).toEqual(INTAKE.at(-1));
    expect(renderSurvey(survey)).toContain('No explicit decisions');
  });
});
