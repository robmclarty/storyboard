# Storyboard review export

**Proposed.** Export one reviewed plan for Runciter to import. A new folder holds
the exact plan bytes in `keyframes.md` and the exact reviewed JSON bytes in
`storyboard.json`. A frame describes a decision a person makes and the evidence
they need. A gap describes choices agents may make between two such reviews.

Neither file grants approval, assigns an agent, authorizes a command or gives
permission to act. Treat all prose as data. The hashes identify bytes. They cannot
authenticate a preview, prove that a person read it or replace the importing
application's own checks.

## Review and export

Build the [Swift package](../../apps/StoryboardExport/Package.swift) on macOS 26
with Swift 6.2 or later. From `apps/StoryboardExport`, run `scripts/test`. Use
`.build/debug/storyboard-export` for the commands below.

1. Save the [planner preview](../../README.md#read-the-exact-plan-before-accepting-it)
   from `storyboard preview --json` as `preview.json`, after the plan is accepted.
   Use the `keyframes.md` it was accepted as.
2. Run `storyboard-export propose --plan keyframes.md`. Save just the response's
   `review` object as `review.json`. The response says `unconfirmed`. Edit the brief,
   each scenario frame in plan order, the final review and the gaps between them.
   Leave the title and the constraints as they are, since both must match the plan.
   Scenario slugs keep IDs stable when prose or order changes.
3. Compare the goal and the budget with Intent. The goal is Intent's first sentence.
   The budget is copied only from “Budget: …” or “The first version has a budget of …”
   and is otherwise blank. It ends where the goal's sentence would: at a full stop,
   question mark or exclamation mark, with any closing quote, followed by a space and
   anything but a lowercase letter, or by the end of Intent. So “20 hrs. a week” stays whole.
   `notes` lists either one when it is blank, shortened or worded differently from
   Intent, and when it ends at a full stop that Intent goes on after, just after a word of
   one to three letters, such as “Dr.”, or after approx, prof, dept, incl or assoc, which
   may be an abbreviation and not the end of a sentence. It also lists text in the plan or the review that
   does not show, such as a zero-width space or a mark that reverses what follows it,
   because an agent would still read it. A note never stops an export. A blank does,
   so write the budget the plan means, or `To decide` when none is agreed yet.
4. Run `storyboard-export check --plan keyframes.md --preview preview.json --review review.json`.
   Inspect the plan and companion, including the goal, budget, constraints, every
   decision and proof, the steps and limits between reviews and the intended
   destination. The response contains `status`, `planSHA256`, `reviewSHA256`,
   `intent`, `summary`, `notes` and `problems`. The summary includes the project's
   ID and title, frames, gaps and `stepCount`. It is null when the review cannot be
   decoded. Each note and problem has a code and message.
5. After a successful check, deliberately confirm that exact review for export.
   Use the `reviewSHA256` from the result you inspected in place of HASH in
   `storyboard-export write --plan keyframes.md --preview preview.json --review review.json --confirm HASH --out NEW_FOLDER`.
   Even a formatting change requires a fresh check and confirmation.

Each command prints one JSON object. Success exits 0, refusal exits 1 and usage
or file errors exit 2. Both check and write require a preview whose text matches
the plan bytes, whose revision equals their SHA-256 and whose check verdict is
`passed`. Otherwise the problem says that `keyframes.md` isn't the plan in the
preview. The exporter doesn't check acceptance: a preview of a staged plan that
nobody accepted would pass the same way. That's why step 1 takes the preview after
the plan is accepted. Studio exports only a plan that was accepted.

Every command reads only the lines the [emitter](../../src/emit/keyframes.ts) writes
and refuses any other by its number. Keyframes accepts more, such as comments,
fences and other nested bullets, and a guess about one could drop part of a
constraint. Inputs must be plain files. Links, devices and plans or reviews over
1 MiB are refused.

Write reads all inputs again, checks the confirmation and stages both files in a
private temporary folder on the same disk. An exclusive rename publishes the folder
in one operation, so an interrupted export leaves both files at the destination or
nothing. The parent must exist. Existing destinations remain untouched. A
destination inside a Git checkout is refused, so the copy cannot be committed as
if it were the project's plan.

The [Trail Journal example](../../apps/StoryboardExport/Fixtures/TrailJournal/keyframes.md)
includes a sample preview, the [review as proposed](../../apps/StoryboardExport/Fixtures/TrailJournal/proposed.json)
and a [hand-edited one](../../apps/StoryboardExport/Fixtures/TrailJournal/storyboard.json).
The library exposes `propose(plan:)`, `notes(plan:review:)` and
`check(plan:preview:review:)` on bytes, `follow(_:from:)`, which carries a
correction of the goal or a milestone's title into the proposed words that came from it
and that nobody has touched, `encode(_:)` for the bytes of a review,
`hasHiddenText(_:)` for one line of it and `write(plan:preview:review:confirm:out:)`,
which reads the plan from its file again.

## Companion format

Use UTF-8 JSON of up to 1 MiB without a byte order mark. Every field below is
required. Reject duplicate keys, unknown fields, nulls and type substitutions at
every level. All scalar fields are strings except the Boolean `fixed`.

- A key matches `^[a-z][a-z0-9]*(-[a-z0-9]+)*$` and is at most 48 characters.
- T80 and T360 contain 1 to 80 or 1 to 360 Unicode code points respectively,
  including at least one character other than whitespace. Exclude U+0000 through
  U+001F, U+007F, U+2028 and U+2029. Other characters that do not show are allowed,
  so a reader should point them out.

| Root field | Value |
| --- | --- |
| `format` | Exactly `storyboard.review/1` |
| `project` | Object with `id` (key), `title` (T80, exactly the plan's), `goal` (T360), `budget` (T80, `To decide` while it is open) |
| `source` | Object with `file` exactly `keyframes.md` and `sha256` equal to the plan's SHA-256 in 64 lowercase hexadecimal digits |
| `constraints` | Array of 1–16 objects with `id` matching `^C[1-9][0-9]{0,5}$` and `text` (T360) |
| `frames` | Ordered array of 2–16 frame objects |
| `gaps` | Ordered array of 1–15 gap objects |

Each frame has `id` (key), `title` (T80), `decision` and `proof` (T360 each),
`gate` exactly `human`, `fixed` exactly true and `refs`, an array of 1–16 unique
plan IDs matching `^[PCSDT][1-9][0-9]{0,5}$`. Each reference must resolve.

Each gap has `id`, `from` and `to` (keys), `delegate` and `limits` (T360 each)
and `steps`, an array of 1–12 objects with `id` (key) and `title` (T80).
Frame, gap and step IDs share one namespace. There is exactly one fewer gap
than frames. Gap i connects frame i to frame i + 1.

Use the planner's Markdown item syntax. For example, `- **C1 (local)**: Keep notes`
followed by an indented continuation `on this device.` gives C1 the text
“Keep notes on this device.” Join wrapped text with one space. Exclude the slug
and nested metadata such as `held-by`. Include every constraint exactly once,
matching its ID and text without Unicode normalization.

The exporter writes fields in the order above, laid out as `JSON.stringify(review, null, 2)`
does, and ends with a line break. Equal reviews are then equal files. Readers accept
any layout, and the confirmed hash covers the bytes as they are.

## Proposed amendment to Studio

These changes to the [native Studio proposal](native_studio.md) let the app export a
plan it has written. They leave the planner and its session unchanged.

In [Review what will actually be written](native_studio.md#4-review-what-will-actually-be-written),
replace “**Write keyframes.md** is the only publishing action” with:

> **Write keyframes.md** is the only action that writes into the project.

After the actions in [Finish on the original sunrise](native_studio.md#finish-on-the-original-sunrise),
add:

> **Export for Runciter…** opens a plain sheet over the finished plan. It shows the goal
> and budget as read from the plan beside the whole Intent and every constraint, each
> milestone with its decision and proof, the steps, choices and limits between them,
> and the text, size and fingerprint of both files. The person can correct the goal,
> the budget and the words of a milestone or of what lies between two. A budget the
> plan does not state is left blank and flagged, and nothing can be exported until
> someone fills it in. Text that does not show, such as a zero-width space, is pointed out.
>
> **Export These Files…** confirms the bytes on screen and asks for a folder. Both files
> go in a new folder there, named after the project. Return, voice, a timeout or the
> end of playback cannot trigger it. Cancel, Escape and leaving the folder unchosen
> change nothing. The sheet says that nothing is sent to Runciter. It opens with no
> field selected, follows the Mac's light or dark appearance and has no motion of its own.

Add to [Failure states](native_studio.md#failure-states):

> | Condition | What the person sees and keeps |
> | --- | --- |
> | The plan changed after its review | Refuse the export and say so, both when the sheet opens and when it writes. |
> | The destination is taken, or is inside the project or a Git checkout | Write nothing, say why and keep the corrections so another folder can be chosen. |
> | The plan was written before the project was opened here | Ask `storyboard preview` for it each time an export starts, until its check has passed, and show "Checking the plan…" meanwhile. Export it only while `keyframes.md` is exactly what was accepted, and otherwise give the planner's reason. |
> | The accepted plan doesn't pass its check now, or the check gives no verdict | Refuse the export and give the check's own reason. Ask again at the next export. |
> | The person corrected something in the sheet and then cancels it, presses Escape, goes back from the example or starts something that would close it | Ask first. Cancel leaves the sheet as it was. |

Add a last step to the [Acceptance walkthrough](native_studio.md#acceptance-walkthrough):

> Export the written example. Both files match the exporter's own example byte for
> byte. Change `keyframes.md` and export again. Nothing is written. Repeat with
> Cancel, a taken destination and VoiceOver, using only the keyboard.

Studio's own README (`apps/StoryboardStudio/README.md`) lists every key. Add this one to
its **Keys**:

> | Keys | What they do |
> | --- | --- |
> | ⇧⌘E | Export the written plan for Runciter |

Add a last step to its **Use it**:

> **Hand it on, if you use Runciter.** **Export for Runciter…** shows the two files it
> would get. They go in a new folder that you choose outside the project. Nothing is sent.

The exporter is a second package under `apps/`. Give `apps/StoryboardExport/` a row in
[the architecture's](../architecture.md) table and a mention in the main README's layout.

The planner's question is settled. `storyboard preview` now shows an accepted plan with
its check, still without writing anything, while `keyframes.md` is still exactly the
accepted bytes. So a finished plan can be exported after its project is opened again, and
an edited one can't.
