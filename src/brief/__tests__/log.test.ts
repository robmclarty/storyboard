import { describe, expect, test } from 'vitest';

import { readLog, saysNothing, writeEntry, type Entry } from '../index.js';
import { AT, SESSION } from './fixture.js';

/** The line an entry writes as; an entry that won't write fails the test. */
const line = (entry: Entry): string => {
  const written = writeEntry(entry);
  if (!written.ok) {
    throw new Error(written.problem);
  }
  return written.value;
};

/** The log a list of entries writes as, one line each. */
const log = (entries: readonly Entry[]): string => entries.map(line).join('');

/** What reading a log of these lines refuses, as its line and problem. */
const refusal = (...lines: string[]): { line: number | undefined; problem: string } | undefined => {
  const read = readLog(lines.map((each) => `${each}\n`).join(''));
  return read.ok ? undefined : { line: read.line, problem: read.problem };
};

/** One entry of every kind. */
const EVERY: readonly Entry[] = [
  ...SESSION,
  {
    kind: 'corrected',
    call: 6,
    at: AT,
    chunk: 2,
    text: 'C1 is wrong: it may write inside its own folder.\nAnd D2 needs a reason.',
    items: ['C1', 'D2'],
    updates: [
      { slot: 'no-gos', status: 'partial', value: ['Never write into a pilot repo.'] },
      { slot: 'decisions', status: 'missing', value: [] },
    ],
  },
  {
    kind: 'researched',
    call: 7,
    at: AT,
    findings: [{ id: 'competitive-1', slot: 'rivals', text: 'Spec Kit asks to clarify before it plans.', source: 'https://github.com/github/spec-kit' }],
    notes: ['The academic lens found nothing worth asking about.'],
  },
  {
    kind: 'asked',
    call: 7,
    at: AT,
    questions: [{ id: 'rivals-7', slots: ['rivals'], text: 'How is yours different?', options: [], recommended: 'It asks less.', findings: ['competitive-1'] }],
  },
];

/** A researched entry with these findings, as a line. */
const researched = (findings: string): string => `{"kind":"researched","call":1,"at":"${AT}","findings":[${findings}],"notes":[]}`;

describe('saysNothing', () => {
  test.each(['…', '...', '?', '', '   ', '\n\t', '— … —', '🙂'])('%j says nothing: it has no letter and no digit', (text) => {
    expect(saysNothing(text)).toBe(true);
  });

  test.each(['yes', 'A notes app, for me alone.', '7', 'はい', 'Да', 'é', '… ok', '٣'])('%j says something', (text) => {
    expect(saysNothing(text)).toBe(false);
  });

  test('an unfilled shape with letters in it is not caught: no rule tells it from a short real answer', () => {
    expect(saysNothing('A … for …')).toBe(false);
  });

  test('the log still reads an answer that says nothing, so a session written before the check replays', () => {
    const entry: Entry = { kind: 'answered', call: 2, at: AT, answers: [{ question: 'intake-2', text: '…' }], updates: [] };
    expect(readLog(line(entry))).toEqual({ ok: true, value: [entry] });
  });
});

describe('writeEntry and readLog', () => {
  test('a redraft preserves the complete plan separately from the changes and prompts', () => {
    const draft: Entry = { kind: 'drafted', call: 10, at: AT, chunks: ['Removed C1.'], plan: '# notes\n\n## Intent\n\nKeep notes.\n', asides: ['Who holds C2?'] };
    expect(readLog(line(draft))).toEqual({ ok: true, value: [draft] });
    expect(refusal(JSON.stringify({ ...draft, plan: '' }))?.problem).toContain('"plan"');
    expect(refusal(JSON.stringify({ ...draft, asides: null }))?.problem).toContain('"asides"');
  });

  test('the session holds an entry of every kind', () => {
    expect(new Set(EVERY.map((entry) => entry.kind))).toEqual(
      new Set(['asked', 'answered', 'classified', 'researched', 'done', 'drafted', 'passed', 'corrected', 'accepted']),
    );
  });

  test.each(EVERY.map((entry, index) => [`${index + 1}: ${entry.kind}`, entry] as const))(
    'entry %s writes one line and reads back unchanged',
    (_name, entry) => {
      const written = line(entry);
      expect(written.endsWith('\n')).toBe(true);
      expect(written.slice(0, -1)).not.toContain('\n');
      expect(readLog(written)).toEqual({ ok: true, value: [entry] });
    },
  );

  test('a whole log reads back as its entries, in order, and writes back byte for byte', () => {
    const text = log(EVERY);
    const read = readLog(text);
    expect(read).toEqual({ ok: true, value: EVERY });
    expect(read.ok && log(read.value)).toBe(text);
  });

  test('answers and corrections keep their words exactly, spaces and line breaks included', () => {
    const entry: Entry = {
      kind: 'answered',
      call: 1,
      at: AT,
      answers: [{ question: 'intake-1', text: '  a planner — für mich 🎬\n\twith "quotes" ' }],
      updates: [],
    };
    expect(readLog(line(entry))).toEqual({ ok: true, value: [entry] });
  });

  test('fields in another order read, and write back in their usual order', () => {
    const read = readLog(`{"at":"${AT}","size":"small","work":"game","kind":"classified","call":2}\n`);
    expect(read.ok && log(read.value)).toBe(`{"kind":"classified","call":2,"at":"${AT}","work":"game","size":"small"}\n`);
  });

  test('an empty log has no entries, and a last line without its newline still reads', () => {
    expect(readLog('')).toEqual({ ok: true, value: [] });
    expect(readLog(line({ kind: 'done', call: 1, at: AT }).trimEnd())).toEqual({ ok: true, value: [{ kind: 'done', call: 1, at: AT }] });
  });

  test('an entry the log could not read back is refused, not written', () => {
    expect(writeEntry({ kind: 'asked', call: 1, at: AT, questions: [] })).toEqual({
      ok: false,
      problem: '"questions" has 0 items, and it holds 1 to 4',
    });
    expect(writeEntry({ kind: 'done', call: 0, at: AT })).toEqual({ ok: false, problem: '"call" isn\'t a whole number from 1' });
  });

  test('every entry keeps the call that wrote it, and the calls of a log read back as written', () => {
    const read = readLog(log(SESSION));
    expect(read.ok && read.value.map((entry) => entry.call)).toEqual([1, 2, 2, 2, 3, 3, 3, 4, 4, 5, 6]);
    expect(readLog(line({ kind: 'done', call: 40_000, at: AT }))).toMatchObject({ ok: true, value: [{ call: 40_000 }] });
  });
});

/** An asked entry's line whose one question ends with `fields`. */
const question = (fields: string): string =>
  `{"kind":"asked","call":1,"at":"${AT}","questions":[{"id":"q1","slots":["problem"],"text":"Why?",${fields}}]}`;

/** An answered entry's line whose updates are `fields`. */
const update = (fields: string): string =>
  `{"kind":"answered","call":1,"at":"${AT}","answers":[{"question":"q1","text":"Yes."}],"updates":[${fields}]}`;

describe('a malformed entry is refused with its line number', () => {
  const DONE = `{"kind":"done","call":1,"at":"${AT}"}`;

  test.each([
    ['not JSON', '{"kind":"done"', "the line isn't JSON"],
    ['an empty line', '', 'the line is empty'],
    ['a list', '[]', "the entry isn't an object"],
    ['a string', '"done"', "the entry isn't an object"],
    ['an unknown kind', `{"kind":"asks","call":1,"at":"${AT}"}`, '"kind" is "asks", which isn\'t one of asked, answered,'],
    ['no kind', `{"at":"${AT}"}`, '"kind" is missing'],
    ['no call', `{"kind":"done","at":"${AT}"}`, 'the entry has no "call"'],
    ['a call of 0', `{"kind":"done","call":0,"at":"${AT}"}`, '"call" isn\'t a whole number from 1'],
    ['a negative call', `{"kind":"done","call":-1,"at":"${AT}"}`, '"call" isn\'t a whole number from 1'],
    ['a fractional call', `{"kind":"done","call":1.5,"at":"${AT}"}`, '"call" isn\'t a whole number from 1'],
    ['a call as text', `{"kind":"done","call":"1","at":"${AT}"}`, '"call" isn\'t a whole number from 1'],
    ['a null call', `{"kind":"done","call":null,"at":"${AT}"}`, '"call" isn\'t a whole number from 1'],
    ['no time', '{"kind":"done","call":1}', 'the entry has no "at"'],
    ['a blank time', '{"kind":"done","call":1,"at":" "}', '"at" isn\'t text'],
    ['an extra field', `{"kind":"done","call":1,"at":"${AT}","by":"rob"}`, 'the entry has a field it shouldn\'t: "by"'],
    ['no questions', `{"kind":"asked","call":1,"at":"${AT}","questions":[]}`, '"questions" has 0 items, and it holds 1 to 4'],
    [
      'five questions',
      `{"kind":"asked","call":1,"at":"${AT}","questions":[${Array.from({ length: 5 }, (_, n) => `{"id":"q${n}","slots":["problem"],"text":"Why?","options":[],"recommended":null}`).join(',')}]}`,
      '"questions" has 5 items, and it holds 1 to 4',
    ],
    ['a question with no slots', question('"options":[],"recommended":null').replace('["problem"]', '[]'), '"questions"[0].slots has 0 items'],
    ['a question naming a slot twice', question('"options":[],"recommended":null').replace('["problem"]', '["a","a"]'), '"questions"[0].slots names "a" twice'],
    ['a menu of one', question('"options":["Yes"],"recommended":null'), '"questions"[0].options has one option, and a menu has two to four'],
    ['a menu of five', question('"options":["a","b","c","d","e"],"recommended":null'), '"questions"[0].options has 5 items, and it holds 0 to 4'],
    ['a numbered recommendation', question('"options":[],"recommended":1'), '"questions"[0].recommended isn\'t text'],
    ['no recommendation field', question('"options":[]'), '"questions"[0] has no "recommended"'],
    ['an id with a space', question('"options":[],"recommended":null').replace('"q1"', '"q 1"'), '"questions"[0].id has a space in it'],
    [
      'two questions with one id',
      `{"kind":"asked","call":1,"at":"${AT}","questions":[${['a', 'b'].map((text) => `{"id":"q1","slots":["problem"],"text":"${text}","options":[],"recommended":null}`).join(',')}]}`,
      '"questions" names "q1" twice',
    ],
    ['no answers', `{"kind":"answered","call":1,"at":"${AT}","answers":[],"updates":[]}`, '"answers" has 0 items, and it holds at least 1'],
    [
      'two answers to one question',
      `{"kind":"answered","call":1,"at":"${AT}","answers":[{"question":"q1","text":"a"},{"question":"q1","text":"b"}],"updates":[]}`,
      '"answers" names "q1" twice',
    ],
    ['a blank answer', `{"kind":"answered","call":1,"at":"${AT}","answers":[{"question":"q1","text":"  "}],"updates":[]}`, '"answers"[0].text isn\'t text'],
    ['an unknown status', update('{"slot":"problem","status":"done","value":["x"]}'), '"updates"[0].status is "done", which isn\'t one of clear, partial, missing'],
    ['a Missing slot with a value', update('{"slot":"problem","status":"missing","value":["x"]}'), 'must be empty exactly when the status is missing'],
    ['a Clear slot with no value', update('{"slot":"problem","status":"clear","value":[]}'), 'must be empty exactly when the status is missing'],
    ['a blank statement', update('{"slot":"problem","status":"partial","value":[""]}'), '"updates"[0].value[0] isn\'t text'],
    [
      'two updates to one slot',
      update('{"slot":"problem","status":"partial","value":["x"]},{"slot":"problem","status":"clear","value":["y"]}'),
      '"updates" names "problem" twice',
    ],
    ['an unknown work', `{"kind":"classified","call":1,"at":"${AT}","work":"app","size":"small"}`, '"work" is "app", which isn\'t one of product, feature, library, game, content, event'],
    ['an unknown size', `{"kind":"classified","call":1,"at":"${AT}","work":"game","size":"huge"}`, '"size" is "huge", which isn\'t one of tiny, small, medium, large'],
    ['a draft with no chunks', `{"kind":"drafted","call":1,"at":"${AT}","chunks":[]}`, '"chunks" has 0 items'],
    ['a negative chunk', `{"kind":"passed","call":1,"at":"${AT}","chunk":-1}`, '"chunk" isn\'t a whole number'],
    ['a fractional chunk', `{"kind":"passed","call":1,"at":"${AT}","chunk":1.5}`, '"chunk" isn\'t a whole number'],
    ['a chunk as text', `{"kind":"passed","call":1,"at":"${AT}","chunk":"1"}`, '"chunk" isn\'t a whole number'],
    ['a blank correction', `{"kind":"corrected","call":1,"at":"${AT}","chunk":0,"text":"","items":[],"updates":[]}`, '"text" isn\'t text'],
  ])('%s', (_name, bad, problem) => {
    const found = refusal(DONE, DONE, bad, DONE);
    expect(found?.line).toBe(3);
    expect(found?.problem).toContain(problem);
  });

  test.each([
    ['a finding with no source', researched('{"id":"f1","slot":"rivals","text":"A tool."}'), '"findings"[0] has no "source"'],
    ['a finding whose source is not a web address', researched('{"id":"f1","slot":"rivals","text":"A tool.","source":"a tool"}'), '"findings"[0].source isn\'t a web address'],
    ['two findings with one id', researched(['a', 'b'].map((text) => `{"id":"f1","slot":"rivals","text":"${text}","source":"https://a.example/"}`).join(',')), '"findings" names "f1" twice'],
    ['research with no notes field', `{"kind":"researched","call":1,"at":"${AT}","findings":[]}`, 'the entry has no "notes"'],
    ['a question raising no findings', question('"options":[],"recommended":null,"findings":[]'), '"questions"[0].findings has 0 items'],
    ['a question raising one finding twice', question('"options":[],"recommended":null,"findings":["f1","f1"]'), '"questions"[0].findings names "f1" twice'],
  ])('research: %s', (_name, bad, problem) => {
    expect(refusal(bad)?.problem).toContain(problem);
  });

  test('a question that raises no finding writes no findings field, so a log from before research reads and writes as it was', () => {
    const plain = line(SESSION[0]!);
    expect(plain).not.toContain('findings');
  });

  test('the first malformed line is the one named', () => {
    expect(refusal(DONE, '{', '[]')).toEqual({ line: 2, problem: "the line isn't JSON" });
  });
});
