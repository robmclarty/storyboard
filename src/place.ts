import type { Question, Read } from './brief/index.js';

// Existing projects. A candidate is evidence to discuss. It never becomes an answer or a
// decision on its own. The interview gets at most one example per question. The table is local.
type Inventory = {
  readonly paths: ReadonlySet<string>;
  readonly folders: ReadonlySet<string>;
  /** Folders whose listing was complete. An unvisited folder cannot disprove a pointer. */
  readonly complete: ReadonlySet<string>;
  readonly files: ReadonlyMap<string, string>;
  readonly notes: readonly string[];
};

type Evidence = { readonly text: string; readonly source: string };
type Kind = 'decision' | 'constraint' | 'scenario';
type Claim = Evidence & {
  readonly kind: Kind;
  readonly hasWhy: boolean;
  readonly scope: string | undefined;
  readonly conflict: string | undefined;
};

type Candidate = Claim & {
  readonly placement: 'core' | 'part' | 'log' | 'omitted';
  readonly reason: string;
};

export type Survey = {
  readonly components: readonly string[];
  readonly items: readonly Candidate[];
  readonly checks: readonly Evidence[];
  readonly notes: readonly string[];
};

/** Keep quotations short and strip terminal control characters. */
const quote = (text: string, limit = 220): string => {
  const clean = text.replaceAll(/[\p{Cc}\s]+/gu, ' ').trim();
  return clean.length <= limit ? clean : `${clean.slice(0, limit - 1).trimEnd()}…`;
};

const partsOf = ({ paths, folders }: Inventory): readonly string[] => {
  const modules = [...paths].filter((path) => /^(?:packages|apps|services|src|lib)\/[^/]+$/.test(path) && !/(?:__tests__|\.md|\.json|\.test\.\w+)$/.test(path));
  const parts = modules.filter((path) => folders.has(path));
  return (parts.length > 0 ? parts : modules.filter((path) => /\.[a-z]+$/i.test(path))).slice(0, 7);
};

/** Evidence from package.json without exporting the contents of scripts or dependency URLs. */
const manifest = (text: string | undefined): { checks: Evidence[]; runtime: boolean } => {
  const empty = { checks: [], runtime: false };
  if (text === undefined) return empty;
  try {
    const data: unknown = JSON.parse(text);
    if (typeof data !== 'object' || data === null) return empty;
    const deps = 'dependencies' in data ? data.dependencies : null;
    const scripts = 'scripts' in data ? data.scripts : null;
    const names = typeof scripts === 'object' && scripts !== null ? Object.keys(scripts) : [];
    return {
      checks: names.filter((name) => /^(?:check|lint|test|typecheck)$/.test(name)).map((name) => ({ text: name, source: `package.json#scripts.${name}` })),
      runtime: typeof deps === 'object' && deps !== null && Object.keys(deps).length > 0,
    };
  } catch {
    return empty;
  }
};

/** A literal absent file is evidence. A planned path, a glob, or a partial listing is not. */
const missing = (inventory: Inventory, text: string): string | undefined => {
  for (const [, path = '', planned] of text.matchAll(/\bfile:([\w./-]+)(?:#"(?:[^"\\]|\\.)*")?(\s+\(new\))?(?=\s|,|$)/g)) {
    if (planned !== undefined || path.startsWith('/') || path.split('/').some((part) => part.startsWith('.'))) continue;
    let parent = '';
    for (const name of path.split('/')) {
      const at = parent === '' ? name : `${parent}/${name}`;
      if (inventory.complete.has(parent) && !inventory.paths.has(at)) return `${path} is missing`;
      parent = at;
    }
  }
  return undefined;
};

const kindOf = (text: string): Kind | undefined => {
  if (/^(?:D\d+\b|Decision:|ADR[- ]?\d+\b)/i.test(text)) return 'decision';
  if (/^(?:C\d+\b|Constraint:|Must\b|Never\b)/i.test(text)) return 'constraint';
  if (/^(?:S\d+\b|Scenario:)/i.test(text)) return 'scenario';
  return undefined;
};

/** In a folder of individual decision records the title and status often stand alone. */
const recordTitle = (path: string, body: string, scope: Claim['scope']): Claim | undefined => {
  if (!/(?:^|\/)(?:adr|decisions)\/(?!readme\.md$)[^/]+\.md$/i.test(path)) return undefined;
  const heading = /^#\s+([^\r\n]+)/m.exec(body);
  if (!heading) return undefined;
  const title = heading[1] ?? '';
  const status = /^(?:#+\s*)?(?:\*\*)?Status\b[:*\s]+([\w-]+)/im.exec(body)?.[1];
  return {
    source: `${path}:${body.slice(0, heading.index).split('\n').length}`,
    text: quote(status === undefined ? title : `[${status}] ${title}`),
    kind: 'decision',
    hasWhy: /\b(?:because|rationale)\b/i.test(body),
    scope,
    conflict: undefined,
  };
};

/** Explicit items, or bullets in a named section. Skip fenced examples and collect wrapped lines. */
const claimsIn = (inventory: Inventory, path: string, body: string, runtime: boolean): readonly Claim[] => {
  const lines = body.split(/\r?\n/);
  const claims: Claim[] = [];
  const scope = /^(?:packages|services|apps|src|lib)\/[^/]+(?=\/)/.exec(path)?.[0];
  const record = recordTitle(path, body, scope);
  if (record) claims.push(record);
  let section: Kind | undefined;
  let fenced = false;
  for (let index = 0; index < lines.length; index += 1) {
    const raw = lines[index] ?? '';
    if (/^\s*(?:```|~~~)/.test(raw)) fenced = !fenced;
    if (fenced) continue;
    const line = raw.replace(/^(?:#{1,6}|[-*+] |\d+\. )\s*/, '').replace(/^<a [^>]+><\/a>/, '').replaceAll('**', '');
    if (raw.startsWith('#')) section = kindOf(`${line.replace(/s$/, '')}:`);
    const kind = kindOf(line) ?? (/^(?:[-*+]|\d+\.) /.test(raw) ? section : undefined);
    if (kind === undefined) continue;
    const source = `${path}:${index + 1}`;
    if (source === record?.source) continue;
    let full = line;
    while (/^\s+\S/.test(lines[index + 1] ?? '')) {
      index += 1;
      full += ` ${lines[index]?.trim()}`;
    }
    const conflict = scope === undefined && runtime && /\b(?:no|zero) runtime dependencies\b/i.test(full)
      ? 'package.json declares runtime dependencies'
      : missing(inventory, full);
    claims.push({ source, kind, text: quote(full), scope, hasWhy: /\b(?:because|since|rationale)\b/i.test(full), conflict });
    if (claims.length >= 256) break;
  }
  return claims;
};

const historical = (text: string): boolean =>
  /\b(?:superseded|withdrawn|retired)\b|(?:^|\[|: )rejected\b/i.test(text);

const pending = (text: string): boolean => /^\[(?:proposed|draft|pending)\]/i.test(text);

const placement = (claim: Claim, scopes: ReadonlyMap<string, number>): Candidate => {
  if (historical(claim.text)) return { ...claim, placement: 'log', reason: 'Marked as history' };
  if (pending(claim.text)) return { ...claim, placement: 'log', reason: 'Awaiting a decision' };
  if (claim.conflict !== undefined) return { ...claim, placement: 'omitted', reason: claim.conflict };
  if (claim.scope !== undefined && (scopes.get(claim.scope) ?? 0) >= 3) {
    return { ...claim, placement: 'part', reason: `Local to ${claim.scope}, which has at least three rules` };
  }
  return { ...claim, placement: 'core', reason: claim.scope === undefined ? 'Project document' : `Keep the few rules for ${claim.scope} together at the root` };
};

/** A small sample of named tests and rule ids. Names alone cannot establish which claim they hold. */
const checksIn = (path: string, body: string): readonly Evidence[] =>
  body.split(/\r?\n/).flatMap((line, index) => {
    const pattern = path.startsWith('rules/') ? /^id:\s+(.+)/ : /^\s*(?:it|test)\(\s*['"](.+?)['"]\s*,/;
    const name = pattern.exec(line)?.[1];
    return name === undefined ? [] : [{ text: quote(name), source: `${path}:${index + 1}` }];
  }).slice(0, 2);

/** Propose placement, retaining even stale items for review. */
export const place = (inventory: Inventory): Survey => {
  const { files } = inventory;
  const notes = [...inventory.notes];
  const { checks, runtime } = manifest(files.get('package.json'));
  const claims: Claim[] = [];
  const counts = new Map<string, number>();
  for (const [path, body] of files) {
    if (/\.md$/i.test(path)) {
      if (claims.length < 256) claims.push(...claimsIn(inventory, path, body, runtime).slice(0, 256 - claims.length));
    } else if (path !== 'package.json' && checks.length < 12) {
      checks.push(...checksIn(path, body));
    }
  }
  if (claims.length >= 256) notes.push('Stopped at 256 candidate items.');
  for (const claim of claims) {
    if (claim.scope !== undefined && claim.kind !== 'scenario' && claim.conflict === undefined && !historical(claim.text) && !pending(claim.text)) {
      counts.set(claim.scope, (counts.get(claim.scope) ?? 0) + 1);
    }
  }
  return { components: partsOf(inventory), items: claims.map((claim) => placement(claim, counts)), checks: checks.slice(0, 12), notes };
};

const cell = (text: string): string => text.replaceAll('|', '\\|').replaceAll('<', '&lt;');

const labelOf = (item: Candidate): string => /^[CDS]\d+\b/i.exec(item.text)?.[0].toUpperCase() ?? '';

/** The path and line are unambiguous. A short label also works if it identifies a single source. */
const selected = (from: readonly string[], survey: Survey, part: boolean): Read<readonly Candidate[]> => {
  const items = survey.items.filter((item) => !/(?:^|\/)keyframes\.md:\d+$/i.test(item.source));
  const picks: Candidate[] = [];
  for (const id of from) {
    const matches = items.filter((item) => id !== '' && (item.source === id || labelOf(item) === id.toUpperCase()));
    const [pick] = matches;
    if (matches.length !== 1 || pick === undefined) {
      return { ok: false, problem: `"${id}" needs a unique source. Use the path:line shown by storyboard inspect.` };
    }
    if (pick.placement === 'omitted' || pick.placement === 'log' || (!part && pick.placement !== 'core') || (part && pick.kind === 'scenario')) {
      return { ok: false, problem: `${id} is a ${pick.placement} ${pick.kind}. Select a standing ${part ? 'rule' : 'core item'}.` };
    }
    if (pick.text.endsWith('…') || picks.includes(pick)) {
      return { ok: false, problem: `Select each source once and in full. ${id} is repeated or shortened.` };
    }
    picks.push(pick);
  }
  return { ok: true, value: picks };
};

/** Only these explicitly chosen statements can be supplied to the root interview. */
export const confirmedSources = (from: readonly string[], survey: Survey): Read<readonly Evidence[]> => {
  const picks = selected(from, survey, false);
  return picks.ok ? { ok: true, value: picks.value.map(({ text, source }) => ({ text, source })) } : picks;
};

/** A scoped plan earns its place only with at least three rules of its own. */
export const partSources = (from: readonly string[], survey: Survey): Read<readonly Candidate[]> =>
  from.length < 3 ? { ok: false, problem: 'A part needs at least three standing rules. Use --from once per source.' } : selected(from, survey, true);

const summary = (items: readonly Candidate[]): string => {
  const count = (kind: Kind): number => items.filter((item) => item.kind === kind).length;
  const omitted = items.filter((item) => item.placement === 'omitted').length;
  return `Decisions · ${count('decision')}   Constraints · ${count('constraint')}   Scenarios · ${count('scenario')}   Set aside · ${omitted}`;
};

/** The full local table, including the reasons for omissions. */
export const renderSurvey = ({ components, items, checks, notes }: Survey): string => [
  '# Existing project',
  '',
  summary(items),
  '',
  'These are candidates for review. Only answers you confirm can enter the plan.',
  '',
  ...(components.length === 0 ? [] : [`Possible parts include ${components.map(cell).join(', ')}.`, '']),
  ...(items.length === 0 ? ['No explicit decisions, constraints or scenarios found.'] : [
    'Use --from with the source path and line, or a unique label such as D1.',
    '',
    '| Source | Label | Kind | Excerpt | Proposed placement | Why |',
    '| --- | --- | --- | --- | --- | --- |',
    ...items.map((item) => `| ${cell(item.source)} | ${labelOf(item)} | ${item.kind} | ${cell(item.text)} | ${item.placement} | ${cell(item.reason)} |`),
  ]),
  ...(checks.length === 0 ? [] : ['', '## Possible checks', '', ...checks.map(({ text, source }) => `- ${cell(text)} (${cell(source)})`)]),
  ...(notes.length === 0 ? [] : ['', ...notes.map(cell)]),
  '',
].join('\n');

/** Adapt intake without adding another round. Raise a discrepancy before asking for a missing rationale. */
export const existingQuestions = ({ items, components }: Survey, intake: readonly Question[]): readonly Question[] => {
  const conflict = items.find((item) => item.placement === 'omitted');
  const active = items.filter((item) => item.placement === 'core' || item.placement === 'part');
  const decision = active.find((item) => item.kind === 'decision' && !item.hasWhy);
  const limit = active.find((item) => item.kind === 'constraint');
  const focus = conflict ?? decision ?? limit;
  const parts = components.slice(0, 3).join(', ');
  return intake.map((question) => {
    if (question.id === 'intake-1') {
      const context = parts === '' ? '' : `I found ${quote(parts, 100)}. `;
      const counts = items.length === 0 ? '' : `${summary(items)}\n`;
      return { ...question, text: `${counts}${context}Who relies on this project and what problem should it solve for them?` };
    }
    if (question.id !== 'intake-3' || focus === undefined) return question;
    const evidence = `“${quote(focus.text, 130)}” (${focus.source})`;
    const text = conflict !== undefined
      ? `${evidence} is set aside because ${conflict.reason}. What should hold today, and why?`
      : `${evidence} What, if anything, still needs to hold here, and why?`;
    return { ...question, text };
  });
};
