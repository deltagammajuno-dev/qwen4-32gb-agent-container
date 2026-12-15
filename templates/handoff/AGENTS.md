<!--
  AGENTS.md template (code-container handoff kit).

  The planner writes this once per repo, at the repo root, and keeps it
  current. It is the local executor's whole brief: opencode and Codex load
  this file and nothing else, into a context of about 128K tokens.

  - Keep it to about 150 lines. Point to the full docs; don't copy them.
  - Write commands exactly as they are typed.
  - Replace every <...> and delete these comments.
-->

# AGENTS.md

## The project

<Three lines: what it is, who uses it, the main technology.>

Full docs, for the planner: `CLAUDE.md`, `<SPEC.md>`. You don't need to read
them; your task card has what you need.

## Commands

<!-- Exactly what to type. Keep test commands in sync with .handoff/tests.md.
     "Lint and type check" must not run tests or a build: the executor runs it
     while working, and the tests separately. -->

| To | Run |
| --- | --- |
| Install | `<npm ci>` |
| Focused tests | `test-quiet` (reads `.handoff/tests.md`) |
| One test file | `test-quiet focused <path/to/file.spec.ts>` |
| Full suite | `test-quiet full` |
| Lint and type check (no tests) | `<npm run typecheck && npm run lint>` |
| Everything before the PR | `<npm run check>` (once, at the end) |
| Run the app | `<npm run dev>` |

## Layout

<!-- Only the directories a task card is likely to name. One line each. -->

- `<src/>`: <what lives here>
- `<tests/>`: <unit tests; e2e in tests/e2e/>
- `<scripts/>`: <build and helper scripts>

## Test helpers

<!-- The helpers tests use, and one short example that follows the repo's
     patterns: ids not positions, each test sets up its own state. -->

- `<helperName(args)>`: <what it does>

```<lang>
<a short, typical test, 10 to 20 lines>
```

## Hard rules

<!-- Rules the executor must never break. Keep the last three. -->

- <Project rule, e.g. "Never edit generated files in src/gen/; regenerate them.">
- Work only on the branch your task card names. Never push to `main`, never
  force-push, never merge.
- Change only the files your task card lists. If you need another file, stop
  and report.
- If an unexpected test fails twice, or the same step fails three times,
  stop and report what happened. Don't work around it.
- Run one test or check command at a time, in the foreground, and wait for
  it to finish. Never run tests in the background or start another command
  while they run: two at once slow each other until tests time out.
- Run only the tests your card names, and never the full suite unless the
  card names it. Your test runs are the evidence the review reads: run each
  card command in full and let it finish.
- If the card says to load a skill, load it before anything else.
- Never edit docs (`CLAUDE.md`, `AGENTS.md`, `README.md`, `docs/`, `design/`,
  `.handoff/`, skills). End the PR description with `## Behavior changes`:
  what now behaves differently, in a few lines, or "None". The reviewer
  updates the docs from it.
- If a PR is already open from your branch (an earlier card of the same
  issue), push to it and add your card to its description; don't open
  another.
