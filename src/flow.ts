import { join } from 'node:path';

import { snapshot, saysNothing, type Brief, type Question, type Read, type Stamp } from './brief/index.js';
import { acceptPlan, draftPlan, reviewedText } from './draft.js';
import { classifyIntake, intakeQuestions, NO_PLANNER } from './intake.js';
import { AGENT_SNIPPET } from './keyframes.js';
import { LENSES, loadLenses, type Lens } from './lens.js';
import type { Models, Phrased, Said, SlotView } from './models/index.js';
import { confirmedSources, existingQuestions, renderSurvey } from './place.js';
import { readRepo } from './repo.js';
import { nextFindings, research, RESEARCHING } from './research.js';
import { PACING } from './scheduler.js';
import { openStore, savedRound, type Store } from './store.js';
import { resume, turn, type Event, type Next, type Session } from './turn.js';

// One `storyboard turn` call (D10 (one-turn-command)). It loads the session from its files, takes
// what the person said, then carries out whatever comes next that a model can: intake's questions,
// the classification, the next round phrased, the draft. It stops where the person has to speak
// again. Answers are read by `interpret` into slot updates (D1 (interpreted-answers)); a reply to a
// chunk of the draft is a pass when it's blank, and otherwise a correction, logged as its own entry
// and read into the slots it touches (D19 (corrections-as-entries)). An answer to a question that
// says nothing, such as "…", refuses the turn before any of the round is read or logged, so the
// same questions are still waiting. Each entry is appended as the core takes it, so every answer
// and its reading are on disk before the next model call can fail, and `brief.md` is rendered from
// the session at the end (D11 (log-is-truth)). Only an accept writes outside the session's folder
// (C4 (write-on-accept)). The models come in as an argument, so a test hands the flow a fake (D9
// (models-injected)). Research takes minutes, so when it comes due the call stops and says so, and
// the next call runs it.

/** The lenses this goal asks with, in the order the scheduler breaks ties in (D6 (frame-and-intent)), research's between. */
const ORDER = ['frame', 'research', 'intent'];

/** What one call needs from outside: the models, and the clock. */
export type Deps = {
  readonly progress?: (line: string) => void;
  readonly models: Models;
  /** The time, as the log stamps it. */
  readonly now: () => string;
};

/** What the person sent with one call. */
export type Request = {
  /** The folder of the project being planned. */
  readonly project: string;
  readonly slug: string;
  /**
   * What the person said, by the id of what they were shown: a question's, or the chunk's being
   * played back. A blank answer to a question is no answer, as if it were left out, and one with
   * no letter or digit in it refuses the turn. A blank reply to a chunk passes it.
   */
  readonly answers: Readonly<Record<string, string>>;
  /** The person has said done: draft now. */
  readonly done: boolean;
  /** The person has accepted the draft: write `keyframes.md`. */
  readonly accept: boolean;
  /** With an accept, the revision of the plan the person was shown: write that one or nothing. */
  readonly revision?: string;
  readonly quick?: boolean;
  readonly existing?: boolean;
  readonly from?: readonly string[];
  readonly methods?: boolean;
  readonly skipResearch?: boolean;
  /** The terminal restores saved answers itself to preserve question numbering. */
  readonly interactive?: boolean;
  /** On an interactive resume, wait for the person at the checkpoint. */
  readonly waitForResearch?: boolean;
};

/** What the call shows the person once it stops. */
export type Shown =
  /** Questions waiting for answers, by id, all about one lens's slots. */
  | { readonly kind: 'questions'; readonly lens: string; readonly questions: readonly Question[] }
  /** A chunk of the draft, to pass or correct under `id`: the `place`-th of the draft's `of`. */
  | { readonly kind: 'chunk'; readonly id: string; readonly place: number; readonly of: number; readonly text: string }
  /** The playback is over with nothing corrected: accept, or correct the last chunk under `id`. */
  | { readonly kind: 'accept'; readonly id: string }
  /**
   * The draft was accepted, and `keyframes.md` is at `path`. `snippet` is keyframes' agent snippet,
   * for the file the project's agents read, such as `AGENTS.md` (D12 (snippet-on-accept)).
   */
  | { readonly kind: 'accepted'; readonly path: string; readonly snippet: string }
  /** The accept was refused, and why. Nothing was written. */
  | { readonly kind: 'refused'; readonly problem: string }
  /** The session is over: the work is too small to need a plan. */
  | { readonly kind: 'no-planner'; readonly message: string; readonly work: Brief['work']; readonly size: Brief['size'] }
  /** Research is due, and takes minutes: the next call, with no answers, runs it. */
  | { readonly kind: 'research'; readonly message: string };

/** What a call works with: the models, the session's store, the lenses, the request and the call's stamp. */
type Context = {
  readonly progress: Deps['progress'];
  readonly now: Deps['now'];
  readonly models: Models;
  readonly store: Store;
  readonly lenses: readonly Lens[];
  readonly request: Request;
  readonly stamp: Stamp;
  /** Whether the call began with research due, so it runs research rather than stopping to say it's coming. */
  readonly researchNow: boolean;
};

/** Where a call got to, and what it shows, or why it stopped short. */
type Reached = { readonly session: Session; readonly result: Read<Shown> };

/** A refusal. */
const refused = <T>(problem: string): Read<T> => ({ ok: false, problem });

/** A refusal from a file, naming the line it's on when it has one. */
const fromFile = <T>(file: string, read: Read<unknown> & { readonly ok: false }): Read<T> =>
  refused(`${file}${read.line === undefined ? '' : `, line ${read.line}`}: ${read.problem}`);

/** Every slot of the brief as a model call sees it, with what makes it Clear. */
const viewsOf = (context: Context, brief: Brief): readonly SlotView[] => {
  const clear = new Map(context.lenses.flatMap((lens) => [...lens.clear]));
  return brief.slots.map(({ slot, status, value }) => ({ id: slot.id, holds: slot.holds, clear: clear.get(slot.id) ?? '', status, value }));
};

/** A question and the person's answer to it, as `interpret` reads them: a menu's options and recommendation included. */
const saidOf = (question: Question, answer: string): Said => {
  const options = question.options.length === 0 ? [] : [`Options: ${question.options.join('; ')}`];
  const recommended = question.recommended === null ? [] : [`Recommended: ${question.recommended}`];
  return { asked: [question.text, ...options, ...recommended].join('\n'), about: question.slots, answer };
};

/** The id a chunk of the draft is replied to under: its place in the draft, counting from 1. */
const chunkId = (chunk: number): string => `chunk-${chunk + 1}`;

/**
 * The draft's items a correction names, such as `D3` or `S1`, each once, in the order it names
 * them: an ID of any section the draft call writes items in. A Map part's `M` isn't among them,
 * since no draft has one yet.
 */
const itemsIn = (text: string): readonly string[] => [...new Set(text.match(/\b[PCSDTQI][1-9]\d*\b/g) ?? [])];

/** Takes one event onto the session through the core, and appends the entry it adds. */
const take = async (context: Context, session: Session, event: Event): Promise<Read<Session>> => {
  // Include model and check time in the milestones people wait for.
  const stamp = event.kind === 'drafted' || event.kind === 'accepted'
    ? { ...context.stamp, at: context.now() }
    : context.stamp;
  const taken = turn(session, event, stamp);
  if (!taken.ok) {
    return taken;
  }
  // A model can take minutes, and an entry added after another client's would leave a log that can't replay.
  if (!(await context.store.holds(session.entries.length))) {
    return refused('Another storyboard turn moved this session on, so nothing was added. Run storyboard status to see where it is.');
  }
  const appended = await context.store.append(taken.value.entry);
  return appended.ok ? { ok: true, value: taken.value.session } : appended;
};

/** Why a round's answers can't be taken when some say nothing: which, that an answer needs words, and that the round still waits. */
const wordless = (ids: readonly string[], questions: readonly Question[]): string =>
  `${ids.length === 1 ? 'the answer to' : 'the answers to'} ${ids.join(', ')} ${ids.length === 1 ? 'says' : 'say'} nothing: an answer needs words, so nothing was taken, and the same questions are still waiting: ${questions.map((each) => each.id).join(', ')}`;

/** Reads the person's answers to the waiting round into slot updates, and takes them. None is read or logged when one says nothing. */
const answer = async (
  context: Context,
  session: Session,
  questions: readonly Question[],
  answers: readonly (readonly [string, string])[],
): Promise<Read<Session>> => {
  const said: Said[] = [];
  for (const [id, text] of answers) {
    const question = questions.find((each) => each.id === id);
    if (question === undefined) {
      return refused(`the question "${id}" isn't waiting for an answer: the questions waiting are ${questions.map((each) => each.id).join(', ')}`);
    }
    said.push(saidOf(question, text));
  }
  const empty = answers.filter(([, text]) => saysNothing(text)).map(([id]) => id);
  if (empty.length > 0) {
    return refused(wordless(empty, questions));
  }
  if (session.brief.size === null) {
    // Preserve the original answer in the log. Explicit --from choices are additional evidence.
    for (const item of confirmedOf(session)) {
      said.unshift({ asked: 'Previously confirmed project rule, subject to the following answers', about: [], answer: item.text });
    }
  }
  context.progress?.('Reading your answers…');
  const updates = await context.models.interpret({ slots: viewsOf(context, session.brief), said });
  if (!updates.ok) {
    return updates;
  }
  return take(context, session, { kind: 'answered', answers: answers.map(([question, text]) => ({ question, text })), updates: updates.value });
};

/** The chunk a reply to the playback is about: the one being played, or at the accept the last one played. */
const chunkNow = (session: Session): { readonly chunk: number; readonly text: string } | undefined => {
  const { next, phase } = session;
  if (next.kind === 'play') {
    return next;
  }
  const chunk = next.kind === 'accept' ? phase.draft?.play.at(-1) : undefined;
  return chunk === undefined ? undefined : { chunk, text: phase.draft?.chunks[chunk] ?? '' };
};

/** Takes the person's reply to a chunk: a pass when it's blank, and otherwise a correction, read into the slots it touches. */
const reply = async (context: Context, session: Session, answers: readonly (readonly [string, string])[]): Promise<Read<Session>> => {
  const now = chunkNow(session);
  const id = now === undefined ? '' : chunkId(now.chunk);
  const [only, ...more] = answers;
  if (now === undefined || only === undefined || only[0] !== id || more.length > 0) {
    return refused(`a reply to the playback goes under the id of the chunk being played, ${id}, and nothing else: this was ${answers.map(([key]) => key).join(', ')}`);
  }
  const text = only[1];
  if (text.trim() === '') {
    return session.next.kind === 'play' ? take(context, session, { kind: 'passed' }) : { ok: true, value: session };
  }
  context.progress?.('Applying your correction…');
  const updates = await context.models.interpret({ slots: viewsOf(context, session.brief), said: [{ asked: now.text, about: [], answer: text }] });
  if (!updates.ok) {
    return updates;
  }
  return take(context, session, { kind: 'corrected', text, items: itemsIn(text), updates: updates.value });
};

/** Takes what the person said: answers to the waiting round, or a reply to the playback. */
const hear = async (context: Context, session: Session): Promise<Read<Session>> => {
  const { next } = session;
  const answers = Object.entries(context.request.answers);
  if (next.kind === 'play' || next.kind === 'accept') {
    return answers.length === 0 ? { ok: true, value: session } : reply(context, session, answers);
  }
  const given = answers.filter(([, text]) => text.trim() !== '');
  if (given.length === 0) {
    return { ok: true, value: session };
  }
  if (next.kind === 'research' && given.length === 1 && given[0]?.[0] === 'frame') {
    const text = given[0][1];
    if (saysNothing(text)) {
      return refused('A correction to the brief needs words.');
    }
    context.progress?.('Updating the brief…');
    const updates = await context.models.interpret({
      slots: viewsOf(context, session.brief),
      said: [{ asked: snapshot(session.brief), about: [], answer: text }],
    });
    if (!updates.ok) {
      return updates;
    }
    if (!updates.value.length) {
      return refused('That left the brief unchanged. Say which detail to change, or continue.');
    }
    return take(context, session, { kind: 'reframed', text, updates: updates.value });
  }
  if (next.kind !== 'answer') {
    return refused(`no questions are waiting for answers, so these can't be taken: ${given.map(([id]) => id).join(', ')}`);
  }
  return answer(context, session, next.questions, given);
};

/** A phrased question as it's asked: its id, and the source of each finding it raises after its text, so the person can look. */
const askedOf = (context: Context, brief: Brief, lens: string, { findings, text, ...question }: Phrased): Question => {
  const sources = brief.findings.filter((finding) => findings.includes(finding.id)).map((finding) => finding.source);
  return {
    id: `${question.slots[0] ?? lens}-${context.stamp.call}`,
    ...question,
    text: sources.length === 0 ? text : `${text} (source: ${sources.join(', ')})`,
    ...(findings.length === 0 ? {} : { findings }),
  };
};

/** Phrases the scheduler's round from its lens's bank, each question's id its first slot and the call. */
const phrase = async (context: Context, session: Session, next: Extract<Next, { kind: 'ask' }>): Promise<Read<Event>> => {
  const lens = context.lenses.find((each) => each.name === next.lens);
  const bank = (lens?.questions ?? []).filter((question) => question.kind !== 'intake' && question.slots.some((slot) => next.slots.includes(slot)));
  const phrased = await context.models.phrase({
    round: next.slots,
    slots: viewsOf(context, session.brief),
    bank,
    asked: session.brief.questions.map((question) => question.text),
    findings: nextFindings(session.brief.findings, next.slots),
  });
  if (!phrased.ok) {
    return phrased;
  }
  return { ok: true, value: { kind: 'asked', questions: phrased.value.map((question) => askedOf(context, session.brief, next.lens, question)) } };
};

const confirmedOf = ({ entries }: Session) => entries[0]?.kind === 'asked' ? entries[0].confirmed ?? [] : [];

const quickSession = (session: Session): boolean => {
  const first = session.entries[0];
  return first?.kind === 'asked' && first.quick === true;
};

/** The event a model makes for what comes next, or null when it's the person's turn. */
const eventFor = async (context: Context, session: Session): Promise<Read<Event> | null> => {
  const { next } = session;
  switch (next.kind) {
    case 'intake': {
      const lens = context.lenses.find((each) => each.name === next.lens);
      let questions = lens === undefined ? [] : intakeQuestions(lens);
      let confirmed: readonly { source: string; text: string }[] = [];
      if (context.request.existing) {
        const survey = await readRepo(context.request.project);
        if (!survey.ok) {
          return survey;
        }
        const selected = confirmedSources(context.request.from ?? [], survey.value);
        if (!selected.ok) return selected;
        confirmed = selected.value;
        const saved = await context.store.save('sources.md', renderSurvey(survey.value));
        if (!saved.ok) {
          return saved;
        }
        const unconfirmed = survey.value.items.filter((item) => !confirmed.some((pick) => pick.source === item.source));
        questions = existingQuestions({ ...survey.value, items: unconfirmed }, questions);
        if (confirmed.length) {
          const rows = confirmed.map((pick) => `- ${pick.text} (${pick.source})`).join('\n');
          questions = questions.map((question, index) => index === 0
            ? { ...question, text: `Selected for the root plan\n${rows}\n\n${question.text}` }
            : question);
        }
      }
      return { ok: true, value: { kind: 'asked', questions, ...(confirmed.length ? { confirmed } : {}), ...(context.request.quick ? { quick: true } : {}) } };
    }
    case 'classify':
      context.progress?.(snapshot(session.brief, true));
      return classifyIntake(context.models, session.entries);
    case 'ask':
      context.progress?.(`Preparing questions about ${next.slots.map((id) => id.replaceAll('-', ' ')).join(', ')}…`);
      return phrase(context, session, next);
    case 'research':
      if (context.request.skipResearch) {
        return { ok: true, value: { kind: 'researched', findings: [], notes: ['Skipped web research.'] } };
      }
      if (context.researchNow) context.progress?.('Looking on the web, which takes a few minutes…');
      return context.researchNow
        ? {
            ok: true,
            value: await research(context.models, context.stamp.at.slice(0, 10), viewsOf(context, session.brief), session.slots.filter((slot) => slot.found === true), context.request.methods),
          }
        : null;
    case 'draft':
      context.progress?.(next.previous === null ? 'Drafting keyframes.md…' : 'Checking what changed…');
      return draftPlan({ models: context.models, store: context.store, name: context.request.slug, lenses: context.lenses, confirmed: confirmedOf(session) }, session.brief, { ...next, quick: quickSession(session) });
    default:
      return null;
  }
};

const DONE: Read<Event> = { ok: true, value: { kind: 'done' } };

/** Whether "done" can come now: at a round waiting for answers, one about to be phrased, or research about to run. */
const doneNow = (session: Session): boolean => ['answer', 'ask', 'research'].includes(session.next.kind);

/** Carries the session on until it's the person's turn, taking "done" at the first point it can come. */
const carry = async (context: Context, start: Session): Promise<Read<Session>> => {
  let session = start;
  let done = context.request.done;
  for (;;) {
    const due = (done || (quickSession(session) && session.brief.size !== null)) && doneNow(session);
    const event = due ? DONE : await eventFor(context, session);
    if (event === null) {
      return { ok: true, value: session };
    }
    const taken = event.ok ? await take(context, session, event.value) : event;
    if (!taken.ok) {
      return taken;
    }
    done = done && !due;
    if (event.ok && event.value.kind === 'researched') {
      for (const note of event.value.notes) context.progress?.(note);
    }
    session = taken.value;
  }
};

/** The lens a question asks about, by its first slot. */
const lensOf = (brief: Brief, question: Question | undefined): string =>
  brief.slots.find((state) => state.slot.id === question?.slots[0])?.slot.lens ?? '';

/** What a session waiting on the person shows them. */
const shownOf = (context: Context, session: Session): Read<Shown> => {
  const { next, brief, phase } = session;
  switch (next.kind) {
    case 'answer':
      return { ok: true, value: { kind: 'questions', lens: lensOf(brief, next.questions[0]), questions: next.questions } };
    case 'play':
      return { ok: true, value: { kind: 'chunk', id: chunkId(next.chunk), place: next.chunk + 1, of: phase.draft?.chunks.length ?? 0, text: next.text } };
    case 'accept':
      return { ok: true, value: { kind: 'accept', id: chunkId(phase.draft?.play.at(-1) ?? 0) } };
    case 'accepted':
      return { ok: true, value: { kind: 'accepted', path: join(context.request.project, 'keyframes.md'), snippet: AGENT_SNIPPET } };
    case 'no-planner':
      return { ok: true, value: { kind: 'no-planner', message: NO_PLANNER, work: brief.work, size: brief.size } };
    case 'research':
      return { ok: true, value: { kind: 'research', message: `${snapshot(brief)}\n\n${RESEARCHING}` } };
    default:
      return refused(`the session stopped while waiting for ${next.kind}`);
  }
};

/** Accepts the draft when the playback has ended with nothing corrected and its check is clean, and logs it. */
const accept = async (context: Context, session: Session): Promise<Reached> => {
  if (session.next.kind !== 'accept' && session.next.kind !== 'accepted') {
    return { session, result: refused(`there's no draft to accept yet: the playback has to end with nothing corrected, and the session is at ${session.next.kind}`) };
  }
  const reviewed = await reviewedText(context.store, session.phase.draft?.plan, context.request.revision);
  if (!reviewed.ok) {
    return { session, result: { ok: true, value: { kind: 'refused', problem: reviewed.problem } } };
  }
  if (session.next.kind === 'accepted') {
    return { session, result: shownOf(context, session) };
  }
  context.progress?.('Checking the draft…');
  const accepted = await acceptPlan(context.store, session.entries.length, reviewed.value);
  if (!accepted.ok) {
    return { session, result: { ok: true, value: { kind: 'refused', problem: accepted.problem } } };
  }
  const taken = await take(context, session, { kind: 'accepted' });
  return taken.ok ? { session: taken.value, result: { ok: true, value: { kind: 'accepted', path: accepted.value, snippet: AGENT_SNIPPET } } } : { session, result: taken };
};

/** Takes what the person said, carries the session on until it's their turn again, and accepts when asked. */
const drive = async (context: Context, start: Session): Promise<Reached> => {
  if (context.request.accept) {
    if (context.request.done || context.request.skipResearch || Object.keys(context.request.answers).length > 0) {
      return { session: start, result: refused('Use --accept alone after reviewing the draft.') };
    }
    return accept(context, start);
  }
  if (context.request.done && start.brief.size === null && Object.values(context.request.answers).every((text) => text.trim() === '')) {
    return { session: start, result: refused("\"done\" can't come during intake: its answers come first") };
  }
  if (context.request.skipResearch && (start.next.kind !== 'research' || context.request.done || Object.keys(context.request.answers).length > 0)) {
    return { session: start, result: refused('Use --skip-research alone at the research checkpoint.') };
  }
  const heard = await hear(context, start);
  if (!heard.ok) {
    return { session: start, result: heard };
  }
  const carried = await carry(context, heard.value);
  if (!carried.ok) {
    return { session: heard.value, result: carried };
  }
  return { session: carried.value, result: shownOf(context, carried.value) };
};

/** Read the saved session without advancing it, contacting a model or writing a file. */
export const loadSession = async (request: Pick<Request, 'project' | 'slug'>): Promise<Read<{ store: Store; session: Session; lenses: readonly Lens[] }>> => {
  const lenses = await loadLenses(LENSES, ORDER);
  if (!lenses.ok) {
    return lenses;
  }
  const store = openStore(request.project, request.slug);
  if (!store.ok) {
    return store;
  }
  const plain = await store.value.plain();
  if (!plain.ok) {
    return plain;
  }
  const entries = await store.value.load();
  if (!entries.ok) {
    return fromFile('answers.jsonl', entries);
  }
  // The plan's pacing: four a round, six a lens with intake's uncounted, and the intent lens waits until the
  // frame's impact-3 slots are Clear. It's named here so a live run that over-asks the frame can drop the
  // threshold to Partial in one place (C9 (caps), D15 (clear-threshold)).
  const resumed = resume(
    lenses.value.flatMap((lens) => lens.slots),
    entries.value,
    PACING,
  );
  if (!resumed.ok) {
    return fromFile('answers.jsonl', resumed);
  }
  return { ok: true, value: { store: store.value, session: resumed.value, lenses: lenses.value } };
};

export const runTurn = async ({ models, now, progress }: Deps, request: Request): Promise<Read<Shown>> => {
  const loaded = await loadSession(request);
  if (!loaded.ok) {
    return loaded;
  }
  const { store, session: initial, lenses } = loaded.value;
  if (request.from?.length && initial.entries.length > 0) {
    return refused('Use --from when starting a new session. Resume this one without --from.');
  }
  if (request.quick && initial.entries.length && !quickSession(initial)) {
    return refused('This interview is already underway. Use --done to draft now, or --quick with a new session name.');
  }
  let answers = request.answers;
  const waiting = initial.next;
  if (waiting.kind === 'answer' && !request.accept && (!request.interactive || request.done)) {
    const pending = await savedRound(store, waiting.questions.map((q) => q.id));
    if (!pending.ok) return pending;
    if (request.done || Object.values(answers).some((text) => text.trim())) {
      answers = { ...pending.value, ...answers };
    } else if (!request.skipResearch) {
      const remaining = waiting.questions.filter((q) => !Object.hasOwn(pending.value, q.id));
      if (remaining.length && remaining.length < waiting.questions.length) {
        return { ok: true, value: { kind: 'questions', lens: lensOf(initial.brief, remaining[0]), questions: remaining } };
      }
    }
  }
  const context: Context = {
    progress,
    now,
    models,
    store,
    lenses,
    request: { ...request, answers },
    stamp: { call: initial.call + 1, at: now() },
    researchNow: initial.next.kind === 'research' && !request.waitForResearch && !Object.hasOwn(request.answers, 'frame'),
  };
  const { session, result } = await drive(context, initial);
  if (session.entries.length === 0) {
    return result;
  }
  if (waiting.kind === 'answer' && session.entries.length > initial.entries.length) {
    const cleared = await store.save('pending.json', '{}');
    if (!cleared.ok) return cleared;
  }
  const rendered = await store.render(session.brief);
  return rendered.ok ? result : rendered;
};
