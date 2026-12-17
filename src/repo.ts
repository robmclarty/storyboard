import { readFile, readdir, lstat } from 'node:fs/promises';
import { join } from 'node:path';

import type { Read } from './brief/index.js';
import { place, type Survey } from './place.js';

// A local, read-only first pass. Visit conventional source and documentation folders only.
// Pointers in prose are compared to this inventory, never used to open arbitrary files.
const ROOTS = /^(?:src|lib|packages|apps|services|docs|decisions|adr|rules|tests?)$/;
const SKIP = /^(?:node_modules|vendor|build|dist|coverage|target|fixtures|generated)$/;
const FILES = /^(?:readme|agents|claude|keyframes|architecture|spec|decisions|design|constraints)\.md$/i;
const DOCS = /(?:^|\/)(?:docs|adr|decisions)\//;
const TEST = /\.(?:test|spec)\.[cm]?[jt]sx?$/;
const RULE = /^rules\/.*\.ya?ml$/;
const LIMIT = 128;
const BYTES = 256 * 1024;

const priority = (path: string): number => {
  if (path === 'keyframes.md' || path === 'package.json') return 0;
  if (/decisions|\/adr\//i.test(path)) return 1;
  if (/\.md$/i.test(path)) return 2;
  return RULE.test(path) ? 3 : 4;
};

const selected = (path: string, name: string): boolean =>
  path === 'package.json' || FILES.test(name) || (DOCS.test(path) && name.endsWith('.md')) || TEST.test(name) || RULE.test(path);

/** Deterministic breadth-first inventory. A partial listing cannot prove that a file is absent. */
const survey = async (project: string): Promise<Survey> => {
  const pending = [''];
  const paths = new Set<string>();
  const folders = new Set<string>();
  const complete = new Set<string>();
  const selectedPaths: string[] = [];
  const notes: string[] = [];
  for (const folder of pending) {
    // Visits append to pending in a stable order, stopping at the directory budget.
    // oxlint-disable-next-line no-await-in-loop
    const entries = await readdir(join(project, folder), { withFileTypes: true });
    if (entries.length > 512) {
      notes.push(`Only the first 512 entries under ${folder || 'the root'} were considered.`);
    } else {
      complete.add(folder);
    }
    for (const entry of entries.toSorted((a, b) => a.name < b.name ? -1 : Number(a.name > b.name)).slice(0, 512)) {
      const name = entry.name;
      if (name.startsWith('.') || /\p{Cc}/u.test(name)) continue;
      const path = folder === '' ? name : `${folder}/${name}`;
      paths.add(path);
      if (SKIP.test(name) || path === 'docs/research') continue;
      if (entry.isDirectory()) folders.add(path);
      if (entry.isDirectory() && (folder !== '' || ROOTS.test(name)) && pending.length < LIMIT && path.split('/').length <= 4) {
        pending.push(path);
      }
      if (entry.isFile() && selected(path, name)) selectedPaths.push(path);
    }
  }
  if (pending.length === LIMIT || selectedPaths.length > LIMIT) notes.push(`Survey limited to ${LIMIT} directories and ${LIMIT} files.`);
  const files = new Map<string, string>();
  const selectedFiles = selectedPaths.toSorted((a, b) => priority(a) - priority(b)).slice(0, LIMIT);
  const inputs = await Promise.all(selectedFiles.map(async (path) => {
    const file = join(project, path);
    const info = await lstat(file);
    const text = info.isFile() && info.size <= BYTES ? await readFile(file, 'utf8') : null;
    return { path, text };
  }));
  for (const { path, text } of inputs) {
    if (text !== null) {
      files.set(path, text);
    } else {
      notes.push(`Skipped ${path} (changed or over 256 KiB).`);
    }
  }
  return place({ files, paths, folders, complete, notes });
};

/** Survey a project for a local review or the opening questions of an existing-project interview. */
export const readRepo = async (project: string): Promise<Read<Survey>> => {
  try {
    return { ok: true, value: await survey(project) };
  } catch (error) {
    return { ok: false, problem: `Couldn't inspect ${project}. ${String(error)}` };
  }
};
