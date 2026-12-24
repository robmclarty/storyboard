import type { Read } from './brief/index.js';
import { emitKeyframes, partEntry, sourceRows, withoutPartEntries, type Draft } from './emit/index.js';
import { loadSession } from './flow.js';
import { check } from './keyframes.js';
import { partSources, type Survey } from './place.js';
import { readRepo } from './repo.js';

// One local second pass after acceptance. The person chooses the rules explicitly and reviews
// their text together. No model invents a rationale or decides which rules belong to a concern.
type Request = {
  readonly project: string;
  readonly slug: string;
  readonly concern: string;
  readonly from: readonly string[];
  readonly why: string | undefined;
  readonly accept: boolean;
};

type Candidate = Survey['items'][number];
type Rule = Draft['items'][number];

const refuse = (problem: string): Read<never> => ({ ok: false, problem });

/** Separate a documented rationale, keeping the rule in the author's words. */
const ruleOf = ({ text, kind, source }: Candidate): Read<Rule> => {
  const [, slug, statement = ''] = /^(?:(?:[CD]\d+|Decision|Constraint)\b\s*(?:\(([^)]+)\))?[:.\s-]*)?(.+)$/i.exec(text) ?? [];
  if (/\b(?:held-by|superseded-by|paths):/i.test(statement)) {
    return refuse(`${source} carries file or history metadata. Choose a plain standing rule.`);
  }
  const [, rule = statement, why] = /^(.+?)(?:\s+-\s+|,?\s+)\*?(?:because|since|rationale)\*?:?\s+(.+)$/i.exec(statement) ?? [];
  if (kind === 'decision' && !why) return refuse(`${source} needs a recorded reason. Choose a decision that says why.`);
  return {
    ok: true,
    value: {
      origin: source,
      section: kind === 'decision' ? 'decisions' : 'constraints',
      slug: slug ?? rule.split(/\s+/).slice(0, 5).join('-'),
      text: rule.trim(),
      because: why ?? null,
    },
  };
};

/** Refuse literal duplicates even across changed labels, case and line wrapping. */
const normalized = (text: string): string => text.toLowerCase().replaceAll(/[^\p{L}\p{N}]+/gu, ' ').trim();

const rootRules = (root: string): Set<string> =>
  new Set(root.split(/^- \*\*[A-Z]\d+ \([^)]+\)\*\*:\s*/m).slice(1).map((item) =>
    normalized(item.split(/\n(?:\s+- |## )/)[0] ?? ''),
  ));

const cell = (value: string): string => value.replaceAll('|', '\\|').replaceAll('<', '&lt;');

const draft = (concern: string, why: string | undefined, root: string, chosen: readonly Candidate[]) => {
  const scope = chosen[0]?.scope;
  const local = scope !== undefined && chosen.every((item) => item.scope === scope);
  const folder = local ? scope : `docs/plans/${concern}`;
  const link = local ? '../../keyframes.md' : '../../../keyframes.md';
  const purpose = why?.trim() ? why.trim() : `These rules apply only to ${local ? scope : concern} and belong together for the people changing it.`;
  const intent = `${purpose}\n\nThese rules extend the [root plan](${link}). Its rules still apply.`;
  const taken = rootRules(root);
  const items: Rule[] = [];
  for (const candidate of chosen) {
    const rule = ruleOf(candidate);
    if (!rule.ok) return rule;
    const words = normalized(rule.value.text);
    if (!words || taken.has(words)) return refuse(`${candidate.source} needs a distinct rule beyond the root plan.`);
    taken.add(words);
    items.push(rule.value);
  }
  const data = { name: concern, intent, items, open: [] };
  const emitted = emitKeyframes(data);
  const rows = sourceRows(data, chosen.map((item) => item.source));
  const trace = [
    `# Sources for ${cell(folder)}/keyframes.md`, '', '| Item | Source | Statement |', '| --- | --- | --- |',
    ...rows.map(({ source, ids }, index) => `| ${ids.join(', ')} | ${cell(source)} | ${cell(chosen[index]?.text ?? '')} |`),
  ];
  return emitted.ok
    ? { ok: true as const, value: { concern, folder, plan: emitted.value, sources: trace.join('\n') + '\n' } }
    : emitted;
};

/** How the person makes the part reachable. The root is theirs to edit. */
const proposal = (root: string, concern: string, folder: string): string => {
  const entry = partEntry(root, concern, folder);
  const mapped = /^## Map$/m.test(root);
  return [
    `Once the part is accepted, add this ${mapped ? 'under `## Map` in keyframes.md' : 'to keyframes.md under a new `## Map` heading'}.`,
    `Storyboard leaves the root to you. Use the next free number if ${/M\d+/.exec(entry)?.[0]} is taken by then.`,
    '',
    entry,
    mapped
      ? "Until then the root check doesn't read this part, and may warn that nothing reaches it."
      : 'Until then the root check passes whatever this part says.',
  ].join('\n');
};

/** The same selection is resolved afresh on acceptance. Both the plan and its trace must match. */
const build = async (request: Request): Promise<Read<string>> => {
  const { project, concern, from, why, accept } = request;
  if (!/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(concern)) return refuse('Use a short concern name such as data-retention.');
  const loaded = await loadSession(request);
  if (!loaded.ok) return loaded;
  const { session, store } = loaded.value;
  const root = session.phase.draft?.plan;
  if (!session.phase.accepted || !root) return refuse('Accept a root plan in this session before adding a part.');
  if (!(await store.matchesRoot(root, withoutPartEntries))) {
    return refuse('The published root plan must match the accepted plan before adding a part.');
  }
  const survey = await readRepo(project);
  if (!survey.ok) return survey;
  const picked = partSources(from, survey.value);
  if (!picked.ok) return picked;
  const first = session.entries[0];
  const confirmed = first?.kind === 'asked' ? first.confirmed ?? [] : [];
  const shared = picked.value.find((item) => confirmed.some((record) => item.source === record.source || item.text === record.text));
  if (shared) return refuse(`${shared.source} was already selected for the root. Choose a rule specific to this part.`);
  const read = draft(concern, why, root, picked.value);
  if (!read.ok) return read;
  const part = read.value;
  const staged = await store.stagePart(part, accept);
  if (!staged.ok) return staged;
  const result = await check(staged.value);
  if (result.kind === 'no-verdict') return refuse(result.problem);
  if (result.exit !== 0) return refuse(result.findings.map((item) => item.message).join('\n'));
  const next = proposal(await store.rootText(), concern, part.folder);
  if (!accept) return { ok: true, value: `Preview for ${part.folder}/keyframes.md\n\n${part.plan}\n${next}` };
  const published = await store.publishPart(part);
  return published.ok ? { ok: true, value: `${published.value}\n\n${next}` } : published;
};

export const partPlan = async (request: Request): Promise<Read<string>> => {
  try {
    return await build(request);
  } catch (error) {
    return refuse(`Could not prepare the part. ${String(error)}`);
  }
};
