<!--
  Task card template (code-container handoff kit).

  The planner posts one per handoff, as a comment on the issue. The comment
  must start with the "## Task card" line: `handoff <issue>` runs the newest
  such comment. Keep the "**Branch:**" line in exactly this form; `handoff`
  checks out that branch.

  For a big issue, each card is a sub-issue of it (PLANNER.md, "Big issues"),
  all naming the same branch. Mark a card the planner will do itself with
  "**Executor:** planner"; `handoff` stops there.

  Be concrete enough that no design choice is left. The card, AGENTS.md and
  the files it names should take well under 32K tokens (a quarter of the
  local model's 128K context, which leaves room for the work itself); if
  not, split the work into several cards.

  Replace every <...> and delete this comment before posting.
-->
## Task card

**Issue:** #<153> <(card 2 of 3 of #150, for a sub-issue)>
**Branch:** `local/<153-bar-limit>`
**Executor:** local

### 1. Goal

<One or two sentences: what changes, from the user's point of view.>

### 2. Decisions already made

<Quote briefly from the issue, its comments and the area's decisions file
(CLAUDE.md routes to it), so these aren't reopened. If a skill covers the
work: "Load the <name> skill first.">

- "<Limit is 64 bars, not configurable.>" (<maintainer, issue comment>)

### 3. Changes

<Each file, where to look, and the exact change.>

1. `<src/sequencer/limits.ts>`, `<MAX_BARS>`: change `<32>` to `<64>`.
2. `<src/ui/BarCounter.tsx>`, `<function clampBars>`: <use MAX_BARS instead of
   the literal 32>.

### 4. Out of scope

- <Don't touch the pattern editor, even though it also has a 32.>
- No other files. If one is needed, stop and report.
- No docs: don't edit `CLAUDE.md`, `AGENTS.md`, `README.md`, `docs/`,
  `design/`, `.handoff/` or skills. The PR's `## Behavior changes` section
  says what changed; the reviewer updates the docs.

### 5. Expected test changes

These tests should fail after the change; update each to the new
expectation. Any other failing test (outside the baseline in
`.handoff/tests.md`) is a stop.

- `<tests/e2e/bars.spec.ts › clamps at the limit>`: expects <32>, now <64>.

### 6. Commands

<!-- The specs the selector picks for the files in section 3 (run it on them
     before posting), or the exact specs: `test-quiet focused <e2e/x.spec.ts>`.
     "No e2e" is fine for a pure-logic change with unit tests. Never the full
     suite. The review runs no tests: these runs are its evidence. -->

Run these in order, one at a time, each in the foreground.

1. `<npx vitest run src/sequencer/limits.test.ts>` (the card's unit tests)
2. `test-quiet` (selects `<e2e/bars.spec.ts>`)
3. `<npm run check>`

### 7. Done when

- The tests in section 5 pass with their new expectations.
- `test-quiet` and `<npm run check>` pass.
- A PR from the branch above whose description names every test you edited
  (an earlier card's PR, if one is open: push to it and add this card), and
  ends with `## Behavior changes`: what now behaves differently, in a few
  lines, or "None".
- <If the card changes what's on screen: a screenshot of it on the PR.>

### 8. Stop and report if

- an unexpected test fails twice;
- a change needs a file not listed in section 3;
- the same step fails three times.

Report what you ran, what failed, and the first error lines, as a comment on
the issue.
