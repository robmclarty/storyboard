import type { Read } from '../brief/index.js';
import { WIDTH, words, wrap } from './wrap.js';

// The keyframes emitter. The drafting model writes the Intent as prose and every other item as
// data, and this writes `keyframes.md` from them in keyframes' usual form, as its format page gives
// it, so `keyframes check` finds what's in the content and never what's in the syntax
// (D2 (draft-as-data), C11 (grammar-is-keyframes)). A Constraint or a Scenario may say what holds
// it, as a `held-by:` line of pointers, and a Map part where it lives, as a `paths:` line; either
// one marked `(new)` is planned rather than broken, which is how a draft that reads nothing of the
// project can point at what it doesn't know exists (D10 (pointers-new)).

/** The itemized sections, in keyframes' order: each one's heading, the letter of its IDs, and what an item in it is called. */
const SECTIONS = [
  { section: 'principles', heading: 'Principles', letter: 'P', noun: 'principle' },
  { section: 'map', heading: 'Map', letter: 'M', noun: 'part' },
  { section: 'constraints', heading: 'Constraints', letter: 'C', noun: 'constraint' },
  { section: 'scenarios', heading: 'Scenarios', letter: 'S', noun: 'scenario' },
  { section: 'decisions', heading: 'Decisions', letter: 'D', noun: 'decision' },
  { section: 'taste', heading: 'Taste', letter: 'T', noun: 'taste' },
  { section: 'questions', heading: 'Questions', letter: 'Q', noun: 'question' },
  { section: 'ideas', heading: 'Ideas', letter: 'I', noun: 'idea' },
] as const;

type Section = (typeof SECTIONS)[number]['section'];

/** The sections whose items may say what holds them. */
const HELD: readonly Section[] = ['constraints', 'scenarios'];

/**
 * What holds a Constraint or a Scenario: `review`, a person checking it, or a file, or text the file
 * holds exactly, such as a test's name. Only a file can be planned, since review always resolves.
 */
type Pointer =
  | { readonly kind: 'review' }
  | {
      readonly kind: 'file';
      /** Relative to the repo root, with `/` between its parts. */
      readonly path: string;
      /** What the file holds exactly, or null to point at the whole file. */
      readonly text: string | null;
      /** Whether the file, or its text, doesn't exist yet, which is written `(new)`. */
      readonly planned: boolean;
    };

/** Where a Map part lives: a file, or a directory ending in `/`, and whether it doesn't exist yet. */
type Place = { readonly path: string; readonly planned: boolean };

/** An item the drafting model wrote, as data. */
type Item = {
  readonly section: Section;
  /** Confirmed source in an existing project. Only the session's source table uses it. */
  readonly origin?: string | null | undefined;
  /** A short name for it, which the emitter makes a slug that no other item in the plan has. */
  readonly slug: string;
  readonly text: string;
  /** Why, written as its `because:` line: every Decision needs one, and any other item may have one. */
  readonly because: string | null;
  /** What holds it, written as its `held-by:` line: only a Constraint or a Scenario may have one. */
  readonly heldBy?: readonly Pointer[];
  /** Where it lives, written as its `paths:` line: only a Map part may have one. */
  readonly paths?: readonly Place[];
};

/** A slot still open at the draft, phrased as a question (D18 (open-becomes-question)). */
type Open = {
  readonly slug: string;
  readonly text: string;
  /** What the asked question it answers recommended, word for word, or null when none does (D8 (lean-from-question)). */
  readonly lean: string | null;
};

/** A draft: the project's name, its Intent as prose, the items drafted, and every slot left open. */
export type Draft = {
  readonly name: string;
  readonly intent: string;
  readonly items: readonly Item[];
  readonly open: readonly Open[];
};

/** Whether text is missing, or holds nothing but spaces. */
const blank = (text: string | null): boolean => text === null || text.trim() === '';

/** A path in its usual form: trimmed, without `.` segments or doubled slashes, and keeping a trailing `/`. */
const usualPath = (path: string): string => {
  const trimmed = path.trim();
  const segments = trimmed.split('/').filter((segment) => segment !== '' && segment !== '.');
  return segments.length === 0 ? '' : `${segments.join('/')}${trimmed.endsWith('/') ? '/' : ''}`;
};

/**
 * Why keyframes wouldn't read a path as the one written, or undefined when it would: one that names
 * nothing, is absolute, climbs out with `..` or uses a backslash is an error there, and a comma or a
 * line break splits it.
 */
const pathProblem = (path: string): string | undefined => {
  const trimmed = path.trim();
  if (usualPath(trimmed) === '') {
    return 'names nothing';
  }
  if (/[\r\n]/.test(trimmed)) {
    return 'breaks across lines';
  }
  if (trimmed.startsWith('/') || /^[A-Za-z]:/.test(trimmed)) {
    return 'is absolute';
  }
  if (trimmed.split('/').includes('..')) {
    return 'has a ".." segment';
  }
  if (trimmed.includes('\\')) {
    return 'uses "\\" where a path uses "/"';
  }
  return trimmed.includes(',') ? 'holds a comma, which would split it in two' : undefined;
};

/** Why a pointer can't be written, or undefined when it can: a file pointer names a file, and its text is one line. */
const pointerProblem = (pointer: Pointer): string | undefined => {
  if (pointer.kind === 'review') {
    return undefined;
  }
  const { path, text } = pointer;
  const problem =
    pathProblem(path) ??
    (path.includes('#') ? 'holds a "#", which would start its text' : undefined) ??
    (path.trim().endsWith('/') ? 'names a directory, where a pointer names a file' : undefined);
  if (problem !== undefined) {
    return `points at "${path.trim()}", which ${problem}`;
  }
  if (text === null) {
    return undefined;
  }
  if (blank(text)) {
    return `quotes no text in "${usualPath(path)}"`;
  }
  return /[\r\n]/.test(text) ? `quotes text in "${usualPath(path)}" that breaks across lines` : undefined;
};

/** Why a Map part's place can't be written, or undefined when it can. */
const placeProblem = ({ path }: Place): string | undefined => {
  const problem = pathProblem(path);
  return problem === undefined ? undefined : `has the path "${path.trim()}", which ${problem}`;
};

/** Why an item's `held-by:` or `paths:` can't be written, or undefined when it can. */
const subLineProblem = (item: Item): string | undefined => {
  const { heldBy, paths } = item;
  if (heldBy !== undefined && !HELD.includes(item.section)) {
    return "can't have a held-by line; only a Constraint or a Scenario can";
  }
  if (paths !== undefined && item.section !== 'map') {
    return "can't have a paths line; only a Map part can";
  }
  if (heldBy?.length === 0) {
    return 'has a held-by line with no pointers';
  }
  if (paths?.length === 0) {
    return 'has a paths line with no paths';
  }
  return heldBy?.map(pointerProblem).find((each) => each !== undefined) ?? paths?.map(placeProblem).find((each) => each !== undefined);
};

/** Why a draft can't be written, or undefined when it can. */
const problemWith = (draft: Draft): string | undefined => {
  if (blank(draft.name)) {
    return 'the draft has no name';
  }
  if (blank(draft.intent)) {
    return 'the draft has no Intent';
  }
  const empty = draft.items.find((item) => blank(item.text));
  if (empty !== undefined) {
    return `the ${empty.section} item "${empty.slug}" has no text`;
  }
  const unsaid = draft.items.find((item) => item.section === 'decisions' && blank(item.because));
  if (unsaid !== undefined) {
    return `the decision "${unsaid.slug}" doesn't say why`;
  }
  for (const item of draft.items) {
    const problem = subLineProblem(item);
    if (problem !== undefined) {
      return `the ${item.section} item "${item.slug}" ${problem}`;
    }
  }
  const open = draft.open.find((each) => blank(each.text));
  return open === undefined ? undefined : `the open question "${open.slug}" has no text`;
};

/** A name as a slug: lowercase letters and digits, accents dropped, joined by hyphens. */
const slugOf = (name: string): string =>
  name
    .normalize('NFKD')
    .replaceAll(/\p{M}/gu, '')
    .toLowerCase()
    .replaceAll(/[^a-z0-9]+/g, '-')
    .replaceAll(/^-|-$/g, '');

/** `slug`, or the first of `slug-2`, `slug-3` and on that `taken` doesn't hold. */
const unique = (slug: string, taken: ReadonlySet<string>): string => {
  let candidate = slug;
  for (let count = 2; taken.has(candidate); count += 1) {
    candidate = `${slug}-${count}`;
  }
  return candidate;
};

/** An open slot as a Question whose own text ends with what it leans to, since keyframes has no `lean` key. */
const asQuestion = ({ slug, text, lean }: Open): Item => ({
  section: 'questions',
  slug,
  text: lean === null || blank(lean) ? text : `${text.trim()} Lean: ${lean.trim()}`,
  because: null,
});

/** The Intent's paragraphs, each wrapped, with a heading's marker escaped so it stays prose. */
const intentLines = (intent: string): readonly string[] =>
  intent
    .split(/\n\s*\n/)
    .filter((paragraph) => !blank(paragraph))
    .flatMap((paragraph, index) => [...(index === 0 ? [] : ['']), ...wrap('', paragraph.trim().replace(/^#/, '\\#'), '')]);

/** `(new)` after a pointer or a path that's planned. */
const marked = (written: string, planned: boolean): string => (planned ? `${written} (new)` : written);

/** A pointer in its usual form, its text quoted with each backslash and quote in it escaped, as the format page says. */
const pointerOf = (pointer: Pointer): string => {
  if (pointer.kind === 'review') {
    return 'review';
  }
  const text = pointer.text?.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
  return marked(`file:${usualPath(pointer.path)}${text === undefined ? '' : `#"${text}"`}`, pointer.planned);
};

/**
 * A list sub-line, such as `- held-by: a, b`, wrapped at 100 columns between its entries and never
 * inside one, since keyframes reads each line's entries apart. A line that wraps ends on its comma,
 * and an entry too long for the width gets a line of its own.
 */
const listLines = (lead: string, entries: readonly string[]): readonly string[] => {
  const lines: string[] = [];
  let line = '';
  entries.forEach((entry, index) => {
    const written = index === entries.length - 1 ? entry : `${entry},`;
    if (line === '') {
      line = `${lead}${written}`;
    } else if (line.length + 1 + written.length > WIDTH) {
      lines.push(line);
      line = `    ${written}`;
    } else {
      line = `${line} ${written}`;
    }
  });
  return [...lines, line];
};

/** An item's lines: its ID, slug and text, wrapped, then its `because:`, `held-by:` and `paths:` lines if it has them. */
const itemLines = (id: string, slug: string, { text, because, heldBy, paths }: Item): readonly string[] => [
  ...wrap(`- **${id} (${slug})**: `, text, '  '),
  ...(because === null || blank(because) ? [] : wrap('  - because: ', because, '    ')),
  ...(heldBy === undefined ? [] : listLines('  - held-by: ', heldBy.map(pointerOf))),
  ...(paths === undefined ? [] : listLines('  - paths: ', paths.map(({ path, planned }) => marked(usualPath(path), planned)))),
];

/**
 * Each section that has an item, in keyframes' order, with the ID and the slug every item in it is
 * written under: IDs count from 1 in each section, every slug is unique in the plan, and the open
 * slots come last among the Questions.
 */
const named = (draft: Draft) => {
  const taken = new Set<string>();
  return SECTIONS.flatMap(({ section, heading, letter, noun }) => {
    const items = [...draft.items.filter((item) => item.section === section), ...(section === 'questions' ? draft.open.map(asQuestion) : [])];
    const written = items.map((item, index) => {
      const slug = unique(slugOf(item.slug) || noun, taken);
      taken.add(slug);
      return { id: `${letter}${index + 1}`, slug, item };
    });
    return written.length === 0 ? [] : [{ section, heading, items: written }];
  });
};

/**
 * Writes a draft as `keyframes.md`: its name, its Intent, then each section that has an item, in
 * keyframes' order. IDs count from 1 in each section, every slug is lowercase words joined by
 * hyphens and unique in the plan, and the open slots come last among the Questions. A draft with
 * no name or Intent, an item with no text, or a Decision that doesn't say why is refused, and so is
 * a `held-by:` on anything but a Constraint or a Scenario, a `paths:` on anything but a Map part,
 * either one empty, and a path keyframes wouldn't read as one: absolute, with a `..`, and the like.
 */
export const emitKeyframes = (draft: Draft): Read<string> => {
  const problem = problemWith(draft);
  if (problem !== undefined) {
    return { ok: false, problem };
  }
  const sections = named(draft).flatMap(({ heading, items }) => ['', `## ${heading}`, '', ...items.flatMap(({ id, slug, item }) => itemLines(id, slug, item))]);
  const lines = [`# ${words(draft.name).join(' ')}`, '', '## Intent', '', ...intentLines(draft.intent), ...sections];
  return { ok: true, value: `${lines.join('\n')}\n` };
};

/**
 * The Constraints of a draft that nothing holds, each as the ID and slug `emitKeyframes` writes it
 * under, such as `C1 (one-writer)`: those with no `held-by:` line. One held by review counts as held.
 */
export const unheldConstraints = (draft: Draft): readonly string[] =>
  named(draft)
    .filter(({ section }) => section === 'constraints')
    .flatMap(({ items }) => items.filter(({ item }) => item.heldBy === undefined).map(({ id, slug }) => `${id} (${slug})`));

/** Use the actual IDs and unique slugs after emission. Keep unused selections visible too. */
export const sourceRows = (draft: Draft, selected: readonly string[]) => {
  const items = named(draft).flatMap((section) => section.items);
  return selected.map((source) => ({
    source,
    ids: items.filter(({ item }) => item.origin === source).map(({ id, slug }) => `${id} (${slug})`),
  }));
};

/** The words of a part's Map entry, by which `withoutPartEntries` knows one a person has added. */
const PART_ENTRY = /^- \*\*M\d+ \([a-z0-9-]+\)\*\*: The [a-z0-9-]+ rules, in their own plan\.\n {2}- paths: \S+\/\n/gm;

/**
 * The Map entry that lets `keyframes check`, run at the root, reach a part's plan in `folder`. It's
 * proposed to the person, since storyboard never edits the root itself.
 */
export const partEntry = (root: string, concern: string, folder: string): string => {
  const ids = [...root.matchAll(/^- \*\*M(\d+) /gm)].map(([, id]) => Number(id));
  const slugs = new Set([...root.matchAll(/^- \*\*[A-Z]\d+ \(([^)]+)\)/gm)].map(([, slug = '']) => slug));
  return `- **M${Math.max(0, ...ids) + 1} (${unique(concern, slugs)})**: The ${concern} rules, in their own plan.\n  - paths: ${folder}/\n`;
};

/**
 * The root without the part entries a person has added, so it can still be compared with the
 * accepted plan. A `## Map` heading left with nothing under it goes too, and so do extra blank lines.
 */
export const withoutPartEntries = (root: string): string =>
  `${root}\n`
    .replaceAll(PART_ENTRY, '')
    .replace(/^## Map\n\s*(?=^## |(?![\s\S]))/m, '')
    .replaceAll(/\n{2,}/g, '\n\n')
    .trimEnd();
