#!/usr/bin/env node
// The storyboard command. All of its behavior lives in src/cli.ts, which returns
// the exit code; this file only connects it to the process, and passes it the
// real models and clock.
import { createInterface } from 'node:readline/promises';

import { live, run } from '../dist/cli.js';

// A stream can fail after run() returns, as stdout does when a reader such as
// `head` closes it early. That's an unexpected error, so it prints one line and
// exits 2, rather than a stack trace.
process.stdout.on('error', (error) => {
  process.stderr.write(`storyboard: ${error.message}\n`);
  process.exitCode = 2;
});
process.stderr.on('error', () => {
  process.exitCode = 2;
});

// A model's command runs in a process group of its own, so a signal sent to this process never
// reaches it, and it would go on working for nobody. What ends it is Node's exit event, which a
// signal's default ending skips. So a signal exits instead, with the code a shell gives for one.
for (const [signal, code] of [['SIGHUP', 129], ['SIGINT', 130], ['SIGTERM', 143]]) {
  process.once(signal, () => process.exit(code));
}

/** Everything piped in on stdin, or nothing when it's a terminal, so a bare call never waits on one. */
const stdin = async () => {
  if (process.stdin.isTTY) {
    return '';
  }
  let text = '';
  process.stdin.setEncoding('utf8');
  for await (const chunk of process.stdin) {
    text += chunk;
  }
  return text;
};

/** What a reader with no line asked for does when the input ends. */
const nothing = () => undefined;

/**
 * The line reader for a person at a terminal, opened at the first line asked for, so a call that
 * never asks never touches stdin. `ask` gives one line, or null at the end of input (Ctrl-D).
 */
const reader = () => {
  let lines;
  let closed = false;
  let ended = nothing;
  const open = () => {
    const made = createInterface({ input: process.stdin, output: process.stdout });
    made.once('close', () => {
      closed = true;
      ended();
    });
    // The reader holds the terminal in raw mode, so Ctrl-C reaches it as a key and not the
    // process as a signal. It gives the terminal back and sends the signal on, so Ctrl-C ends
    // the process as it does with no reader open.
    made.on('SIGINT', () => {
      ended = nothing;
      made.close();
      process.kill(process.pid, 'SIGINT');
    });
    return made;
  };
  return {
    ask: (prompt) => {
      if (closed) {
        return Promise.resolve(null);
      }
      lines ??= open();
      return new Promise((resolve) => {
        // Ctrl-D leaves the cursor on the prompt's line, so what prints next starts a new one.
        ended = () => {
          process.stdout.write('\n');
          resolve(null);
        };
        lines.question(prompt).then(
          (line) => {
            ended = nothing;
            resolve(line);
          },
          () => resolve(null),
        );
      });
    },
    close: () => {
      ended = nothing;
      lines?.close();
    },
  };
};

// It asks only when a person is at both ends: with stdin or stdout piped or redirected, there's
// no `ask`, and the command prints and exits as it always has.
const terminal = process.stdin.isTTY && process.stdout.isTTY ? reader() : undefined;

try {
  process.exitCode = await run(
    process.argv.slice(2),
    {
      stdout: (text) => process.stdout.write(text),
      stderr: (text) => process.stderr.write(text),
      stdin,
      ...(terminal === undefined ? {} : { ask: terminal.ask }),
      env: process.env,
      cwd: process.cwd(),
    },
    live,
  );
} catch (error) {
  process.stderr.write(`storyboard: ${error instanceof Error ? error.message : String(error)}\n`);
  process.exitCode = 2;
} finally {
  terminal?.close();
}
