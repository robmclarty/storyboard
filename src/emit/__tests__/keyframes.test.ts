import { describe, expect, test } from 'vitest';

import { emitKeyframes, unheldConstraints, type Draft } from '../index.js';

type Item = Draft['items'][number];
type Pointer = NonNullable<Item['heldBy']>[number];
type Place = NonNullable<Item['paths']>[number];

/** The text a draft emits; a draft that's refused fails the test. */
const emit = (draft: Draft): string => {
  const read = emitKeyframes(draft);
  if (!read.ok) {
    throw new Error(read.problem);
  }
  return read.value;
};

/** What emitting a draft refuses, or undefined if it writes. */
const refused = (draft: Draft): string | undefined => {
  const read = emitKeyframes(draft);
  return read.ok ? undefined : read.problem;
};

const item = (section: Item['section'], slug: string, text: string, because: string | null = null): Item => ({ section, slug, text, because });

const REVIEW: Pointer = { kind: 'review' };

/** A file pointer, to the whole file unless it names text, and not planned unless it says so. */
const file = (path: string, text: string | null = null, planned = false): Pointer => ({ kind: 'file', path, text, planned });

/** A Map part's place, not planned unless it says so. */
const place = (path: string, planned = false): Place => ({ path, planned });

/** The lines of an emitted draft that holds only `items`, from its first item on. */
const itemsOf = (...items: readonly Item[]): readonly string[] => {
  const lines = emit({ ...DRAFT, items, open: [] }).split('\n');
  return lines.slice(lines.findIndex((line) => line.startsWith('- ')), -1);
};

/** A small draft with an item in every section and two open slots. */
const DRAFT: Draft = {
  name: 'inkwell',
  intent: "Inkwell keeps one person's notes in step between a phone and a laptop.\n\nIt isn't a team wiki.",
  items: [
    item('ideas', 'sharing', 'A read-only link to one note.'),
    item('principles', 'local-first', 'The device holds the truth; the server only relays.'),
    item('decisions', 'sqlite', 'Each device keeps its notes in one SQLite file.', 'one file is easy to back up.'),
    item('constraints', 'one-writer', 'Only the sync worker writes to the database.', 'two writers made the replay disagree.'),
    item('taste', 'quiet', 'It never interrupts the writing with a dialog.'),
    item('decisions', 'no-server-db', 'The server keeps nothing but the relay queue.', 'it only relays.'),
    item('questions', 'merging', 'How should two edits to the same line merge?'),
  ],
  open: [
    { slug: 'appetite', text: 'How much time is it worth?', lean: 'A month of evenings.' },
    { slug: 'audience', text: "Who else is it for?", lean: null },
  ],
};

describe('emitKeyframes writes a draft in keyframes\' usual form', () => {
  test('its name, its Intent, then each section with items in the file\'s order, IDs counting from 1 in each', () => {
    expect(emit(DRAFT)).toBe(
      [
        '# inkwell',
        '',
        '## Intent',
        '',
        "Inkwell keeps one person's notes in step between a phone and a laptop.",
        '',
        "It isn't a team wiki.",
        '',
        '## Principles',
        '',
        '- **P1 (local-first)**: The device holds the truth; the server only relays.',
        '',
        '## Constraints',
        '',
        '- **C1 (one-writer)**: Only the sync worker writes to the database.',
        '  - because: two writers made the replay disagree.',
        '',
        '## Decisions',
        '',
        '- **D1 (sqlite)**: Each device keeps its notes in one SQLite file.',
        '  - because: one file is easy to back up.',
        '- **D2 (no-server-db)**: The server keeps nothing but the relay queue.',
        '  - because: it only relays.',
        '',
        '## Taste',
        '',
        '- **T1 (quiet)**: It never interrupts the writing with a dialog.',
        '',
        '## Questions',
        '',
        '- **Q1 (merging)**: How should two edits to the same line merge?',
        '- **Q2 (appetite)**: How much time is it worth? Lean: A month of evenings.',
        "- **Q3 (audience)**: Who else is it for?",
        '',
        '## Ideas',
        '',
        '- **I1 (sharing)**: A read-only link to one note.',
        '',
      ].join('\n'),
    );
  });

  test('the same draft always writes the same bytes', () => {
    expect(emit(structuredClone(DRAFT))).toBe(emit(DRAFT));
  });

  test('a section with no items is left out, and an item with no pointers or paths has no line for them', () => {
    const text = emit({ ...DRAFT, items: [item('decisions', 'sqlite', 'One file.', 'easy.')], open: [] });
    expect(text.split('\n').filter((line) => line.startsWith('## '))).toEqual(['## Intent', '## Decisions']);
    expect(emit(DRAFT)).not.toMatch(/## (?:Map|Scenarios)|held-by:|paths:/);
  });

  test('a Map part and a Scenario take their places in keyframes\' order: Map after Principles, Scenarios after Constraints', () => {
    const text = emit({
      ...DRAFT,
      items: [...DRAFT.items, item('scenarios', 'offline-edit', 'Someone edits on a plane, and the edit syncs on landing.'), item('map', 'sync', 'The sync worker.')],
    });
    expect(text.split('\n').filter((line) => line.startsWith('## '))).toEqual([
      '## Intent',
      '## Principles',
      '## Map',
      '## Constraints',
      '## Scenarios',
      '## Decisions',
      '## Taste',
      '## Questions',
      '## Ideas',
    ]);
    expect(text).toContain('## Map\n\n- **M1 (sync)**: The sync worker.\n');
    expect(text).toContain('## Scenarios\n\n- **S1 (offline-edit)**: Someone edits on a plane, and the edit syncs on landing.\n');
  });

  test('every slug is lowercase words joined by hyphens, accents dropped', () => {
    const text = emit({
      ...DRAFT,
      items: [item('principles', 'Ask, Never Guess!', 'Ask.'), item('taste', '  café crème ', 'Warm.'), item('ideas', 'v2 -- sync', 'Later.')],
      open: [],
    });
    expect(text).toContain('- **P1 (ask-never-guess)**: Ask.');
    expect(text).toContain('- **T1 (cafe-creme)**: Warm.');
    expect(text).toContain('- **I1 (v2-sync)**: Later.');
  });

  test('no two items share a slug, across sections, and a slug with nothing left is named for its section', () => {
    const text = emit({
      ...DRAFT,
      items: [item('principles', 'sqlite', 'A.'), item('decisions', 'SQLite', 'B.', 'b.'), item('decisions', 'sqlite', 'C.', 'c.'), item('ideas', '!!!', 'D.')],
      open: [{ slug: 'sqlite', text: 'E?', lean: null }],
    });
    expect([...text.matchAll(/\*\*([A-Z]\d+) \(([^)]+)\)\*\*/g)].map((match) => `${match[1]} ${match[2]}`)).toEqual([
      'P1 sqlite',
      'D1 sqlite-2',
      'D2 sqlite-3',
      'Q1 sqlite-4',
      'I1 idea',
    ]);
  });

  test('every Decision has a because, and a Decision without one is refused', () => {
    expect(emit(DRAFT).match(/^- \*\*D\d+ .*\n {2}- because: .+$/gm)).toHaveLength(2);
    expect(refused({ ...DRAFT, items: [item('decisions', 'sqlite', 'One file.')] })).toBe('the decision "sqlite" doesn\'t say why');
    expect(refused({ ...DRAFT, items: [item('decisions', 'sqlite', 'One file.', '  ')] })).toBe('the decision "sqlite" doesn\'t say why');
  });

  test('an open slot is a Question whose own text ends "Lean:" and its default, never a sub-line', () => {
    const text = emit({ ...DRAFT, items: [], open: [{ slug: 'appetite', text: ' How much\ntime? ', lean: ' A month. ' }] });
    expect(text.endsWith('## Questions\n\n- **Q1 (appetite)**: How much time? Lean: A month.\n')).toBe(true);
    expect(text).not.toMatch(/^\s+- lean:/m);
  });

  test('an open slot with no default asks without leaning', () => {
    expect(emit({ ...DRAFT, items: [], open: [{ slug: 'audience', text: 'Who is it for?', lean: null }] })).toContain(
      '- **Q1 (audience)**: Who is it for?\n',
    );
  });

  test('long text wraps at 100 columns, an item\'s lines indented under it and its because\'s under that', () => {
    const long = Array.from({ length: 40 }, (_, index) => `word${index}`).join(' ');
    const lines = emit({ ...DRAFT, intent: long, items: [item('decisions', 'long', long, long)], open: [] }).split('\n');
    expect(lines.every((line) => line.length <= 100)).toBe(true);
    const decision = lines.slice(lines.indexOf('## Decisions') + 2, -1);
    expect(decision.map((line) => line.match(/^ */)?.[0].length)).toEqual([0, 2, 2, 2, 4, 4]);
    expect(decision.join(' ').replaceAll(/\s+/g, ' ')).toBe(`- **D1 (long)**: ${long} - because: ${long}`);
  });

  test('the Intent keeps its paragraphs, and stays prose even when it opens like a heading', () => {
    const text = emit({ ...DRAFT, intent: '\n\n# Not a heading.\n\n\n\nA second   paragraph\nover two lines.\n\n' });
    expect(text).toContain('## Intent\n\n\\# Not a heading.\n\nA second paragraph over two lines.\n\n## Principles');
  });

  test.each<readonly [string, Pointer, string]>([
    ['review', REVIEW, 'review'],
    ['a whole file', file('test/writes.test.ts'), 'file:test/writes.test.ts'],
    ['a whole file, planned', file('test/writes.test.ts', null, true), 'file:test/writes.test.ts (new)'],
    ['text in a file', file('test/writes.test.ts', 'only the sync worker writes'), 'file:test/writes.test.ts#"only the sync worker writes"'],
    [
      'text in a file, planned',
      file('test/writes.test.ts', 'only the sync worker writes', true),
      'file:test/writes.test.ts#"only the sync worker writes" (new)',
    ],
  ])('a Constraint held by %s gets a held-by line in its usual form', (_name, pointer, written) => {
    expect(itemsOf({ ...item('constraints', 'one-writer', 'One writer.'), heldBy: [pointer] })).toEqual([
      '- **C1 (one-writer)**: One writer.',
      `  - held-by: ${written}`,
    ]);
  });

  test('a Scenario says what holds it too, and several pointers are joined by commas, after its because', () => {
    expect(
      itemsOf({ ...item('scenarios', 'offline-edit', 'An edit on a plane syncs on landing.', 'planes.'), heldBy: [file('test/sync.test.ts', null, true), REVIEW] }),
    ).toEqual(['- **S1 (offline-edit)**: An edit on a plane syncs on landing.', '  - because: planes.', '  - held-by: file:test/sync.test.ts (new), review']);
  });

  test('quoted text escapes its quotes and backslashes, and keeps its commas and spaces exactly', () => {
    const [, held] = itemsOf({ ...item('constraints', 'quoted', 'Quoted.'), heldBy: [file('test/a.test.ts', 'says "hi",  then  C:\\dir', true)] });
    expect(held).toBe('  - held-by: file:test/a.test.ts#"says \\"hi\\",  then  C:\\\\dir" (new)');
  });

  test('a Map part gets a paths line: files, directories ending in "/", each marked "(new)" when planned', () => {
    expect(itemsOf({ ...item('map', 'api', 'The HTTP API.'), paths: [place('src/api/'), place('src/api/routes.ts', true)] })).toEqual([
      '- **M1 (api)**: The HTTP API.',
      '  - paths: src/api/, src/api/routes.ts (new)',
    ]);
  });

  test('a path is written in its usual form, without "./", doubled slashes or spaces around it', () => {
    const lines = itemsOf(
      { ...item('map', 'api', 'The API.'), paths: [place(' ./src//api/ ')] },
      { ...item('constraints', 'one-writer', 'One writer.'), heldBy: [file('./test//writes.test.ts', 'it')] },
    );
    expect(lines).toContain('  - paths: src/api/');
    expect(lines).toContain('  - held-by: file:test/writes.test.ts#"it"');
  });

  test('a long list wraps between its entries at 100 columns, each wrapped line ending on its comma, and never inside one', () => {
    const pointers = Array.from({ length: 6 }, (_, index) => file(`test/part-${index}.test.ts`, `the part ${index} test, by name`, true));
    const lines = itemsOf({ ...item('constraints', 'many', 'Many.'), heldBy: pointers });
    const held = lines.slice(1);
    expect(held.every((line) => line.length <= 100)).toBe(true);
    expect(held[0]?.startsWith('  - held-by: file:')).toBe(true);
    expect(held.slice(1).every((line) => line.startsWith('    file:'))).toBe(true);
    expect(held.slice(0, -1).every((line) => line.endsWith(' (new),'))).toBe(true);
    expect(held.map((line) => line.trim()).join(' ').replace('- held-by: ', '')).toBe(
      pointers.map((pointer) => (pointer.kind === 'file' ? `file:${pointer.path}#"${pointer.text}" (new)` : '')).join(', '),
    );
  });

  test('a pointer too long for the width gets a line of its own, unbroken', () => {
    const long = Array.from({ length: 30 }, (_, index) => `word${index}`).join(' ');
    expect(itemsOf({ ...item('constraints', 'long', 'Long.'), heldBy: [REVIEW, file('test/long.test.ts', long)] })).toEqual([
      '- **C1 (long)**: Long.',
      '  - held-by: review,',
      `    file:test/long.test.ts#"${long}"`,
    ]);
  });

  test.each<readonly [string, Item, string]>([
    ...(['principles', 'map', 'decisions', 'taste', 'questions', 'ideas'] as const).map(
      (section): readonly [string, Item, string] => [
        `a held-by line on a ${section} item`,
        { ...item(section, 'x', 'X.', 'x.'), heldBy: [REVIEW] },
        `the ${section} item "x" can't have a held-by line; only a Constraint or a Scenario can`,
      ],
    ),
    ...(['principles', 'constraints', 'scenarios', 'decisions', 'taste', 'questions', 'ideas'] as const).map(
      (section): readonly [string, Item, string] => [
        `a paths line on a ${section} item`,
        { ...item(section, 'x', 'X.', 'x.'), paths: [place('src/')] },
        `the ${section} item "x" can't have a paths line; only a Map part can`,
      ],
    ),
    ['an empty list of pointers', { ...item('constraints', 'x', 'X.'), heldBy: [] }, 'the constraints item "x" has a held-by line with no pointers'],
    ['an empty list of paths', { ...item('map', 'x', 'X.'), paths: [] }, 'the map item "x" has a paths line with no paths'],
    ['an absolute pointer', { ...item('constraints', 'x', 'X.'), heldBy: [file('/etc/hosts')] }, 'the constraints item "x" points at "/etc/hosts", which is absolute'],
    ['a pointer on a Windows drive', { ...item('scenarios', 'x', 'X.'), heldBy: [file('C:/test/a.ts')] }, 'the scenarios item "x" points at "C:/test/a.ts", which is absolute'],
    ['a ".." pointer', { ...item('constraints', 'x', 'X.'), heldBy: [REVIEW, file('test/../../a.ts', 'a', true)] }, 'the constraints item "x" points at "test/../../a.ts", which has a ".." segment'],
    ['an absolute path', { ...item('map', 'x', 'X.'), paths: [place('/src/', true)] }, 'the map item "x" has the path "/src/", which is absolute'],
    ['a ".." path', { ...item('map', 'x', 'X.'), paths: [place('src/'), place('../elsewhere/')] }, 'the map item "x" has the path "../elsewhere/", which has a ".." segment'],
    ['a path that names nothing', { ...item('map', 'x', 'X.'), paths: [place(' ./ ')] }, 'the map item "x" has the path "./", which names nothing'],
    ['a path with a backslash', { ...item('map', 'x', 'X.'), paths: [place('src\\api')] }, 'the map item "x" has the path "src\\api", which uses "\\" where a path uses "/"'],
    ['a path with a comma', { ...item('map', 'x', 'X.'), paths: [place('src/a,b')] }, 'the map item "x" has the path "src/a,b", which holds a comma, which would split it in two'],
    ['a path over two lines', { ...item('map', 'x', 'X.'), paths: [place('src/\napi/')] }, 'the map item "x" has the path "src/\napi/", which breaks across lines'],
    ['a pointer path with a "#"', { ...item('constraints', 'x', 'X.'), heldBy: [file('test/a#b.ts')] }, 'the constraints item "x" points at "test/a#b.ts", which holds a "#", which would start its text'],
    ['a pointer at a directory', { ...item('constraints', 'x', 'X.'), heldBy: [file('test/', null, true)] }, 'the constraints item "x" points at "test/", which names a directory, where a pointer names a file'],
    ['a pointer quoting no text', { ...item('constraints', 'x', 'X.'), heldBy: [file('test/a.ts', ' ')] }, 'the constraints item "x" quotes no text in "test/a.ts"'],
    ['a pointer quoting two lines', { ...item('constraints', 'x', 'X.'), heldBy: [file('test/a.ts', 'one\ntwo')] }, 'the constraints item "x" quotes text in "test/a.ts" that breaks across lines'],
  ])('a draft with %s is refused', (_name, refusedItem, problem) => {
    expect(refused({ ...DRAFT, items: [refusedItem] })).toBe(problem);
  });

  test.each<readonly [string, Partial<Draft>, string]>([
    ['no name', { name: ' ' }, 'the draft has no name'],
    ['no Intent', { intent: '\n\n' }, 'the draft has no Intent'],
    ['an item with no text', { items: [item('taste', 'quiet', '')] }, 'the taste item "quiet" has no text'],
    ['an open slot with no text', { open: [{ slug: 'appetite', text: ' ', lean: 'A month.' }] }, 'the open question "appetite" has no text'],
  ])('a draft with %s is refused', (_name, change, problem) => {
    expect(refused({ ...DRAFT, ...change })).toBe(problem);
  });
});

describe('unheldConstraints names the Constraints nothing holds', () => {
  test('each by the ID and slug it is emitted under, leaving out one held by review or by a file, and every Scenario', () => {
    const draft: Draft = {
      ...DRAFT,
      open: [],
      items: [
        item('principles', 'offline', 'Offline over synced.'),
        item('constraints', 'Offline!', 'It works with no network.'),
        { ...item('constraints', 'one-writer', 'Only the sync worker writes.'), heldBy: [file('test/writes.test.ts', 'one writer', true)] },
        { ...item('constraints', 'small-payloads', 'A payload stays under 64 KiB.'), heldBy: [REVIEW] },
        item('constraints', 'no-telemetry', 'It sends no telemetry.'),
        item('scenarios', 'offline-edit', 'Someone edits a note on a plane, and it syncs once they land.'),
      ],
    };
    const unheld = unheldConstraints(draft);
    expect(unheld).toEqual(['C1 (offline-2)', 'C4 (no-telemetry)']);
    const text = emit(draft);
    for (const constraint of unheld) {
      expect(text).toContain(`- **${constraint}**: `);
    }
  });

  test('a draft whose Constraints are all held, or that has none, names nothing', () => {
    expect(unheldConstraints({ ...DRAFT, items: [{ ...item('constraints', 'one-writer', 'Only the sync worker writes.'), heldBy: [REVIEW] }] })).toEqual([]);
    expect(unheldConstraints({ ...DRAFT, items: [item('scenarios', 'offline-edit', 'Someone edits a note, and it syncs.')] })).toEqual([]);
  });
});
