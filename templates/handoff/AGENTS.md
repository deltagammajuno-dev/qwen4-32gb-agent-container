<!--
  AGENTS.md template (code-container handoff kit).

  The planner writes this once per repo, at the repo root, and keeps it
  current. It is the local executor's whole brief: opencode and Codex load
  this file and nothing else, into a context of about 64K tokens.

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

<!-- Exactly what to type. Keep test commands in sync with .handoff/tests.md. -->

| To | Run |
| --- | --- |
| Install | `<npm ci>` |
| Focused tests | `test-quiet` (reads `.handoff/tests.md`) |
| One test file | `test-quiet focused <path/to/file.spec.ts>` |
| Full suite | `test-quiet full` |
| Lint and type check | `<npm run check>` |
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
