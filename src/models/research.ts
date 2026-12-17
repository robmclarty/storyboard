import type { Engine } from 'fascicle';
import { z } from 'zod';

import type { Read } from '../brief/index.js';
import { ask, json, type Reach } from './call.js';
import { viewOf, type SlotView } from './inputs.js';

// `research` runs on the frontier model with the web's tools: it reads the frame the person gave,
// looks outward for what bears on it, and gives back what it found, each finding with the URL it
// came from and the slot it bears on. It reads the web and never the project, so the draft stays
// blind (C10 (draft-blind)). Search is for what the model's own training can't know, what's new
// in the world since, so it's given today's date and prefers the newest pages and the thing's own. So far it runs only on the claude CLI, whose own `WebSearch` and
// `WebFetch` it's allowed; on another provider it refuses before it calls, and the wiring records
// why (D21 (frontier-provider)).

/** What a lens of research looks for. */
const FOCUS = {
  competitive:
    'Who already solves this problem, for these people or people like them: tools, products, open-source projects and services. For each, how it solves the problem, and where the idea the person described differs from it or overlaps with it.',
  academic:
    'Find practical methods or algorithms in primary research papers and field studies. Explain the result in plain language, what might be worth trying within this project’s limits and where the evidence might not apply. Use the original study as the source. Skip generic advice.',
} as const;

/** A finding that could change the scope comes before one that could change how the work gets done. */
const IMPACT = ['scope', 'approach', 'detail'] as const;

/** A lens of research, by what it looks for. */
export type Focus = keyof typeof FOCUS;

const SYSTEM = `storyboard/research

You look outward for a planning interview, before anything is drafted. You're given what the
person has said about the work so far, and the slots your findings may bear on. You're also told
what to look for.

- Search the web for it, and read the pages that look most useful. Use at most six searches and
  ten fetches.
- You're searching to find what's new: what exists today, which your own training may not know.
  Prefer the newest pages, from the last year or two, and the thing's own site, docs or repo over
  an article about it. Never give a finding from memory alone, and never one that looks gone:
  discontinued, archived or not updated in years, unless it's still the closest thing there is,
  and then say so.
- When a page shows its date, or the thing its latest release, say it in the finding.
- Give back at most five distinct findings. Judge each by the decision it could change for
  this person. Use "scope" if it could change what to build or whether to build at all,
  "approach" if it changes how to meet a stated need or limit, and "detail" for a smaller
  improvement. Within a group put the closest fit to the person's use and limits first.
  Popularity alone carries no weight.
- Each finding says what the thing is, by its name, and how it bears on the person's idea, in a
  sentence or two: how it does what they described, and where it differs.
- Each finding gives the URL of the page you found it on, as you saw it, and the slot it bears on.
  Never make up a URL, and never give a finding you have no page for.
- The person's own work, as they described it, isn't a finding.
- When you find nothing worth their time, give no findings. That is a good answer.

Reply with only the JSON object.`;

/** A web address, with no spaces. */
const SOURCE = /^https?:\/\/\S+$/;

/** The schema for findings about the slots `ids`: five at most, each with its source. */
const findingsFor = (ids: readonly string[]) =>
  z.object({
    findings: z
      .array(
        z.object({
          slot: z.enum(ids).describe('The slot it bears on.'),
          impact: z.enum(IMPACT).describe('The largest change the evidence warrants for this project.'),
          text: z.string().regex(/\S/).describe('What was found, by its name, and how it bears on the idea, in a sentence or two.'),
          source: z.string().regex(SOURCE, 'a source is a web address').describe('The URL of the page it was found on.'),
        }),
      )
      .max(5)
      .describe('The findings, most useful first, or none.'),
  });

/** A slot research may fill: its id and what it holds. */
type Target = { readonly id: string; readonly holds: string };

/** What `research` is given: what to look for, what the person has said, and the slots its findings bear on. */
export type Researching = {
  readonly focus: Focus;
  /** Today's date, as the turn is stamped, so the model can tell what's recent. */
  readonly today: string;
  /** What the brief holds so far: the slots the person has said something about. */
  readonly slots: readonly SlotView[];
  readonly targets: readonly Target[];
};

/** A finding as `research` gives it, which the wiring gives an id before it's logged. */
export type Found = { readonly slot: string; readonly text: string; readonly source: string };

/** The user message: what to look for, the brief, and the slots its findings bear on. */
const promptOf = ({ focus, today, slots, targets }: Researching): string =>
  [
    `Today is ${today}.`,
    `Look for this: ${FOCUS[focus]}`,
    'What the person has said about the work, as JSON:',
    json(slots.map(viewOf)),
    'The slots a finding may bear on, as JSON:',
    json(targets),
  ].join('\n\n');

/** The `research` call, on the frontier model `reach` names, with the web's tools on the claude CLI and nowhere else yet. */
export const researchOn =
  (engine: Engine, reach: Reach) =>
  async (input: Researching): Promise<Read<readonly Found[]>> => {
    if (reach.provider !== 'claude_cli') {
      return { ok: false, problem: `research, on the ${reach.provider} provider: web research runs only on the claude CLI so far` };
    }
    const schema = findingsFor(input.targets.map((target) => target.id));
    const read = await ask({ engine, ...reach, id: 'research', system: SYSTEM, schema, web: true }, promptOf(input));
    if (!read.ok) {
      return read;
    }
    // Preserve the model's order within each group. The order goes into the log, so a later
    // turn needn't ask another model to compare the findings or repeat this step.
    const ranked = read.value.findings.toSorted((a, b) => IMPACT.indexOf(a.impact) - IMPACT.indexOf(b.impact));
    return { ok: true, value: ranked.map(({ slot, text, source }) => ({ slot, text, source })) };
  };
