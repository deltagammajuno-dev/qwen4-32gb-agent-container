# qwen4-32gb-agent-container

A VS Code dev container for coding agents: a frontier planner (Claude Code or Codex CLI, on subscriptions) and opencode on local Qwen models served on the Mac host (Qwen4 on oMLX by default, Ollama as the fallback), behind a default-deny firewall with an editable allowlist.

## Read first

`docs/PLAN.md` is the full plan. The **Build spec** section is your task until the container exists; the **Handoff kit** section defines `templates/handoff/`.

## How to work here

- The maintainer (whoever owns this copy of the repo) merges every PR. Work on a branch, open a PR, stop.
- Never push to `main` or force-push.
- No CI on branches (prerelease). Don't add CI.
- Fetch Anthropic's current reference dev container (`anthropics/claude-code`, `.devcontainer/`) before writing those files; don't reproduce them from memory. Check Codex CLI's and opencode's current docs for install, config and sign-in details.
- Pin every tool version.
- No API keys anywhere: `ANTHROPIC_API_KEY` and `OPENAI_API_KEY` must never be set, so Claude Code and Codex use the maintainer's Claude Pro and ChatGPT Plus plans.
- If the spec and current reality disagree (a package renamed, a domain moved), follow reality and say so in the PR.
- Keep `README.md` in plain, numbered steps for someone setting this up on a new Mac.
- When the build is done, keep `docs/PLAN.md` accurate as things change.
