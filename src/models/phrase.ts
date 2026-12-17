import type { Engine } from 'fascicle';
import { z } from 'zod';

import type { Question, Read } from '../brief/index.js';
import { ask, json, type Reach } from './call.js';
import { viewOf, type SlotView } from './inputs.js';

// `phrase` runs on the frontier model: the core picked this round's slots, and it phrases one to
// four questions about them, starting from each slot's bank questions and adapting them to what
// the person has said (D1 (interpreted-answers)). Every question after intake's recommends an
// answer, and a menu offers two to four options (C8 (broad-then-narrow)); the front end adds
// "something else" itself. The bank's options and its recommended answer show the shape of a good
// one, and the call writes its own for this work from what the brief holds, keeping the bank's
// word for word only where the brief says nothing that bears on them. The first live interview
// with research recommended "A file they write and keep editing" for what turned out to be a
// desktop avatar: that round was phrased over an empty brief, so there was nothing to adapt to,
// and for a slot like that the call takes the bank's open question over a menu of guesses and
// recommends plainly from the bank. No option is an answer its slot's "Clear when" line calls
// Partial, and the call is given that line with every slot: the same interview offered "It makes
// you smile and you start work right away" for done, a feeling the line calls Partial, and the
// person took it. An option may still fill only part of a slot, or leave a fork open. A question about decisions names a concrete fork the work
// faces, drawn from the brief, and offers its sides (D6 (concrete-forks)). A question about a slot
// research fills raises one finding, the most useful one not yet raised, and names it, so the core
// can hold every finding to being raised once.

const SYSTEM = `storyboard/phrase

You phrase the next round of a planning interview. You're given the slots this round asks about,
the question bank's questions for them, every slot the brief has with what it holds so far, and
the questions already asked.

Write one question for each of the round's slots, in the order given. Two slots can share one
question when a single question asks both naturally.

- Prefer a concrete walkthrough for vague success, a counterexample for vague limits and
  a trade-off between actual features for priorities. Reuse an answer across slots whenever
  one choice settles both. Ask for a small example someone can recall, with no preamble.
- Start from the bank's questions for the slot, and adapt the one that fits best to what the
  person has said: their project, their people, their words. Never ask for what the brief already
  holds, and never ask a question already asked.
- The bank shows the shape of a good question and a good answer, not the words to use. Its
  options and its recommended answer are examples: they aren't the answers to give. Write each
  menu's options, and each recommendation, for this person's work, from what the brief holds
  about it and in its words. Never hand back the bank's recommendation when the brief says
  something that bears on it: adapt it to the brief. Keep a bank option or recommendation word
  for word only when the brief says nothing that bears on it. Then don't pretend it does: adapt
  the bank's open question for the slot, when it has one, over a menu of guesses, and recommend
  plainly from the bank.
- Keep the kind of the bank question you adapt. An open question has no options. A menu has two
  to four options, each a whole answer, short and distinct. Never offer an answer the slot's
  "clear when" line calls partial, such as a feeling where it asks for something someone could
  see happen. Never add "something else" or "other": the person can always answer in their own
  words.
- Every question recommends an answer. On a menu it's one of the options, written the same way.
  When the question is about the person's world, recommend the likeliest answer for this work,
  for them to confirm. When it asks them to make a call, recommend the safest default for this
  work: the one that commits the plan to the least.
- A question about decisions names a concrete fork the work faces, drawn from what the brief holds
  about it: its parts, its people, what it makes, what it must never do. Offer the fork's sides as
  the options, each a whole answer, with one option to leave it open, and recommend the side the
  brief leans to, or leaving it open when it leans nowhere. Never ask what has been decided: name
  the fork.
- Each research slot gets its own question about the strongest remaining finding, supplied
  with its source. Name the finding and ask about the choice it could change. For a method,
  explain the practical benefit or limitation in plain language and ask whether it is worth
  trying in this project. Give the finding's id in "findings". Never put its
  URL in the question: storyboard adds the source itself. A question about a slot with no
  findings raises none.
- A question asks one thing, in one sentence, with nothing before it.

Reply with only the JSON object.`;

/** The schema for the findings a question raises: the ids of the findings given, or none when none were. */
const raising = (ids: readonly string[]) =>
  (ids.length === 0 ? z.array(z.string()).max(0) : z.array(z.enum(ids)))
    .default([])
    .describe("The ids of the findings it's about: one when it asks about a slot with findings, and none otherwise.");

/** A question as the phrase step writes it: the round's slots it asks about, how it asks, and the findings it raises. */
const question = (slots: readonly string[], findings: readonly string[]) =>
  z.object({
    slots: z.array(z.enum(slots)).min(1).describe('The slots it asks about, from this round.'),
    findings: raising(findings),
    kind: z.enum(['open', 'menu']).describe("The kind of the bank question it's adapted from."),
    text: z.string().regex(/\S/).describe('The question, in one sentence.'),
    options: z.array(z.string().regex(/\S/)).max(4).describe("Two to four for a menu, written for this work, the bank's own only when the brief says nothing that bears on them, and none for an open question."),
    recommended: z
      .string()
      .regex(/\S/)
      .describe(
        "The answer it recommends for this work, adapted from the brief: the bank's own only when the brief says nothing that bears on it. On a menu, one of its options, written the same way.",
      ),
  });

/** Why a phrased question breaks the rules of its kind, or undefined when it keeps them. */
const kindProblem = ({ kind, options, recommended }: z.infer<ReturnType<typeof question>>): string | undefined => {
  if (kind === 'open') {
    return options.length === 0 ? undefined : `is open, and it has ${options.length} options`;
  }
  if (options.length < 2) {
    return `is a menu of ${options.length} options, and a menu has two to four`;
  }
  return options.includes(recommended) ? undefined : `recommends "${recommended}", which isn't one of its options`;
};

/** Why a round's questions don't raise their findings as they should: one each about a slot with findings, on its own slots, never twice. */
const raisingProblem = (questions: readonly z.infer<ReturnType<typeof question>>[], findings: readonly FindingView[]): string | undefined => {
  const raised = questions.flatMap((each) => each.findings);
  const twice = raised.find((id, index) => raised.indexOf(id) !== index);
  if (twice !== undefined) {
    return `two questions raise the finding "${twice}", and a finding is raised once`;
  }
  for (const each of questions) {
    const about = findings.filter((finding) => each.slots.includes(finding.slot));
    const stray = each.findings.find((id) => !about.some((finding) => finding.id === id));
    if (stray !== undefined) {
      return `the question "${each.text}" raises the finding "${stray}", which bears on none of its slots`;
    }
    if (about.length > 0 && each.findings.length !== 1) {
      return `the question "${each.text}" asks about a slot with findings, and raises ${each.findings.length} of them, where it raises one`;
    }
    if (new Set(about.map((finding) => finding.slot)).size > 1) {
      return `the question "${each.text}" combines findings from different slots`;
    }
  }
  return undefined;
};

/** The schema for a round about the slots `slots`, with `findings` to raise: one to four questions, none asking about a slot twice. */
const roundFor = (slots: readonly string[], findings: readonly FindingView[]) =>
  z
    .object({
      questions: z
        .array(
          question(
            slots,
            findings.map((finding) => finding.id),
          ),
        )
        .min(1)
        .max(Math.min(4, Math.max(1, slots.length)))
        .describe("The round's questions, one for each slot or fewer."),
    })
    .superRefine(({ questions }, context) => {
      for (const [index, each] of questions.entries()) {
        const problem = kindProblem(each);
        if (problem !== undefined) {
          context.addIssue({ code: 'custom', path: ['questions', index], message: `the question ${problem}` });
        }
      }
      const asked = questions.flatMap((each) => each.slots);
      const twice = asked.find((id, index) => asked.indexOf(id) !== index);
      if (twice !== undefined) {
        context.addIssue({ code: 'custom', path: ['questions'], message: `two questions ask about "${twice}", and a round asks one question a slot` });
      }
      const problem = raisingProblem(questions, findings);
      if (problem !== undefined) {
        context.addIssue({ code: 'custom', path: ['questions'], message: problem });
      }
    });

/** A research finding not yet raised, as `phrase` is given it. */
export type FindingView = { readonly id: string; readonly slot: string; readonly text: string; readonly source: string };

/** A question in a lens's bank, as `phrase` is given it. */
export type BankQuestion = {
  readonly id: string;
  readonly kind: 'intake' | 'open' | 'menu';
  readonly slots: readonly string[];
  readonly text: string;
  readonly options: readonly string[];
  readonly recommended: string | null;
};

/** What `phrase` is given: the round's slots, their bank questions, the brief, and what's been asked. */
export type Phrasing = {
  /** The slots to ask about, highest score first, as the scheduler picked them. */
  readonly round: readonly string[];
  /** Every slot the brief has, for what's known so far. */
  readonly slots: readonly SlotView[];
  /** The bank's questions about the round's slots. */
  readonly bank: readonly BankQuestion[];
  /** Every question asked so far, as it was phrased. */
  readonly asked: readonly string[];
  /** The findings about the round's slots not yet raised, and none for a round about slots research doesn't fill. */
  readonly findings: readonly FindingView[];
};

/** A question as `phrase` writes it, which the wiring gives an id before it's asked. */
export type Phrased = Omit<Question, 'id' | 'recommended' | 'findings'> & {
  readonly recommended: string;
  /** The findings it raises, by id, and none for a question about a slot research doesn't fill. */
  readonly findings: readonly string[];
};

/** The user message: the round, its bank questions, the brief and what's been asked. */
const promptOf = ({ round, slots, bank, asked, findings }: Phrasing): string =>
  [
    `This round asks about these slots, in this order: ${round.join(', ')}.`,
    "The bank's questions about them, as JSON:",
    json(bank.filter((each) => each.kind !== 'intake')),
    'Every slot the brief has, as JSON, with what it holds so far:',
    json(slots.map(viewOf)),
    'The questions already asked, as JSON:',
    json(asked),
    ...(findings.length === 0 ? [] : ['What research found about the round\'s slots, not yet raised, as JSON:', json(findings)]),
  ].join('\n\n');

/** The `phrase` call, on the frontier model `reach` names. */
export const phraseOn =
  (engine: Engine, reach: Reach) =>
  async (input: Phrasing): Promise<Read<readonly Phrased[]>> => {
    const read = await ask({ engine, ...reach, id: 'phrase', system: SYSTEM, schema: roundFor(input.round, input.findings) }, promptOf(input));
    return read.ok
      ? { ok: true, value: read.value.questions.map(({ slots, text, options, recommended, findings }) => ({ slots, text, options, recommended, findings })) }
      : read;
  };
