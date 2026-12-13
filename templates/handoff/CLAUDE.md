<!--
  CLAUDE.md template (code-container handoff kit).

  CLAUDE.md loads into every Claude Code session in the repo, whatever the
  task, so it holds only what applies to every task, and routes to the rest
  (.handoff/PLANNER.md, "Where knowledge lives"). About 200 lines at most:
  `kit-check` warns past that.

  Never put here: a feature's or module's decisions (docs/decisions/<area>.md),
  design rules (design/), procedures (.claude/skills/), history ("X was Y
  before 0.8": git and the issues have it). Each of those gets a row in
  "Where things are" instead.

  Replace every <...> and delete these comments.
-->

# <Project>

<Three lines: what it is, who uses it, the main technology.>

## How <maintainer> works

<!-- How decisions are made and reviewed, what needs asking, what doesn't.
     Short: the rules, not their history. -->

- <maintainer> is the product owner and merges every PR. Work on a branch,
  open a PR, stop.
- <Ask before changing anything listed under "Decisions" in an area file.>

## Commands

| To | Run |
| --- | --- |
| Install | `<npm ci>` |
| Type check and lint | `<npm run typecheck && npm run lint>` |
| Everything before a push | `<npm run check>` |
| Focused tests | `test-quiet` (`.handoff/tests.md`) |

## Testing

<!-- The repo's test protocol in a few lines: what runs when, the spec map,
     how a failing test is treated. Details go in .handoff/tests.md. -->

## Architecture rules

<!-- Only rules that hold across the whole codebase: layers, purity, where
     state lives, what may import what. -->

## Where things are

<!-- The routing table. One row per area of the spec map, plus design and
     the skills. Read the row's docs before working in that area; quote its
     decisions in task cards. Keep it current: a new area, decisions file or
     skill gets its row in the PR that adds it. -->

| Working on | Read first | Skill |
| --- | --- | --- |
| <the sequencer> | `docs/decisions/<sequencer>.md`, `docs/SPEC.md` §<5.38> | |
| <tile faces, trays, icons> | `design/<LAYOUT.md>`, `docs/decisions/<ui>.md` | `ui-design` |
| <a new module> | `docs/decisions/<modules>.md` | `new-module` |

## Where new knowledge goes

- A decision from grooming: its area's `docs/decisions/<area>.md`, in the PR
  that builds it. Current rules only, each with its issue number.
- A design rule: `design/`.
- A procedure done twice: a skill in `.claude/skills/<name>/`.
- A rule for every task: here, and only if it is one.

## Git

- Never push to `<main>` or force-push.
