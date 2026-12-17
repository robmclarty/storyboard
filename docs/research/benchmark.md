# Checking the first draft and the cost of getting there

Use the same two short interviews when changing a model, lens or prompt. Then have a person
try the interview on work they care about. Only the person can tell us when it starts to drag.

## Run the two cases

From the repo root, build once and try the offline version.

```bash
pnpm build
node test/e2e/benchmark.ts --dry-run
```

The dry run exercises the quick interview and the scorer with scripted models that echo the
answers. It checks that the measurement works. To measure draft quality, use the
[model settings](../../README.md#running-an-interview) you want to compare and run this
explicitly. It sends the synthetic answers to your configured models and can incur charges.

```bash
node test/e2e/benchmark.ts --live
```

The [runner](../../test/e2e/benchmark.ts) uses a fresh temporary project and runs the two
sessions in sequence. Each starts with `turn --quick`, sends three answers, and stops when
the first draft is ready for review. Neither triggers web research or accepts a plan.
The first JSON line prints the folder and models. Each following line points to a staged plan
and gives the measurements for that case. Keep those lines with the commit you tested.

The inputs adapt two earlier interviews. They supply specific facts up front to check what
survives drafting. The original conversations also tested what the questions could uncover.

| Case | Intent to look for | Constraints to look for | Review unexpected mentions of |
| --- | --- | --- | --- |
| [Desktop greeting](first-research-interview.md) | Desktop, greeting, novelty on a second look, one day | Keep the screen clear and startup fast | A specific operating system, weather, the current routine, a missing handoff or the user being the maker |
| [Plan checker](keyframes-second-redraft.md) | Markdown, coding agents, instructions for fixing mistakes, two weekends | No file writes and no network | GitHub or a specific implementation language |

- **Coverage** counts keyword matches in the named section and lists missing signals. Read the
  plan against the three answers in the runner. Give credit for accurate paraphrases and flag
  reversals, omissions and changes of meaning even if the keywords match.
- **Unsupported claims** need human review. The report flags the specific unexpected terms in
  the table outside Questions and Ideas. Count each unsupported assertion in the draft,
  including ones outside those checks.
- **Time to draft** measures elapsed milliseconds from starting intake until the CLI returns
  the first review chunk. This includes the model wait and checking the draft. The scripted
  answers take no human typing or thinking time.

## First live run

The first run used Sonnet and `qwen3:4b-instruct-2507-q4_K_M`. Both cases matched every
keyword. The greeting draft still made two unsupported claims.

| Case | Intent | Constraints | First draft | Observations |
| --- | --- | --- | --- | --- |
| Desktop greeting | 4/4 | 2/2 | 18,874 ms | Assumed what happens today and ruled out a handoff |
| Plan checker | 4/4 | 2/2 | 10,023 ms | Repeated the same success case twice in the Intent |

The greeting draft said “Today there's nothing like it when I start work” and “with no file
or page to hand over.” The three answers describe the desired experience and leave both
points open. The scorer originally missed both claims. Rechecking the same drafts with
`currentRoutine` and `handoff` flags caught them. These checks recognize a few phrasings of
those assumptions. Read the rest of the draft as carefully. The scripted run gives no
annoyance rating.

## Shorter drafts

Two further runs used the same synthetic answers and model IDs. After changing the guidance
on missing facts, the greeting took 13,993 ms and the checker 11,651 ms. The greeting still
assumed that the person using the avatar made it. It repeated the second look. Both drafts
also turned missing background into open questions.

The next run asked for a short Intent, the budget, explicit constraints and observable
scenarios. It reserved open questions for doubts the person actually raised.

| Case | Intent | Constraints | First draft | Review |
| --- | --- | --- | --- | --- |
| Desktop greeting | 4/4 | 2/2 | 7,240 ms | Named greeting and different second look, two scenarios |
| Plan checker | 4/4 | 2/2 | 7,541 ms | The newcomer can find, fix and check again, one scenario |

Both plans fit in one quick review chunk, with separate prompts for gaps. Reading the text
against the answers found no added claims in these two drafts. Three pairs of model calls
can reveal concrete problems but cannot establish a speed improvement or user satisfaction.

## Compare the experience

For a real interview, jot down the essential outcome and hard limits before starting. Try
the quick or full interview. Keep sessions people abandon, including the stage where they
stopped. At a natural stopping point offer one optional question, “How annoying was this?”
Use 1 for frictionless and 5 for very annoying. An unanswered question stays unrated.

For example, someone who found the second round repetitive could record it in their project.

```bash
storyboard rate 4 --note "The second round asked for the same limit again."
storyboard status --json
```

Use the session slug after the rating or after `status` when the session has a custom name.
Ratings stay in the session. The status report includes the ratings and when they were made.
Read them alongside the number of answers, review chunks, corrections and time to acceptance.
Record long breaks separately when comparing elapsed time.

Compare the first draft with the essential outcome and limits written down beforehand.
Count how many questions changed the plan or resolved a real uncertainty. Check whether
corrections survived the next draft. Across sessions, report the median annoyance rating,
the number of people who rated, the number who stopped early, and the share of essential
facts preserved. Keep the shorter version only if the people using it still get a plan they
can rely on.
