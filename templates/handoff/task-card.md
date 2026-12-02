<!--
  Task card template (code-container handoff kit).

  The planner posts one per handoff, as a comment on the issue. The comment
  must start with the "## Task card" line: `handoff <issue>` runs the newest
  such comment. Keep the "**Branch:**" line in exactly this form; `handoff`
  checks out that branch.

  Be concrete enough that no design choice is left. The card, AGENTS.md and
  the files it names should take well under half of a 64K context; if not,
  split the work into several cards.

  Replace every <...> and delete this comment before posting.
-->
## Task card

**Issue:** #<153>
**Branch:** `local/<153-bar-limit>`

### 1. Goal

<One or two sentences: what changes, from the user's point of view.>

### 2. Decisions already made

<Quote briefly from the issue and its comments, so these aren't reopened.>

- "<Limit is 64 bars, not configurable.>" (<the maintainer, issue comment>)

### 3. Changes

<Each file, where to look, and the exact change.>

1. `<src/sequencer/limits.ts>`, `<MAX_BARS>`: change `<32>` to `<64>`.
2. `<src/ui/BarCounter.tsx>`, `<function clampBars>`: <use MAX_BARS instead of
   the literal 32>.

### 4. Out of scope

- <Don't touch the pattern editor, even though it also has a 32.>
- No other files. If one is needed, stop and report.

### 5. Expected test changes

These tests should fail after the change; update each to the new
expectation. Any other failing test (outside the baseline in
`.handoff/tests.md`) is a stop.

- `<tests/e2e/bars.spec.ts › clamps at the limit>`: expects <32>, now <64>.

### 6. Commands

1. `test-quiet` (focused tests first)
2. `<npm run check>`
3. `test-quiet full`

### 7. Done when

- The tests in section 5 pass with their new expectations.
- `<npm run check>` passes.
- A PR from the branch above whose description names every test you edited.

### 8. Stop and report if

- an unexpected test fails twice;
- a change needs a file not listed in section 3;
- the same step fails three times.

Report what you ran, what failed, and the first error lines, as a comment on
the issue.
