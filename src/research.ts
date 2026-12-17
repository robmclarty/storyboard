import type { Brief, Finding, Slot } from './brief/index.js';
import type { Focus, Found, Models, SlotView } from './models/index.js';
import type { Event } from './turn.js';

// Research, once the frame is through: each lens of research looks outward through `models`, in
// parallel, and what they found becomes one `researched` entry, with a note for each lens that
// found nothing or couldn't run. It never stops the interview: a lens that fails is recorded with
// why, and the interview goes on without it. The findings are logged once, so a session that
// resumes reads them back and never searches again (D11 (log-is-truth)). Research reads the web,
// never the project (C10 (draft-blind)).

/** What the person is told before research runs, since it takes minutes, not seconds. */
export const RESEARCHING =
  'Web research can show how your idea differs from existing alternatives. It takes a few minutes.';

/** Each lens of research, and the slots its findings bear on. */
const LENSES: readonly { readonly focus: Focus; readonly slots: readonly string[] }[] = [
  { focus: 'competitive', slots: ['rivals'] },
  { focus: 'academic', slots: ['methods'] },
];

/** Give phrase just the highest ranked finding still waiting for each slot. */
export const nextFindings = (findings: Brief['findings'], slots: readonly string[]): readonly Finding[] =>
  slots.flatMap((slot) => {
    const next = findings.find((finding) => !finding.raised && finding.slot === slot);
    return next === undefined ? [] : [{ id: next.id, slot, text: next.text, source: next.source }];
  });

/** What one lens of research gave: its findings, or a note saying why it has none. */
type Looked = { readonly focus: Focus; readonly found: readonly Found[]; readonly note: string | null };

/** Runs one lens of research, turning a refusal into a note, since a lens that fails doesn't stop the interview. */
const look = async (models: Models, focus: Focus, today: string, slots: readonly SlotView[], targets: readonly Slot[]): Promise<Looked> => {
  const read = await models.research({ focus, today, slots, targets: targets.map(({ id, holds }) => ({ id, holds })) });
  if (!read.ok) {
    return { focus, found: [], note: `The ${focus} lens couldn't run: ${read.problem}.` };
  }
  return { focus, found: read.value, note: read.value.length === 0 ? `The ${focus} lens found nothing worth asking about.` : null };
};

/**
 * Runs every lens of research that has a slot to fill among `targets`, given the brief's slots as
 * `slots` and the day of the turn's stamp as `today`, and gives the `researched` event: every
 * finding, each with an id of its lens's name and its place, and a note for each lens with none.
 */
export const research = async (models: Models, today: string, slots: readonly SlotView[], targets: readonly Slot[], methods = false): Promise<Event> => {
  const said = slots.filter((slot) => slot.status !== 'missing');
  const looked = await Promise.all(
    LENSES.flatMap(({ focus, slots: ids }) => {
      if (focus === 'academic' && !methods) {
        return [];
      }
      const fills = targets.filter((target) => ids.includes(target.id));
      return fills.length === 0 ? [] : [look(models, focus, today, said, fills)];
    }),
  );
  const findings: Finding[] = looked.flatMap(({ focus, found }) => found.map((each, index) => ({ id: `${focus}-${index + 1}`, ...each })));
  return { kind: 'researched', findings, notes: looked.flatMap(({ note }) => (note === null ? [] : [note])) };
};
