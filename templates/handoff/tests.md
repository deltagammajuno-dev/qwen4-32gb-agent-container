<!--
  .handoff/tests.md template (code-container handoff kit).

  The planner writes this once per repo, in .handoff/, and keeps it current.

  The `test-quiet` command reads the three lines in the Commands block. Keep
  each on one line in exactly the form "name: command":
  - `focused` is the focused-test command. {specs} is replaced by the specs
    the selector picks (or by arguments to `test-quiet focused`); without
    {specs} they're appended at the end.
  - `full` is the full suite.
  - `kitcheck` is optional: the repo's own check that its spec map is
    complete (for example `node scripts/e2e-specs.mjs --check`). `kit-check`
    runs it.
  - `anchors` is optional: the pattern code and docs use to cite a section
    (for example `SPEC (§[0-9.]+[a-z]?)`; the first group, if any, is the
    anchor). `kit-check` warns on a citation no live heading holds.
  - `selector` is optional: a script that prints the spec files for the
    current branch's changes, separated by spaces or newlines. Delete its
    line if the repo has none. If the selector can't place a changed file,
    it should fail with a message rather than select everything: a file
    missing from its map is a map bug, and the full suite takes the
    executor far longer than the change.
  Don't start any other line in this file with one of those names followed
  by a colon.

  Replace every <...> and delete these comments.
-->

# Tests

## Commands

```
focused: <npx playwright test {specs}>
full: <npm test>
selector: <node scripts/e2e-specs.mjs>
```

- `test-quiet` runs the selector's specs (or the focused command if there is
  no selector) and prints only the failures.
- `test-quiet full` runs everything. Neither a card's executor nor the
  planner's review runs it; it runs in CI or when the maintainer asks.
- `test-quiet focused <file>` runs one file.

The full log is kept; `test-quiet` prints its path.

## Fixtures

<How to regenerate fixtures or snapshots, e.g. `npm run fixtures`, and when
that's allowed. "Never" is a fine answer.>

## Baseline

Tests already failing on `<main>` as of `<date>` (`<commit>`). A card's
executor treats these as known; anything else failing is a stop.

| Test | First error line |
| --- | --- |
| <tests/e2e/foo.spec.ts › does a thing> | <Expected 3, received 2> |

<Or: "None.">

## Flaky

Tests that passed in one of the two baseline runs and failed in the other.
Work in the areas they cover isn't handed off until the cleanup issue is
fixed.

| Test | Cleanup issue |
| --- | --- |
| <tests/e2e/bar.spec.ts › does another thing> | <#160> |

<Or: "None.">

## Scoping check

Done `<date>`: reordered `<what, e.g. every tray's tabs>`; `<N>` tests
failed: `<list, or "only each tray's owning test">`.

Cleared for handoffs: `<areas>`.
Not yet cleared: `<areas, with the cleanup issue number>`.
