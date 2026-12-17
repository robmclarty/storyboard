# Behavior

## Gaps

- **example-first**: What does someone do, and what result tells them it worked?
  - kind: open
  - slots: example
  - recommended: Verify the result of the main task by hand.
- **failure-first**: When the main task fails, what should the person see or be able to recover?
  - kind: open
  - slots: failure
  - recommended: Keep their work intact and give a way to retry.
- **excluded-first**: What should the builder leave out of this release?
  - kind: open
  - slots: excluded
  - recommended: Defer features outside the main task.
- **check-first**: Which command or manual check should a reviewer use?
  - kind: open
  - slots: check
  - recommended: Walk through each scenario and compare the result.
