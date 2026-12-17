import { sectionsOf } from './emit/index.js';

const part = (heading: string, value?: string) => value ? [`## ${heading}`, value] : [];

type Answers = Readonly<Record<string, string>>;

/** A supplied scenario takes the place of the example question. */
export const behaviorSpec = (plan: string, answers: Answers, bank: readonly { readonly text: string; readonly slots: readonly string[] }[]) => {
  const sections = sectionsOf(plan);
  const known = (id: string) => answers[id]?.trim() ?? (id === 'example' ? sections.get('Scenarios') : undefined);
  const gaps = bank.flatMap(({ text, slots }) => {
    const id = slots[0];
    return id === undefined || known(id) ? [] : [{ id, text }];
  });
  const checks = known('check');
  const spec = [
    '# Behavior',
    'Based on the accepted keyframes.md.',
    ...part('Intent', sections.get('Intent')),
    ...part('Acceptance criteria', known('example')),
    ...part('Failure behavior', known('failure')),
    ...part('Out of scope', known('excluded')),
    ...part('Constraints', sections.get('Constraints')),
    ...part('Decisions', sections.get('Decisions')),
    ...part('Check command or manual verification', checks),
    ...part('Open questions', [sections.get('Questions'), ...gaps.map(({ text }) => `- ${text}`)].filter(Boolean).join('\n')),
  ].join('\n\n');
  return { gaps, spec: `${spec}\n` };
};
