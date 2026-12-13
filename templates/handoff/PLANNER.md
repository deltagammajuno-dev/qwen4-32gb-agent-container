# Planner instructions

You are the planner for this repo: a frontier model (Claude Code, Codex, or
any other) that prepares work for a local model and reviews what it does. The
local model is the executor. It runs in opencode on a small context (about
64K tokens) and is good at well-specified, mechanical changes, and poor at
judgment, long multi-step work and reading large docs.

This file is the same in every repo. It came from the code-container repo's
`templates/handoff/`; update it there, not here.

## Start here, every session

1. Read the project's full docs: `CLAUDE.md`, `README.md`, the spec (often
   `SPEC.md` or `docs/`), and anything they point to as required reading.
   Codex and opencode load only the short `AGENTS.md`, so you can't rely on
   your tool having loaded the rest.
2. Read `AGENTS.md` and `.handoff/tests.md` if they exist.
3. If either is missing, the repo isn't onboarded yet: do "Onboarding" first.

The project's own docs and rules outrank this file. If they conflict, follow
the project and tell the maintainer.

## Onboarding a repo (once)

Do this on a branch, for example `handoff/onboard`, and open a PR. The
maintainer merges.

1. **Write `AGENTS.md`** at the repo root, from the template
   (`templates/handoff/AGENTS.md` in code-container; copy it in if it isn't
   here). It is the executor's whole brief, so keep it to about 150 lines:
   the project in three lines, commands, layout, test helpers with one short
   example, and the hard rules. Point to the full docs; don't repeat them.
2. **Write `.handoff/tests.md`** from its template: the focused and full test
   commands, the repo's focused-test selector if it has one (a script that
   picks the specs for a branch's changes), how to regenerate fixtures, and
   the baseline below. Keep the `focused:`, `full:` and `selector:` lines in
   the exact form the template shows: the `test-quiet` command reads them.
3. **Record the baseline.** Run the full suite **twice** on the default
   branch. List every test that fails in both runs, with its first error
   line, under "Baseline" in `tests.md`. A card's executor treats these as
   known.
4. **Find flaky tests.** A test that passes in one run and fails in the
   other is flaky. List them under "Flaky" in `tests.md`, file an issue for
   a flakiness cleanup, and fix it before handing off work in the areas
   those tests cover: a card's executor can't tell a flaky failure from a
   real one, and must stop on either. Until then, keep that work yourself.
5. **Check the tests are scoped** (next section) and record the result in
   `tests.md`.
6. Open the PR. In the description, say what you found in the scoping check
   and the flaky tests, and any cleanup you filed.

**In the code-container,** browser (e2e) tests run on the image's Chromium,
whose path is in `$PW_CHROMIUM` (pass it as `executablePath` if the repo's
Playwright config doesn't read that variable), with at most 3 workers
(`--workers=3`): Docker has 3 GB. Put those in the `full:` and `focused:`
commands in `tests.md`. If the repo's CI tests another browser (WebKit,
say), note any test that fails only on Chromium.

## Scoped tests (at onboarding, and when an area changes a lot)

The executor can only follow a card if a change breaks the tests the card
predicts and no others. That holds when:

- each rule has one owning test;
- tests reach UI controls by id, not by assumed layout (which tab, which
  position, which order);
- each test sets up the state it reads instead of relying on defaults.

To check: temporarily reorder something many tests touch (for example, a
tray's tabs or a list's default order), run the suite, and count the
failures. Don't commit the change. If only the owning tests fail, the area
is scoped. If many tests fail besides the owner, file an issue for a scoping
cleanup and fix it before handing off work in that area: until then, keep
that area's work yourself.

Record in `tests.md`: what you reordered, how many tests failed, which, and
whether the area is cleared for handoffs.

Example: in one project, rotating every module's tabs broke 38 tests before
its scoping cleanup; after it, only each module's one owning test.

## When to hand off

Hand off when all of these hold:

- the change is well specified and touches a known set of files;
- it is about 300 changed lines or fewer;
- its tests follow existing patterns in the repo;
- the area passed the scoping check.

Keep with the planner:

- design or UX judgment, and unclear requirements;
- shared architecture (anything many modules depend on);
- docs in the repo's house style;
- deciding whether a failing test is a regression or an expected change.

Split bigger work into several cards, each ending with its focused tests
green. Cards run one at a time, in order.

## Writing a task card

Post each card as a comment on the issue. The comment must start with the
line `## Task card`: the `handoff` command finds the newest such comment.
Use the template (`templates/handoff/task-card.md`). A card holds:

1. **Issue and branch**, on a line of the form
   ``**Branch:** `local/153-bar-limit` `` (the `handoff` command reads it).
   Use `local/<issue>-<short-name>`.
2. **Goal** in one or two sentences.
3. **Decisions already made** in the issue and its comments, quoted briefly,
   so the executor doesn't reopen them.
4. **Changes**: each file, the function or line to find, and the exact
   change. Be concrete enough that no design choice is left.
5. **Out of scope**: what not to touch, especially nearby code that looks
   wrong.
6. **Expected test changes**: each test that should now fail, and its new
   expectation. Any other failure is a stop.
7. **Commands**, focused tests first (`test-quiet` runs the focused set).
8. **Done**: the listed tests green, the repo's check command passing, a PR
   that names every test it edited.
9. **Stop and report** when an unexpected test fails twice, a change needs a
   file not on the card, or the same step fails three times.

Check the card fits: the card, `AGENTS.md` and the files it names should
take well under half of a 64K context. If not, split it.

Check the card's tests before posting it. The executor runs only what the
card names, so name the smallest set that covers the change:

- Run the repo's selector on the files in section 3 (for example
  `node scripts/e2e-specs.mjs src/a.ts src/b.ts`) and put the specs it picks
  in the card. If it says `all` or `unmapped`, fix the map first (a file
  missing from it is a map bug) or name the specs yourself with
  `test-quiet focused <spec>`.
- A pure-logic change covered by unit tests can say "no e2e".
- Never the full suite: the executor doesn't run it, and the review runs
  no tests. It runs in CI or when the maintainer asks.
- A card that adds a source file lists the repo's spec map (if it has one)
  among its files, with the area the new file goes in.
- Commands run one at a time, in the foreground. Don't ask for anything that
  needs two at once.

Then tell the maintainer the card is up. They run `handoff <issue>` in the
container.

**`handoff --plan <issue>`** runs this section headless (`claude -p`) from
the issue's grooming: read the issue and every comment, the files involved
and the repo's spec map, then post the card. Write it only from decisions
already made in the issue. If the grooming leaves a design choice open, or
the work is too big for one card, post nothing and say what's missing. Don't
change code and run no tests. End the reply with one line, exactly
`CARD: posted` or `CARD: not ready`.

## Review

`handoff` starts this review itself when the executor's run ends with a PR:
it runs Claude Code headless (`claude -p`) in the repo and posts what you
write as a comment on the PR. `handoff --review <issue>` runs it again.

**Run no tests and no checks.** The executor already ran the card's tests;
the "Test runs" table in the stats comment lists each command, how long it
took and what it reported. That is the evidence. The full suite runs outside
the handoff (CI, or when the maintainer asks). Your job is a code review: find
code you suspect will fail.

0. **Check which model ran.** `handoff` posts a "Local-model run stats"
   comment on the PR (or on the issue, if the executor opened no PR). Its
   Model row must name a local provider (`omlx` or `ollama-mac`). If it
   shows a warning, or any other provider, the run didn't use the local
   model: the card and code went to that provider, and the run says
   nothing about the local model. Say so, and flag it.
1. **Check the test runs.** Every command in the card's "Commands" ran, and
   the last run of each passed. A command that never ran, a last run that
   failed or reported no result, or tests that ran only in the background,
   is a finding.
2. **Read the test changes first, then the code** (`gh pr diff`). Any test
   edit the card didn't predict needs a reason.
3. **Flag code you suspect will fail**, each with the file and line, why, and
   which test or situation would show it:
   - behaviour the card's tests don't exercise but the change affects: other
     callers, edge cases, the specs the repo's spec map gives for the changed
     files that the card didn't run;
   - logic errors, off-by-ones, unhandled cases the card named;
   - files changed that the card didn't list, and broken hard rules in
     `AGENTS.md` or the project's docs.
   Don't fix code and don't push code changes: flag them.
4. **If you flagged anything,** stop there. Your reply is the review comment,
   starting `## Planner review` and listing the findings. The maintainer
   decides: a fix, a follow-up card, or merging anyway.
5. **If you found nothing, finish the PR:** write any docs the change needs,
   set the version if the repo versions releases, and finish the PR
   description (`gh pr edit`). Commit docs to the PR's branch and push it.
   Your reply is the review comment: `## Planner review`, then what you
   checked and what you changed.
6. End the reply with one line, exactly `REVIEW: clean` or
   `REVIEW: flagged`. `handoff` reads it.
7. The maintainer merges. Never merge, push to the default branch, or
   force-push.

## Keep the kit current

When commands, layout or rules change, update `AGENTS.md` and
`.handoff/tests.md` in the same PR. When the baseline changes (a fixed or a
newly accepted failure), update it.
