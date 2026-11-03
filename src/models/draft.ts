import type { Engine } from 'fascicle';
import { z } from 'zod';

import type { Draft } from '../emit/index.js';
import type { Read } from '../brief/index.js';
import { ask, json, type Reach } from './call.js';
import { viewOf, type SlotView, type Size, type Work } from './inputs.js';

// `draft` runs on the frontier model: it writes the plan's Intent as prose and every other item as
// data, and the core's emitter writes the file (D2 (draft-as-data)). It's given the open slots the
// interview asked about, each with the questions asked about it and what each recommended, and an
// open slot comes back as one question at most, naming the asked question whose recommendation is
// its lean, or none. The wiring takes the lean's words from that question, so a lean is what the
// question it answers recommended and never the model's guess (C5 (open-not-guessed), D8
// (lean-from-question), D9 (unasked-stays-open)). A redraft gets the draft before it, the
// corrections made on it word for word, and what `keyframes check` found (D4 (clean-to-accept), D19
// (corrections-as-entries)).

/** An item the model drafts, as the emitter takes it. */
type Item = Draft['items'][number];

const SECTIONS = ['principles', 'constraints', 'decisions', 'taste', 'questions', 'ideas'] as const satisfies readonly Item['section'][];

const SYSTEM = `storyboard/draft

You draft a plan, keyframes.md, from the brief a planning interview built. Each of the brief's
slots lands in one section of the plan. You write the Intent as prose and every other item as
data, and storyboard writes the file.

- The Intent comes from the slots that land in the Intent: what the work is and who it's for, what
  someone makes with it, the problem as it stands today, what done looks like, what it isn't, and
  the appetite. Name what someone makes and what it isn't only when the person said.
- Each other slot's statements become items in the section it lands in. A no-go is a constraint.
- Draft only from what the brief holds. Every item says what the person said or confirmed, in
  their words where they had good ones. Never add an item the brief doesn't hold.
- An open slot is one that isn't clear. You're given the open slots the interview asked about,
  each with the questions asked about it and what each recommended. Give one a question in "open"
  only when something the person said left it unsettled, asking what it still needs, and never
  give one to a slot you weren't given. Its statements that already make a whole item may be
  drafted as items, but never as a decision without its why.
- An open question's "from" names the asked question whose recommended answer answers it, and
  storyboard puts that answer beside it, word for word, as its lean. When none of them answers
  what you ask, "from" is null and it has no lean. Never write a lean yourself.
- Follow the rubric: what a good item holds, the budgets the plan stays inside, and the defaults
  to steer away from.
- On a redraft you're given the draft before it and the person's corrections, word for word.
  Apply every correction, and leave everything they didn't correct as it was. When you're given
  findings from keyframes check, fix each one.

Reply with only the JSON object.`;

/** Text with something in it besides spaces. */
const text = z.string().regex(/\S/);

/** A short name, which the emitter makes a slug. */
const slug = text.describe('A short name for it, a few lowercase words joined by hyphens, such as "no-telemetry".');

const item = z.object({
  section: z.enum(SECTIONS).describe('The section it goes in.'),
  slug,
  text: text.describe('The item, in a sentence or two and under 60 words.'),
  because: text.nullable().describe('Why: required on a decision, and on any other item only when the person said why. Null otherwise.'),
});

/** The schema for a draft whose open slots are `open`: each one asked about at most once, its lean from a question asked about it. */
const draftFor = (open: Drafting['open']) =>
  z
    .object({
      intent: text.describe('The Intent, as prose with no heading: three short paragraphs at most, a blank line between them.'),
      items: z.array(item).describe('Every other item, in the order it should appear in its section.'),
      open: z
        .array(
          z.object({
            slot: z.enum(open.map((each) => each.slot)).describe("The open slot's id."),
            slug,
            text: text.describe('The question, in one sentence, with no lean.'),
            from: z
              .string()
              .nullable()
              .describe("The id of the question asked about this slot whose recommended answer answers this question, which becomes its lean; null when none does."),
          }),
        )
        .describe('At most one question for each open slot, and one only where something the person said left it unsettled.'),
    })
    .superRefine((drafted, context) => {
      for (const [index, each] of drafted.items.entries()) {
        if (each.section === 'decisions' && each.because === null) {
          context.addIssue({ code: 'custom', path: ['items', index, 'because'], message: `the decision "${each.slug}" doesn't say why` });
        }
      }
      const slots = drafted.open.map((each) => each.slot);
      const twice = slots.find((id, index) => slots.indexOf(id) !== index);
      if (twice !== undefined) {
        context.addIssue({ code: 'custom', path: ['open'], message: `the open slot "${twice}" has two questions, and each open slot has one at most` });
      }
      for (const [index, { slot, from }] of drafted.open.entries()) {
        const asked = open.find((each) => each.slot === slot)?.asked ?? [];
        if (from !== null && !asked.some((question) => question.id === from)) {
          context.addIssue({ code: 'custom', path: ['open', index, 'from'], message: `the question "${from}" wasn't asked about the open slot "${slot}"` });
        }
      }
    });

/** One of `keyframes check`'s findings on the draft before, as `draft` is given it. */
type Finding = {
  readonly line: number;
  readonly severity: 'error' | 'warning' | 'note';
  readonly code: string;
  readonly message: string;
};

/** A correction made in playback, word for word, with the chunk it was made on. */
type Correction = {
  /** The chunk's text, as the person was shown it. */
  readonly chunk: string;
  readonly text: string;
  /** The draft's items it names, such as `D3`. */
  readonly items: readonly string[];
};

/** A question the interview asked about an open slot: its id, its text, and what it recommended, which is nothing for intake's. */
type Asked = { readonly id: string; readonly text: string; readonly recommended: string | null };

/** What `draft` is given: the brief, its open slots, the rubric, and for a redraft what came before. */
export type Drafting = {
  readonly work: Work | null;
  readonly size: Size | null;
  /** Every slot the brief has, with the section it lands in. */
  readonly slots: readonly (SlotView & { readonly lands: string })[];
  /** The open slots a question asked about, each with those questions: each may come back as one question. */
  readonly open: readonly { readonly slot: string; readonly asked: readonly Asked[] }[];
  /** The lenses' rubrics, in the lenses' order. */
  readonly rubric: string;
  /** The draft before, as emitted, or null for a first draft. */
  readonly previous: string | null;
  readonly corrections: readonly Correction[];
  readonly findings: readonly Finding[];
};

/** A draft as the model writes it: the emitter's draft, but with no name, and each open question naming the asked question its lean comes from, or null. */
export type Drafted = {
  readonly intent: string;
  readonly items: readonly Item[];
  readonly open: readonly { readonly slot: string; readonly slug: string; readonly text: string; readonly from: string | null }[];
};

/** The user message: the rubric, the work and its slots, the open slots, then what came before. */
const promptOf = ({ work, size, slots, open, rubric, previous, corrections, findings }: Drafting): string =>
  [
    'The rubric:',
    rubric.trim(),
    `The work: ${work ?? 'not classified'}, ${size ?? 'of no size yet'}.`,
    'The brief, as JSON: every slot, the section it lands in, its status and what it holds.',
    json(slots.map((slot) => ({ ...viewOf(slot), 'lands in': slot.lands }))),
    ...(open.length === 0
      ? ['No slot the interview asked about is open.']
      : ['The open slots the interview asked about, each with the questions asked about it and what each recommended, as JSON:', json(open)]),
    ...(previous === null ? [] : ['The draft before this one:', previous.trim()]),
    ...(corrections.length === 0 ? [] : ["The person's corrections to it, word for word, as JSON:", json(corrections)]),
    ...(findings.length === 0 ? [] : ['What keyframes check found in it, as JSON:', json(findings)]),
  ].join('\n\n');

/** The most tokens a draft may take: a plan inside keyframes' 2000 words, as JSON, with room to spare. */
const TOKENS = 16_000;

/** The `draft` call, on the frontier model `reach` names. */
export const draftOn =
  (engine: Engine, reach: Reach) =>
  (input: Drafting): Promise<Read<Drafted>> => {
    return ask({ engine, ...reach, id: 'draft', system: SYSTEM, schema: draftFor(input.open), max_tokens: TOKENS }, promptOf(input));
  };
