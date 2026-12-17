import { mkdir, mkdtemp, readdir, rm, symlink, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterEach, beforeEach, describe, expect, test } from 'vitest';

import { readRepo } from '../repo.js';

let project = '';

beforeEach(async () => {
  project = await mkdtemp(join(tmpdir(), 'storyboard-project-'));
});

afterEach(async () => {
  await rm(project, { recursive: true, force: true });
});

describe('an existing project', () => {
  test('surveys explicit claims, source folders and a sample of possible checks without writing', async () => {
    await mkdir(join(project, 'docs'));
    await mkdir(join(project, 'src', 'notes'), { recursive: true });
    await mkdir(join(project, 'test'));
    await mkdir(join(project, 'rules'));
    await writeFile(join(project, 'docs', 'decisions.md'), '- **D1 (storage)**: Use SQLite.\n  - because: one file.\n');
    await writeFile(join(project, 'src', 'notes', 'README.md'), '## Constraints\n\n- Keep a backup.\n');
    await writeFile(join(project, 'test', 'notes.test.ts'), "test('a note survives a restart', () => {});");
    await writeFile(join(project, 'rules', 'notes.yml'), 'id: keep-notes');
    await writeFile(join(project, 'package.json'), JSON.stringify({ scripts: { check: 'never execute or print' } }));
    const before = await readdir(project, { recursive: true });
    const result = await readRepo(project);
    expect(result).toMatchObject({
      ok: true,
      value: {
        components: ['src/notes'],
        items: [
          { kind: 'decision', hasWhy: true, source: 'docs/decisions.md:1', placement: 'core' },
          { kind: 'constraint', source: 'src/notes/README.md:3', placement: 'core' },
        ],
        checks: [
          { text: 'check', source: 'package.json#scripts.check' },
          { text: 'keep-notes', source: 'rules/notes.yml:1' },
          { text: 'a note survives a restart', source: 'test/notes.test.ts:1' },
        ],
      },
    });
    expect(await readdir(project, { recursive: true })).toEqual(before);
    expect(JSON.stringify(result)).not.toContain('never execute');
  });

  test('skips links, large files, hidden folders, dependencies, and unrelated text', async () => {
    await mkdir(join(project, '.private'));
    await mkdir(join(project, 'src', 'node_modules'), { recursive: true });
    await writeFile(join(project, '.private', 'decisions.md'), '- D1: Hidden');
    await writeFile(join(project, 'src', 'node_modules', 'README.md'), '- D2: Dependency');
    await writeFile(join(project, 'other.txt'), '- D3: Other');
    await writeFile(join(project, 'README.md'), `- D4: ${'x'.repeat(256 * 1024)}`);
    await symlink(join(project, '.private'), join(project, 'docs'));
    await symlink(join(project, 'other.txt'), join(project, 'keyframes.md'));
    expect(await readRepo(project)).toMatchObject({
      ok: true,
      value: { items: [], checks: [], notes: [expect.stringContaining('README.md')] },
    });
  });

  test('refuses a missing project and creates nothing', async () => {
    expect(await readRepo(join(project, 'new'))).toMatchObject({ ok: false });
    expect(await readdir(project)).toEqual([]);
  });
});
