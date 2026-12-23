import { spawn } from 'node:child_process';
import { copyFile, mkdir, mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { expect, test } from 'vitest';

// `bin/storyboard.js` itself, beside a stand-in for the CLI that starts a command the way fascicle
// starts the claude CLI: in a process group of its own, ended by a handler on Node's exit event.
const STAND_IN = `
import { spawn } from 'node:child_process';
export const live = {};
export const run = () => new Promise(() => {
  const model = spawn(process.execPath, ['-e', 'setInterval(() => {}, 1000)'], { detached: true, stdio: 'ignore' });
  process.on('exit', () => process.kill(-model.pid, 'SIGKILL'));
  process.stdout.write(String(model.pid) + '\\n');
});
`;

const isRunning = (pid: number): boolean => {
  try {
    process.kill(pid, 0);
    return true;
  } catch {
    return false;
  }
};

test.each([
  ['SIGHUP', 129],
  ['SIGINT', 130],
  ['SIGTERM', 143],
] as const)('%s ends the model’s command too, not only the CLI', async (signal, code) => {
  const at = await mkdtemp(join(tmpdir(), 'storyboard-stopping-test-'));
  let model = 0;
  try {
    await Promise.all([mkdir(join(at, 'bin')), mkdir(join(at, 'dist')), writeFile(join(at, 'package.json'), '{"type":"module"}')]);
    await copyFile(new URL('../../bin/storyboard.js', import.meta.url), join(at, 'bin/storyboard.js'));
    await writeFile(join(at, 'dist/cli.js'), STAND_IN);

    const cli = spawn(process.execPath, [join(at, 'bin/storyboard.js'), 'turn'], { stdio: ['ignore', 'pipe', 'inherit'] });
    const ended = new Promise<number | null>((resolve) => cli.once('close', resolve));
    model = await new Promise<number>((resolve) => cli.stdout.once('data', (text: Buffer) => resolve(Number(text.toString()))));
    expect(isRunning(model)).toBe(true);

    cli.kill(signal);
    expect(await ended).toBe(code);
    await expect.poll(() => isRunning(model), { timeout: 5000 }).toBe(false);
  } finally {
    if (model !== 0 && isRunning(model)) {
      process.kill(model, 'SIGKILL');
    }
    await rm(at, { recursive: true, force: true });
  }
});
