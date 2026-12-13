---
name: <skill-name>
description: <One or two sentences an agent matches its task against: what the procedure does and when to use it, e.g. "Add a new module to the patch: its table, registration, tile, audio, icon, spec map and tests. Use whenever a task card or issue adds a module type.">
---

<!--
  SKILL.md template (code-container handoff kit).

  A skill is a procedure: the steps for a task that recurs, with links to
  where the rules are. Copy this to .claude/skills/<skill-name>/SKILL.md;
  the folder name and `name` must match. Claude Code and opencode both load
  skills from .claude/skills/: each session sees only the name and
  description until the skill is used.

  - Steps and links, never rules. "Read docs/decisions/modules.md" is right;
    copying its rules here makes a second home that drifts.
  - About 150 lines at most (`kit-check` warns past that).
  - Write a skill when a procedure has been done twice, or two task cards
    spelled out the same steps. Route it from CLAUDE.md's "Where things are".
  - A task card that matches a skill says "load the <skill-name> skill
    first": a local model may not choose it on its own.

  Replace every <...> and delete this comment.
-->

# <Skill title>

## Before you start

Read:
- `<docs/decisions/<area>.md>`: <what it decides for this task>
- `<design/LAYOUT.md>`: <which part>

## Steps

1. <Step, naming the file and what to do in it.>
2. <Step.>
3. Map any new source file in `<e2e/specmap.json>` (the map check fails
   otherwise).
4. <Tests to add, following `<src/core/example.test.ts>`.>

## Check

- <How to see it worked: a unit test, a spec, a screenshot to compare
  with the design docs.>
