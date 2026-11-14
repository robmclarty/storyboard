---
name: frame
description: "The frame lens: what the work is, who it's for, what someone makes with it, what it's worth, what it must never do, what done looks like, what it isn't and what it builds on. Intake's three questions are its first."
---

# Frame

The frame lens finds out what the work is before anyone asks how it should be. Its slots draft
the plan's Intent, the prose a new teammate reads first, and its no-gos draft Constraints. Every
lens after it builds on these answers, so a vague frame makes every later question vaguer.

Intake's three open questions are this lens's first. They don't count against its six follow-ups,
so after intake it has all six: three for the slots intake never asks about, and three more for
the five it does.

## Slots

| Slot | Holds | Impact | Lands in |
| --- | --- | --- | --- |
| problem | The problem it solves, and what happens today without it | 3 | Intent |
| audience | Who it's for, and who else reads or runs what it makes | 3 | Intent |
| makes | What someone writes, reads or hands over when they use it, apart from what the tool does | 2 | Intent |
| appetite | How much time it's worth, and what gives first when time runs short | 2 | Intent |
| no-gos | What it must never do, even when doing it would help | 3 | Constraints |
| done | What done looks like: what someone can do, see or stop doing once it works | 3 | Intent |
| scope | What it isn't: the nearest things it could be mistaken for | 2 | Intent |
| prior-art | What it starts from, replaces or learns from: existing code, tools and earlier tries | 2 | Intent |

## When a slot is Clear

The interpreting model judges each slot against its line here. Anything short of it is Partial,
and a slot the person hasn't touched is Missing.

- **problem**: It says who has the problem, what they do about it today, and why that isn't good
  enough. A problem written as the lack of a solution, such as "there's no tool for X", is
  Partial.
- **audience**: It names the people who use it by what they do, not by a label such as
  "developers" or "everyone", and says whether anyone else reads or runs what it makes, such as a
  maintainer, a reviewer or a coding agent.
- **makes**: It names the thing someone ends up with when they use it, a file they write, a page
  they read or a result they hand to someone or to another tool, or says there's nothing of the
  kind and the work is all in what the tool does. "It helps them with X" says what the tool does,
  not what they make, and is Partial.
- **appetite**: It gives a length of time, or a size the person would stop at, and says what
  gives first when time runs short: the scope, the polish or the date. A wish such as "as soon as
  possible" is Partial.
- **no-gos**: Each one is a thing the work must never do, specific enough that someone could tell
  they'd crossed it, or the person has said there are none. A value such as "be secure" is
  Partial until it's a line.
- **done**: It's something someone could see happen: a person doing a thing with it, a check
  passing or a number reached. A feeling such as "it works well" or "it makes me smile" is
  Partial, and stays Partial when it's joined to something the person does that the work doesn't
  cause or show.
- **scope**: It names at least one thing the work isn't that someone might take it for, such as
  "not a spec, and not a code generator", or the person has said there's nothing close enough to
  be mistaken for it. A thing it must never do is a no-go, not a scope; "it's focused" says
  nothing it isn't, and is Partial.
- **prior-art**: It names what the work starts from, whether code, a tool, an earlier try or
  nothing at all, and what it keeps, replaces or avoids from each.

## When it's the biggest gap

Always at the start: intake opens every session with this lens's three questions, before the
work is classified. After intake, it comes first again: the scheduler asks about every frame slot
once before any intent slot, and holds the intent lens until every impact-3 frame slot is Clear or
the frame is at its cap. So the round after intake asks about the slots intake never reaches,
what someone makes, what it isn't and what it starts from, together with any impact-3 slot intake
left Partial, and a slot left Partial after that is asked again before the intent lens's first
round. A slot still open at the draft becomes an open Question in the plan, asking only for what
the slot still lacks, with the lean its question recommended.
