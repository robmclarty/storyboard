# Plans for parts of a project

Use a part plan when at least three standing rules apply to a narrower area than the root
plan. A rule that applies everywhere belongs in the root. Each part links back to the
root, and its Intent explains why the part stands alone.

## Choose the rules

After accepting the root plan in this session, run `storyboard inspect`. The table shows
suggested placements, the source path and line, and short labels where the document has
them. Select one source per `--from`. A label such as `D4` works only when it names a
single source. Use `path:line` for an unlabeled rule or a label used in several documents.

For example, if two decisions and a constraint apply across the storage and sync modules,
preview a plan for the common concern.

```bash
storyboard part retention notes --from D4 --from D7 --from docs/constraints.md:12 \
  --why "Retention rules govern both the local copy and the shared archive."
```

Here `retention` is a short concern name in lowercase with optional digits and hyphens.
`notes` is the root interview's session slug. Leave out the slug to use the project folder's
name. The optional `--why` explains the scope. Without it the preview gives a short,
generic scope statement.

- When every source comes from one component's own documents, the plan goes beside the
  component, for example `src/sync/keyframes.md`. The survey recognizes immediate children
  of `src`, `lib`, `apps`, `packages` and `services`.
- For a concern across components or rules chosen from project documents, the plan goes
  under `docs/plans/<concern>/keyframes.md`.

## Review and publish

Check the destination, wording and reasons. Look for conflicts or paraphrases of rules
in the root. Resolve them with the owner before accepting. Repeat the command with
`--accept` to publish the exact preview.

```bash
storyboard part retention notes --from D4 --from D7 --from docs/constraints.md:12 \
  --why "Retention rules govern both the local copy and the shared archive." --accept
```

The session holds the preview and its source table under
`.storyboard/<slug>/parts/<concern>/`. Each new item ID maps to the file, line and
statement it came from in that folder's `sources.md`. The part is checked with
`keyframes check --strict` in staging on both calls. Acceptance reads the sources again,
compares the plan and source table to the preview, and writes only if both match. It
refuses an existing plan. The root plan and decision log stay untouched.

## Limits

- This pass runs locally and takes explicit selections. It uses the current bounded
  inventory from `inspect`. Already published plans, shortened excerpts, historical
  items, items set aside over contradictory evidence and scenarios are ineligible.
- Select plain constraints and decisions with documented reasons. A decision needs
  its own `because`, `since` or `rationale` clause. An item carrying file pointers or
  history metadata needs a separate review of how those references would resolve.
- The accepted root must still be present and unchanged. The part checker rejects
  sources selected for the root and repeated statements after normalizing punctuation,
  case and whitespace. Semantic overlap and contradictions still require human judgment.
