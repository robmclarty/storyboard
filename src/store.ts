import { appendFile, lstat, mkdir, readFile, stat, writeFile } from 'node:fs/promises';
import { join } from 'node:path';

import { readLog, renderBrief, writeEntry, type Brief, type Entry, type Read } from './brief/index.js';

// The store, the only module that writes files. During an interview it writes only inside the
// session's folder, `.storyboard/<slug>/` in the project: the answers log, `brief.md` and the
// staged draft. Only an acceptance can publish a plan, a part or a spec outside the
// session. None may replace an existing file (C4 (write-on-accept)).

/** The plan's file name, staged and accepted alike. */
const PLAN = 'keyframes.md';

/** Additional session records. Only feedback is a log, the others are current snapshots. */
type RecordName = 'behavior.json' | 'sources.md' | 'feedback.jsonl' | 'pending.json' | 'spec.md';

type Part = { readonly concern: string; readonly folder: string; readonly plan: string; readonly sources: string };

/** A session's files on disk. Every call writes only the paths it names, and creates the folder it needs. */
export type Store = {
  /** Reads one session record, or the empty string before its first write. */
  readonly read: (name: RecordName) => Promise<Read<string>>;
  /** Appends feedback or replaces the current snapshot, preserving the caller's text exactly. */
  readonly save: (name: RecordName, text: string) => Promise<Read<void>>;
  /** The answers log's entries, in order, or none before the session's first write. It writes nothing. */
  readonly load: () => Promise<Read<readonly Entry[]>>;
  /**
   * Whether the log still holds exactly `count` entries. A turn can wait minutes on a model, and
   * another client may have moved the session on by then, so whatever writes from a loaded session
   * asks this first. It writes nothing.
   */
  readonly holds: (count: number) => Promise<boolean>;
  /** Adds one entry to the end of the log, leaving every line before it as it was (D11 (log-is-truth)). */
  readonly append: (entry: Entry) => Promise<Read<void>>;
  /** Writes `brief.md`, rendered from the brief, over the one before. */
  readonly render: (brief: Brief) => Promise<Read<void>>;
  /**
   * Writes a draft to `draft/keyframes.md`, over the one before, and gives the folder it's in for
   * `keyframes check`, which reads a folder (D3 (staged-draft)).
   */
  readonly stage: (text: string) => Promise<Read<string>>;
  /** The folder a draft is staged in, as `stage` gives it, so a later call can check what's there. It writes nothing. */
  readonly staged: string;
  /**
   * The staged draft whole, where an accept would write it, and whether something is already there,
   * checking it against the reviewed text when available, as `accept` does. It writes nothing.
   */
  readonly preview: (expected?: string) => Promise<Read<{ readonly text: string; readonly path: string; readonly exists: boolean }>>;
  /** Copies the staged draft to the project's `keyframes.md`, checking it against the reviewed bytes when available. */
  readonly accept: (expected?: string) => Promise<Read<string>>;
  /** Check that a follow-up is still based on the published root. */
  readonly matchesRoot: (expected: string) => Promise<boolean>;
  /**
   * Whether the project's `keyframes.md` is still exactly `expected`, has changed, or isn't there.
   * Anything but a plain file, such as a link, has changed. It writes nothing.
   */
  readonly published: (expected: string) => Promise<'same' | 'changed' | 'missing'>;
  /** Publishes a reviewed spec, refusing to overwrite one. */
  readonly publishSpec: (text: string) => Promise<Read<string>>;
  /** Stage a part and its source table, or confirm the current pair matches a previous preview. */
  readonly stagePart: (part: Part, accept: boolean) => Promise<Read<string>>;
  /** Publish a reviewed part without following links or overwriting an existing plan. */
  readonly publishPart: (part: Part) => Promise<Read<string>>;
};

const DONE: Read<void> = { ok: true, value: undefined };

/** What the person hears when the staged file isn't the text their review ended with. */
const CHANGED = 'The staged keyframes.md changed after review. Say what to change to review a fresh draft.';

/** A slug is one plain name, so its folder can only be inside `.storyboard/`. */
const SLUG = /^(?!\.{1,2}$)[^/\\\0]+$/;

/** The code a failed file call gives, such as `ENOENT`. */
const codeOf = (error: unknown): unknown => (error instanceof Error && 'code' in error ? error.code : undefined);

/** Runs a file call, giving `missing` when there's nothing at the path it reads. */
const unlessMissing = async <T, U>(call: () => Promise<T>, missing: U): Promise<T | U> => {
  try {
    return await call();
  } catch (error) {
    if (codeOf(error) === 'ENOENT') {
      return missing;
    }
    throw error;
  }
};

/** Create each permitted directory separately. A symlink is never a directory here. */
const descend = async (root: string, names: readonly string[], create: boolean): Promise<string> => {
  const [head, ...rest] = names;
  if (head === undefined) return root;
  if (!SLUG.test(head)) throw new Error('A plan folder must stay inside the project.');
  const path = join(root, head);
  const found = await unlessMissing(() => lstat(path), undefined);
  if (!found && create) await mkdir(path);
  else if (!found?.isDirectory()) throw new Error(`Expected a directory without links at ${path}`);
  return descend(path, rest, create);
};

/** Keep the local plan and its evidence together. An accept never refreshes the preview. */
const stagePart = async (project: string, slug: string, part: Part, accept: boolean): Promise<Read<string>> => {
  const target = join(project, part.folder, PLAN);
  if (await unlessMissing(() => lstat(target), undefined)) {
    return { ok: false, problem: `A plan already exists at ${target}.` };
  }
  const dir = await descend(project, ['.storyboard', slug, 'parts', part.concern], true);
  const files = [[PLAN, part.plan], ['sources.md', part.sources]] as const;
  const snapshots = await Promise.all(files.map(async ([name, text]) => {
    const path = join(dir, name);
    const found = await unlessMissing(() => lstat(path), undefined);
    if (found && (!found.isFile() || found.nlink !== 1)) throw new Error(`Expected a file without links at ${path}`);
    if (accept) return found !== undefined && (await readFile(path, 'utf8')) === text;
    await writeFile(path, text);
    return true;
  }));
  return snapshots.every(Boolean)
    ? { ok: true, value: dir }
    : { ok: false, problem: 'Preview this part with the same sources, scope and purpose before accepting it.' };
};

/**
 * Opens the store for the session `slug` in the project folder `project`. Opening writes nothing,
 * and a slug that isn't one plain name is refused, since its folder could land outside the session's.
 */
export const openStore = (project: string, slug: string): Read<Store> => {
  if (!SLUG.test(slug)) {
    return { ok: false, problem: `the slug ${JSON.stringify(slug)} can't name a session: it must be one name, with no slashes` };
  }
  const dir = join(project, '.storyboard', slug);
  const log = join(dir, 'answers.jsonl');
  const draft = join(dir, 'draft');

  /** Creates the session's folder, refusing when the project's isn't there, so nothing else is created. */
  const create = async (): Promise<Read<void>> => {
    const found = await unlessMissing(() => stat(project), undefined);
    if (found?.isDirectory() !== true) {
      return { ok: false, problem: `the project folder ${project} isn't there` };
    }
    await mkdir(dir, { recursive: true });
    return DONE;
  };

  return {
    ok: true,
    value: {
      read: async (name) => ({ ok: true, value: await unlessMissing(() => readFile(join(dir, name), 'utf8'), '') }),
      save: async (name, text) => {
        const created = await create();
        if (created.ok) {
          await writeFile(join(dir, name), text, { flag: name === 'feedback.jsonl' ? 'a' : 'w' });
        }
        return created;
      },
      load: async () => {
        const text = await unlessMissing(() => readFile(log, 'utf8'), '');
        return readLog(text);
      },
      holds: async (count) => {
        const read = readLog(await unlessMissing(() => readFile(log, 'utf8'), ''));
        return read.ok && read.value.length === count;
      },
      append: async (entry) => {
        const line = writeEntry(entry);
        if (!line.ok) {
          return line;
        }
        const created = await create();
        if (created.ok) {
          await appendFile(log, line.value);
        }
        return created;
      },
      render: async (brief) => {
        const created = await create();
        if (created.ok) {
          await writeFile(join(dir, 'brief.md'), renderBrief(brief));
        }
        return created;
      },
      stage: async (text) => {
        const created = await create();
        if (!created.ok) {
          return created;
        }
        await mkdir(draft, { recursive: true });
        await writeFile(join(draft, PLAN), text);
        return { ok: true, value: draft };
      },
      staged: draft,
      preview: async (expected) => {
        const text = await unlessMissing(() => readFile(join(draft, PLAN), 'utf8'), undefined);
        if (text === undefined) {
          return { ok: false, problem: 'no draft is staged to preview' };
        }
        if (expected !== undefined && text !== expected) {
          return { ok: false, problem: CHANGED };
        }
        const path = join(project, PLAN);
        const there = await unlessMissing(() => lstat(path), undefined);
        return { ok: true, value: { text, path, exists: there !== undefined } };
      },
      matchesRoot: (expected) => unlessMissing(async () => {
        const path = join(project, PLAN);
        return (await lstat(path)).isFile() && (await readFile(path)).equals(Buffer.from(expected));
      }, false),
      published: async (expected) => {
        const path = join(project, PLAN);
        const found = await unlessMissing(() => lstat(path), undefined);
        if (found === undefined) return 'missing';
        if (!found.isFile()) return 'changed';
        const bytes = await unlessMissing(() => readFile(path), undefined);
        if (bytes === undefined) return 'missing';
        return bytes.equals(Buffer.from(expected)) ? 'same' : 'changed';
      },
      stagePart: (part, accept) => stagePart(project, slug, part, accept),
      publishPart: async ({ concern, folder, plan }) => {
        const shared = folder === `docs/plans/${concern}`;
        if (!shared && !/^(?:src|lib|apps|packages|services)\/[^/]+$/.test(folder)) {
          return { ok: false, problem: 'A part needs an existing source folder or a named concern.' };
        }
        const destination = await descend(project, folder.split('/'), shared);
        const target = join(destination, PLAN);
        try {
          await writeFile(target, plan, { flag: 'wx' });
          return { ok: true, value: target };
        } catch (error) {
          if (codeOf(error) === 'EEXIST') return { ok: false, problem: `A plan already exists at ${target}.` };
          throw error;
        }
      },
      publishSpec: async (text) => {
        const target = join(project, 'spec.md');
        try {
          await writeFile(target, text, { flag: 'wx' });
          return { ok: true, value: target };
        } catch (error) {
          if (codeOf(error) === 'EEXIST') {
            return { ok: false, problem: `there's already a spec.md at ${target}, and publishing never writes over one` };
          }
          if (codeOf(error) === 'ENOENT') {
            return { ok: false, problem: `the project folder ${project} isn't there` };
          }
          throw error;
        }
      },
      accept: async (expected) => {
        const target = join(project, PLAN);
        try {
          const bytes = await readFile(join(draft, PLAN));
          if (expected !== undefined && !bytes.equals(Buffer.from(expected))) {
            return { ok: false, problem: CHANGED };
          }
          await writeFile(target, bytes, { flag: 'wx' });
        } catch (error) {
          if (codeOf(error) === 'EEXIST') {
            return { ok: false, problem: `there's already a keyframes.md at ${target}, and accepting never writes over one` };
          }
          if (codeOf(error) === 'ENOENT') {
            return { ok: false, problem: 'no draft is staged to accept' };
          }
          throw error;
        }
        return { ok: true, value: target };
      },
    },
  };
};

/** Pending answers are keyed to one exact round and never update the brief until submitted. */
export const savedRound = async (store: Store, ids: readonly string[]): Promise<Read<Readonly<Record<string, string>>>> => {
  const read = await store.read('pending.json');
  if (!read.ok || !read.value) return read.ok ? { ok: true, value: {} } : read;
  const error = { ok: false as const, problem: 'Could not read pending.json. Check your saved answers before continuing.' };
  let raw: unknown;
  try {
    raw = JSON.parse(read.value);
  } catch {
    return error;
  }
  if (typeof raw !== 'object' || !raw || Array.isArray(raw)) return error;
  const saved: Record<string, string> = {};
  for (const [index, [id, text]] of Object.entries(raw).entries()) {
    if (ids[index] !== id) return { ok: true, value: {} };
    if (typeof text !== 'string' || !text.trim()) return error;
    saved[id] = text;
  }
  return { ok: true, value: saved };
};
