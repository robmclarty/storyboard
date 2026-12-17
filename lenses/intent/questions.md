# Intent: questions

Broad to narrow. Intake belongs to the frame lens, so every question here offers a menu or asks
openly with a recommendation beside it. When a question asks about the person's world, its
recommendation is the likeliest answer, for them to confirm. When it asks them to make a call, the
recommendation is the safest default, and the safest default is usually the one that commits the
plan to the least.

The phrase step adapts each question to what the person has already said: the options and the
recommended answers here show the shape of a good answer, not the words to use. Where the brief
says nothing that bears on a slot, it asks the slot's open question when there is one, and
recommends as the bank does. [The lens README](../README.md) gives the form each question takes.

## Principles

- **principles-tradeoff**: If you had one afternoon left, which part would you protect at the expense of the rest?
  - kind: open
  - slots: principles
  - recommended: Make the most common task work end to end before adding more options.

- **principles-wins**: When two good things pull against each other, which usually wins?
  - kind: menu
  - slots: principles
  - option: Simple over complete
  - option: Correct over fast
  - option: Easy to change over easy to start
  - option: Your own control over convenience
  - recommended: Simple over complete
- **principles-away**: Think of a call someone might get wrong while you're away. What should
  they hold to?
  - kind: open
  - slots: principles
  - recommended: When unsure, do less and ask.

## Constraints

- **constraints-never**: Which test would hold each thing it must never do or must always hold,
  and where would that test live?
  - kind: open
  - slots: constraints
  - recommended: One test for each line, named for it, such as `writes-nothing-outside-its-folder`,
    beside its other tests; a person checks in review any line no test could hold.
- **constraints-runs**: Where must it run?
  - kind: menu
  - slots: constraints
  - option: On your own machine
  - option: On a server you run
  - option: On someone else's cloud
  - option: Wherever its people already are, such as a browser or a phone
  - recommended: On your own machine
- **constraints-limits**: Besides what it must never do, which limit must always hold?
  - kind: menu
  - slots: constraints
  - option: No new paid service or account
  - option: No dependencies beyond what's already there
  - option: Nothing leaves the machine
  - option: None beyond the no-gos
  - recommended: None beyond the no-gos

## Decisions

The phrase step rewrites the fork below for the person's work, from what the brief holds about
it: its parts, its people, what it makes, what it must never do. The options here show the shape,
a fork with both sides offered and a way to leave it open, not the fork itself.

- **decisions-fork**: The work faces a fork: does everything live in one place, or does each part
  get its own? Which side does it take?
  - kind: menu
  - slots: decisions
  - option: One place for everything
  - option: One for each part
  - option: Leave it open: the draft keeps it a Question with a lean
  - recommended: Leave it open: the draft keeps it a Question with a lean
- **decisions-beat**: For the side you took, what did it beat, and why did it win?
  - kind: open
  - slots: decisions
  - recommended: It's the simplest thing that works, and the other side would have cost more than
    it gave.

## Taste

- **taste-feel**: How should it feel to use?
  - kind: menu
  - slots: taste
  - option: Quiet: it stays out of the way
  - option: Warm: it reads as if a person wrote it
  - option: Exact: dense, precise and fast
  - option: Playful: it has some personality
  - recommended: Quiet: it stays out of the way
- **taste-never**: Is there anything it should never look, read or feel like: a product, a habit
  or a tone?
  - kind: open
  - slots: taste
  - recommended: A generic template: stock phrases, filler and cheer it hasn't earned.

## What's still open

- **questions-unknown**: What's the biggest thing you don't know yet?
  - kind: menu
  - slots: questions
  - option: Whether anyone wants it
  - option: Whether it can be built the way you picture it
  - option: How long it will take
  - option: Nothing big
  - recommended: Whether it can be built the way you picture it
- **questions-lean**: For each thing still open, which way do you lean for now?
  - kind: open
  - slots: questions
  - recommended: The simplest option, until building it shows otherwise.

## Ideas

- **ideas-later**: What might it do someday, beyond this version? Anything that comes to mind,
  settled or not, and as many as you like.
  - kind: open
  - slots: ideas
  - recommended: Nothing for now.
