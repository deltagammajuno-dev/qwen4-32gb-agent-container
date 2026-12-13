# Planner instructions

You are the planner for this repo: a frontier model (Claude Code, Codex, or
any other) that prepares work for a local model and reviews what it does. The
local model is the executor. It runs in opencode on a small context (about
64K tokens) and is good at well-specified, mechanical changes, and poor at
judgment, long multi-step work and reading large docs.

This file is the same in every repo. It came from the code-container repo's
`templates/handoff/`; update it there, not here.

## Start here, every session

1. Read `CLAUDE.md`, then what its "Where things are" table routes to for
   the area you're working in: the area's decisions file, the design docs,
   the skill. Codex and opencode load only the short `AGENTS.md`, so you
   can't rely on your tool having loaded the rest.
2. Read `AGENTS.md` and `.handoff/tests.md` if they exist.
3. If either is missing, the repo isn't onboarded yet: do "Onboarding" first.
4. `kit-check` says whether the kit and the docs have drifted. Fix what it
   FAILs before handing off; its WARNs are worth a look.

The project's own docs and rules outrank this file. If they conflict, follow
the project and tell the maintainer.

## Where knowledge lives

Each kind of knowledge has one home, and `CLAUDE.md` holds only what applies
to every task. Knowledge in the wrong home gets missed: a decision buried in
a long `CLAUDE.md` is easy to overlook, however carefully you read.

| Knowledge | Home | Update it when |
| --- | --- | --- |
| Rules for every task: how the maintainer works, commands, test protocol, architecture rules, git | `CLAUDE.md`, about 200 lines at most | A repo-wide rule changes |
| Where everything else is | `CLAUDE.md`'s "Where things are" table: per area, the docs to read and the skill to use | An area, decisions file or skill is added or renamed |
| Settled decisions for one area | `docs/decisions/<area>.md`: current rules only, each with its issue number. Areas follow the spec map's | In the PR that builds a decision made in grooming |
| Visual and interaction rules | `design/` | A design rule is decided |
| Repeatable procedures | `.claude/skills/<name>/SKILL.md`: steps and links, never rules. Claude Code and opencode both load these | A procedure has been done twice, or two cards spelled out the same steps |
| The executor's brief | `AGENTS.md`, about 150 lines | Commands, layout or hard rules change |
| Which tests a file needs | The spec map, if the repo has one | A source file is added |
| Grooming and history | Issues and git | Never copied into the docs |

Never into `CLAUDE.md`: a feature's or module's decisions, a design rule, a
procedure, or history ("X was Y before 0.8"). Each goes to its home, and
`CLAUDE.md` gains at most a routing row. Past about 200 lines, something in
it belongs elsewhere. Templates: `templates/handoff/CLAUDE.md` and
`SKILL.md` in code-container (`/usr/local/share/code-container/handoff/` in
the container).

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
5. **Check the tests are scoped** (below) and record the result in
   `tests.md`.
6. **Review the agent context** against "Where knowledge lives": measure
   `CLAUDE.md`; look for decisions, design rules, procedures or history in
   it, and for a missing routing table. A small repo: restructure it in this
   PR, from the `CLAUDE.md` template. A large one: file an issue proposing
   the areas and what moves where, for the maintainer to approve before
   anything moves; until it lands, read the relevant parts of `CLAUDE.md`
   when writing cards, and keep work in poorly documented areas yourself.
7. **Run `kit-check`** and fix what it FAILs.
8. Open the PR. In the description, say what you found in the scoping check,
   the flaky tests and the context review, and any cleanup you filed.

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

Keep with the planner the decisions that aren't made yet:

- unclear requirements, and a new design or UX rule (once the maintainer
  decides it and it's written down, it's settled);
- a new shared structure (a new data shape or layer many modules will use);
- docs in the repo's house style;
- deciding whether a failing test is a regression or an expected change.

Hand off settled decisions in any code, shared or not: removing or changing
something the issue already decided is mechanical, and the card's predicted
tests guard it. Visual work is settled when the design docs or the issue
cover it; such a card ends with a screenshot (below). The executor can
follow written design rules; it can't see what it drew.

Split bigger work into several cards (next section). Each card must leave
the branch working: the type check and its tests pass after it, so order
the cards accordingly (remove the users of something before the thing).

## Big issues: one sub-issue per card

So the executor reads only one small card, not the whole issue:

- **The parent issue stays the spec.** It keeps the groomed decisions.
- **One GitHub sub-issue per card,** in order. Its body (or a comment) is
  the `## Task card`, so `handoff <sub-issue>` reads only that.
- **One branch, one PR.** Every card names the same branch. The first card
  opens the PR; later ones push to it and add themselves to its description.
  The PR closes the parent and every sub-issue when it merges.
- **`handoff <parent>`** runs the parent's cards in a row: the first card
  without a `## Card done` comment, its stats and review, then the next. It
  stops at a failed run, a flagged review, a card that isn't ready, or a
  card marked ``**Executor:** planner``.
- **Planner cards.** Mark a card ``**Executor:** planner`` when it holds a
  decision that isn't settled yet. Do it in a session, then post a comment
  on its sub-issue starting `## Card done`, and run `handoff <parent>` again.
- **Progress.** `handoff` posts `## Card done` on a sub-issue when its card's
  review is clean, so the parent's sub-issue list shows what's done before
  the PR merges.
- **The last card** finishes the PR at its review (docs, version,
  description). If any card changed a file the spec map runs the whole suite
  for, the last card's commands end with `test-quiet full`, once, so a
  regression shows on the PR and not on `main`.

## Writing a task card

Post each card as a comment on the issue. The comment must start with the
line `## Task card`: the `handoff` command finds the newest such comment.
Use the template (`templates/handoff/task-card.md`). A card holds:

1. **Issue and branch**, on a line of the form
   ``**Branch:** `local/153-bar-limit` `` (the `handoff` command reads it).
   Use `local/<issue>-<short-name>`.
2. **Goal** in one or two sentences.
3. **Decisions already made**, quoted briefly, so the executor doesn't
   reopen them: from the issue and its comments, and from the decisions
   files and design docs `CLAUDE.md` routes the card's files to. If a skill
   covers the work, the card says "load the `<name>` skill first": a local
   model may not choose it on its own.
4. **Changes**: each file, the function or line to find, and the exact
   change. Be concrete enough that no design choice is left.
5. **Out of scope**: what not to touch, especially nearby code that looks
   wrong.
6. **Expected test changes**: each test that should now fail, and its new
   expectation. Any other failure is a stop.
7. **Commands**, focused tests first (`test-quiet` runs the focused set).
8. **Done**: the listed tests green, the repo's check command passing, a PR
   that names every test it edited. A card that changes what's on screen
   also posts a screenshot of it on the PR (Playwright, the repo's device
   profile), for the maintainer to judge the look.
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
- Never the full suite, except on the last card of a big issue (above):
  the review runs no tests, and the suite otherwise runs in CI or when the
  maintainer asks.
- A card that adds a source file lists the repo's spec map (if it has one)
  among its files, with the area the new file goes in.
- Commands run one at a time, in the foreground. Don't ask for anything that
  needs two at once.

Then tell the maintainer the card is up. They run `handoff <issue>` in the
container.

**`handoff --plan <issue>`** runs this section headless (`claude -p`) from
the issue's grooming: read the issue and every comment, the files involved
and the repo's spec map, then post the card. Write it only from decisions
already made in the issue and the docs. If the grooming leaves a design
choice open, post nothing and say what's missing. If the work is too big for
one card, create the sub-issues instead, one card each, in order, marking
planner cards: `gh issue create` with the card as its body, then add it to
the parent with `gh api -X POST repos/{owner}/{repo}/issues/<parent>/sub_issues
-F sub_issue_id=<id>` (the id from `gh api repos/{owner}/{repo}/issues/<n>
--jq .id`, not the number). Then answer `CARD: posted`. Don't
change code and run no tests. End the reply with one line, exactly
`CARD: posted` or `CARD: not ready`.

## Review

`handoff` starts this review itself when the executor's run ends with a PR:
it runs Claude Code headless (`claude -p`) in the repo and posts what you
write as a comment on the PR. `handoff --review <issue>` runs it again.
For a card of a big issue, review only that card's commits (`handoff` gives
you the range); earlier cards were reviewed already.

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
     `AGENTS.md` or the project's docs;
   - code that contradicts a decision in the area's decisions file or the
     design docs.
   Don't fix code and don't push code changes: flag them.
4. **If you flagged anything,** stop there. Your reply is the review comment,
   starting `## Planner review` and listing the findings. The maintainer
   decides: a fix, a follow-up card, or merging anyway.
5. **If you found nothing and this is the last card** (or the only one),
   **finish the PR:** write any docs the change needs, including the area's
   decisions file for what was built,
   set the version if the repo versions releases, and finish the PR
   description (`gh pr edit`). Commit docs to the PR's branch and push it.
   Your reply is the review comment: `## Planner review`, then what you
   checked and what you changed. Not the last card: change nothing; your
   reply says what you checked.
6. End the reply with one line, exactly `REVIEW: clean` or
   `REVIEW: flagged`. `handoff` reads it.
7. The maintainer merges. Never merge, push to the default branch, or
   force-push.

## Keep the kit current

When commands, layout or rules change, update `AGENTS.md` and
`.handoff/tests.md` in the same PR. When the baseline changes (a fixed or a
newly accepted failure), update it. A decision built goes into its area's
decisions file in the PR that builds it; a procedure done twice becomes a
skill. `kit-check` catches drift: run it now and then, and before onboarding
work in an area you haven't touched for a while.
