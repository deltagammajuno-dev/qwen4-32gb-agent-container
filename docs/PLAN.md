# code-container plan

Decided with the maintainer on 2026-12-01. The editable copy of this plan is the Claude doc "Local LLM Dev Container Plan"; this file is the repo's snapshot for the build. Where the two disagree, ask the maintainer.

## Overview

One private repo holds a VS Code dev container, based on Anthropic's reference container. It runs a frontier planner (Claude Code or OpenAI's Codex CLI, each on its own subscription) and opencode on local models side by side, behind a default-deny firewall with an allowlist the maintainer edits. The local models run natively on the Mac through Ollama, using the Apple GPU. The container reaches them at `host.docker.internal:11434`.

The sandbox contains the agents: their shell commands, file edits and web fetches. Projects are cloned fresh into a container volume, never mounted from the Mac. At first, local guards in the container keep the agents off `main`, backed by a narrow token. A later step moves the agents to a bot account that GitHub itself blocks from pushing to the maintainer's repos.

```
Mac (32 GB)
├── Ollama (Apple GPU): qwen3.8:27b (strong), qwen3-coder:30b (fast)
└── Docker Desktop
    └── Dev container
        ├── Claude Code or Codex CLI (planner)
        ├── opencode (local executor) ──► host.docker.internal:11434
        └── Firewall (allowlist only) ──► GitHub, Anthropic / OpenAI, allowlisted sites
```

## Decisions

| Area | Decision | Why |
| --- | --- | --- |
| Base | Anthropic's reference dev container, kept lean | Official, three files, easy to understand fully |
| Agents | Planner: Claude Code (Claude Pro) or Codex CLI (ChatGPT Plus). Executor: opencode on Ollama | Both plans include their CLI: no API credits, no API keys in the container |
| Model host | Ollama on the Mac, outside the container | Docker on macOS can't use the Apple GPU |
| Strong model | `qwen3.8:27b` (dense, about 17 GB at 4-bit) | Best coder that fits 32 GB; slow (about 12 tok/s) |
| Fast model | `qwen3-coder:30b` (MoE, 3.3B active, about 19 GB) | Much quicker per token; good for small tasks |
| Network | Default-deny firewall + editable allowlist file | Limits where a hijacked agent can send secrets |
| Code | Repos cloned into a container volume | Mac files stay out of reach |
| GitHub | Now: narrow token + local guards (pre-push hook, deny rules). Later: bot account in a free org | Simple to start; GitHub enforcement added later at no cost; the maintainer merges |
| Runtime | Docker Desktop + VS Code Dev Containers | What the maintainer already uses |
| Repo | This repo, private; protecting `main` can wait | Mostly maintained by Claude, so it needs less scrutiny than the project repos the local models will work in |

Only one model fits in memory at a time; Ollama swaps them when you switch.

## Plan for the maintainer (one-time setup)

1. **Install host tools.** Docker Desktop, VS Code with the Dev Containers extension, Ollama (Mac app), Git, GitHub CLI (`brew install gh`).
2. **Tune Ollama, then restart it.** Context length 64K in Ollama's settings (or `launchctl setenv OLLAMA_CONTEXT_LENGTH 65536`). Optional: `launchctl setenv OLLAMA_FLASH_ATTENTION 1` and `launchctl setenv OLLAMA_KV_CACHE_TYPE q8_0`.
3. **Pull and smoke-test both models.** `ollama pull qwen3.8:27b`, `ollama pull qwen3-coder:30b`, then `ollama run qwen3-coder:30b "write a bash one-liner that counts lines in *.py"`.
4. **Cap Docker's memory** at about 6 GB (Resources → Memory). The model lives outside Docker and needs 18 to 22 GB.
5. **Later, optional: protect this repo's main.** Not needed now: Claude maintains this repo and you merge its PRs. The guards that matter are for the project repos (steps 6 and 9).
6. **Create a narrow GitHub token.** Fine-grained, limited to the repos the agents work on: Contents, Pull requests and Issues read/write, Metadata read. Administration off. 90-day expiry. On private repos GitHub won't stop a push to main; the local guards do until step 9.
7. **Hand the build to Claude Code** in this repo. `CLAUDE.md` points it at the build spec below.
8. **First launch.** Clone this repo, open it in VS Code, Dev Containers: Reopen in Container. Inside:
   - `claude` and sign in with the Claude Pro account, never an API key. Optionally `codex` and choose Sign in with ChatGPT. `/status` in each should name the plan.
   - `gh auth login --with-token`, pasting the token from step 6.
   - `git config --global user.name` and `user.email`.
   - `verify`.
9. **Later: let GitHub enforce the rules.** Create a free GitHub organization and transfer the product repos into it; allow forking of private repos; create a second GitHub account for the agents (e.g. `my-agent-bot`, with two-factor auth) and give it the **Triage** role, base permission No access; in the container, `gh auth login` as the bot and use `clone --fork`. PRs then come from the bot's forks; the maintainer merges as themselves.

## Build spec (for the agent building this repo)

**Goal.** A VS Code dev container derived from Anthropic's reference container (`anthropics/claude-code`, `.devcontainer/`) that runs Claude Code, Codex CLI and opencode behind a default-deny firewall. Models are served by Ollama on the macOS host at `http://host.docker.internal:11434`. Start by fetching the current reference files; don't write them from memory.

**Ground rules.** Work on a branch named `build/initial-container`. Pin every tool version. Don't add CI. Open a PR and stop; the maintainer merges.

| Path | Contents |
| --- | --- |
| `.devcontainer/Dockerfile` | The reference Dockerfile, plus opencode (`npm i -g @opencode/cli@<pinned>`; opencode 2.x moved there from `opencode-ai`, which is now the old 1.x line), OpenAI's Codex CLI (`npm i -g @openai/codex@<pinned>`) and Playwright's Chromium for e2e suites. Keep its GitHub CLI, zsh and git-delta. |
| `.devcontainer/devcontainer.json` | The reference config: `NET_ADMIN`/`NET_RAW` caps and the firewall at `postStartCommand`. Named volumes for `/workspace`, `~/.claude`, `~/.codex`, `~/.config/opencode`, `~/.local/share/opencode`, `~/.config/gh` and shell history. Set `OLLAMA_HOST=http://host.docker.internal:11434`. Never set `ANTHROPIC_API_KEY` or `OPENAI_API_KEY`, and unset them if inherited, so both CLIs bill the subscriptions. Install the Claude Code VS Code extension. |
| `.devcontainer/init-firewall.sh` | The reference script, changed to read domains from `allowlist.txt` instead of a hard-coded list. Always allow the host gateway (port 11434) and GitHub's published IP ranges. End by proving a blocked site fails and an allowed one works, as the reference does. |
| `.devcontainer/allowlist.txt` | One domain per line, `#` comments. Seed: `api.anthropic.com`, `statsig.anthropic.com`, `sentry.io`, `registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org`, `opencode.ai`, `models.dev`, `api.exa.ai`, `mcp.exa.ai`, `developer.mozilla.org`, `docs.python.org`, `nodejs.org`, plus OpenAI's API and sign-in domains for Codex from Codex's current docs (at least `api.openai.com`, `auth.openai.com`, `chatgpt.com`). Also `claude.ai`, `claude.com`, `platform.claude.com` (Claude subscription sign-in) and the reference's VS Code marketplace domains. Domains added with `allow` go to a second list in a Docker volume. |
| `.devcontainer/opencode.json` | Ollama as a custom OpenAI-compatible provider (`local`, package `@opencode/ai/providers/openai-compatible` in opencode 2.x) at `http://host.docker.internal:11434/v1`, with the built-in `ollama` provider disabled because it replaces configured models with discovered ones. Models `qwen3.8:27b` (default) and `qwen3-coder:30b`, tool calling on. Web search through Exa. Copied into `~/.config/opencode/` on create. |
| `.devcontainer/claude-settings.json` | Claude Code deny rules: pushes to `main` or to an `upstream` remote, force pushes, `git branch -D main`, `gh repo delete`, `gh api -X DELETE`. Installed as managed settings in `/etc/claude-code/`, with `forceLoginMethod: claudeai`. A backstop with the hook until the bot account exists. `.devcontainer/opencode-policies.json` holds the same refusals for opencode, installed in `/etc/opencode/`. |
| `.devcontainer/git-hooks/pre-push` | Refuses any push to `main` or `master`, force pushes, and any push to an `upstream` remote. Enabled for every repo with `git config --system core.hooksPath` (root-owned `/etc/gitconfig`). A repo that sets its own `core.hooksPath` (husky) bypasses it; `clone` and `verify` warn. |
| `templates/handoff/` | The handoff kit for project repos (below): `PLANNER.md` complete and vendor-neutral, plus templates for `AGENTS.md`, `tests.md` and the task card, each with short instructions in comments. |
| `bin/allow` | `allow <domain>`: appends to the allowlist and reloads the firewall. |
| `bin/model` | `model strong` or `model fast`: switches opencode's default model. |
| `bin/clone` | `clone org/repo`: clones into `/workspace`; warns if the repo has no `.handoff/` and offers to copy in `PLANNER.md`. `clone --fork org/repo` (bot stage): forks to the signed-in account with `gh repo fork --clone`, keeping the original as `upstream`. |
| `bin/handoff` | `handoff <issue>`: fetches the issue's latest `## Task card` comment, checks out the card's branch, starts opencode with the card as its first message. |
| `bin/test-quiet` | Runs the commands in the repo's `.handoff/tests.md` and prints only each failing test's name and first few error lines. When `tests.md` names a focused-test selector (a script that picks the specs for a branch's changes), it runs that selector's specs instead of guessing. |
| `bin/verify` | The checks under Verification, pass or fail for each. |
| `README.md` | Setup, daily use, the handoff kit, editing the allowlist, the Codex sign-in that works in a container (look up a device-code login in Codex's docs), and the later switch to the bot account. |

**Done means** the container builds, `verify` passes every check, and the PR description lists anything that differed from this spec and why.

## Handoff kit

Every project repo gets a small kit so a frontier model (Claude or any other) can prepare work for the local model, and the local model can pick it up without reading the project's full docs. Plain markdown and shell, nothing tied to one vendor.

Why: on a project #153 a local model could likely do the mechanical changes, but that repo's `CLAUDE.md` (703 lines) and `SPEC.md` (2,278 lines) would fill most of a 64K context, and deciding which of 11 failed e2e tests were expected took judgment. The planner reads and judges once, then hands over a short card.

| File | What it is | Who writes it |
| --- | --- | --- |
| `.handoff/PLANNER.md` | Instructions for the planner, whatever tool it runs in. It starts by reading the project's full docs (`CLAUDE.md`, the spec), because Codex and opencode load only the short `AGENTS.md`. Then: onboarding a repo, when to hand off, the task card format, how to review. | Copied from this repo, same in every project |
| `AGENTS.md` (project root) | The local agent's brief, about 150 lines at most: the project in three lines, commands, layout, test helpers with one short example, the hard rules. | The planner, once per repo |
| `.handoff/tests.md` | Focused and full test commands, the repo's focused-test selector if it has one (a project: `node scripts/e2e-specs.mjs`), how to regenerate fixtures, the baseline of tests already failing, and the result of the scoping check below. | The planner, once per repo |
| Task card | One per handoff, posted as an issue comment headed `## Task card`. | The planner, per issue |

**Onboarding a repo (planner, once).** Read the repo's docs. Write `AGENTS.md` and `.handoff/tests.md`. Run the test suite once and record failures as the baseline. Then check that the tests are scoped (below). Open a PR; the maintainer merges.

**Scoped tests (planner, at onboarding).** A local model can only follow a task card if a change breaks the tests the card predicts and no others. So each rule should have one owning test, tests should reach UI controls by id rather than by assumed layout (which tab, which position), and each test should set up the state it reads rather than rely on defaults. To check, temporarily reorder something many tests touch, such as a tray's tabs, run the suite, and count the failures; don't commit the change. If many tests fail besides the owner, file and fix a scoping cleanup before handing off work in that area. a project #159 is the model: before it, rotating every module's tabs broke 38 tests; after it, only each module's one owning test. Record the result in `tests.md`.

**When to hand off.** Hand off well-specified changes to a known set of files, about 300 changed lines or fewer, with tests that follow existing patterns. Keep with the planner: design or UX judgment, unclear requirements, shared architecture, docs in the repo's house style, and deciding whether a failing test is a regression. Split bigger work into cards that each end with focused tests green.

**A task card holds:**

1. The issue number and branch, e.g. `local/153-bar-limit`.
2. The goal in one or two sentences.
3. Decisions already made in the issue and its comments, quoted briefly.
4. Each file to change, the function or line to find, and the exact change.
5. Out of scope: what not to touch.
6. Expected test changes: each test that should now fail and its new expectation. Any other failure is a stop.
7. Commands to run, focused tests first.
8. Done: listed tests green, `check` passing, a PR that names every test it edited.
9. Stop and report when an unexpected test fails twice, a change needs a file not on the card, or the same step fails three times.

**Review (planner).** Read the test-expectation changes first, then the code. Run the full suite once. Write docs, set the version, finish the PR description. The maintainer merges.

## Day-to-day use

| To do this | Run |
| --- | --- |
| Start a project | `clone owner/repo`, then `cd /workspace/repo` |
| Onboard a repo for handoffs | Ask the planner to follow `.handoff/PLANNER.md` |
| Planning, tricky code, reviews | `claude` (or `codex`) |
| Run a task card on the local model | `handoff 153` |
| Strong / fast local model | `model strong` / `model fast` |
| Tests with short output | `test-quiet` |
| Let agents reach a new site | `allow docs.example.com` |
| Check everything works | `verify` |

## Verification and risks

`verify` checks:

- `curl https://example.com` fails and `curl https://api.github.com` succeeds.
- `curl http://host.docker.internal:11434/api/tags` lists both models.
- A tool-calling smoke test: opencode, on each model, creates a file when asked instead of describing it.
- `gh pr create` works on a test branch, and the pre-push hook refuses `git push origin main`.
- Nothing from the Mac's home folder is visible, and no `ANTHROPIC_API_KEY` or `OPENAI_API_KEY` is set.

| Risk | What to do |
| --- | --- |
| A container can't stop a hijacked agent leaking what's inside it, credentials included | Narrow, short-lived token; the allowlist limits where data can go |
| The firewall resolves IPs at startup; CDN sites change IPs | Rebuild or rerun `allow` if an allowed site stops loading |
| Web research is limited to allowlisted sites | Add docs sites with `allow` as needed |
| Local models fumble long multi-step tool use | Small, scoped task cards; planning stays with the frontier model |
| Memory is tight with a 27B model, long context and VS Code | `model fast`, or context 32K, if the Mac swaps |
| Some models' tool calling breaks under Ollama (Gemma 4 did in April 2026) | Stick to the two tested models; rerun the smoke test after updates |
| Until step 9, only local guards keep agents off main on private repos | Narrow token; review PRs before merging |
| Subscription limits: Claude Pro's five-hour and weekly limits are shared with the Claude apps; Codex draws on the ChatGPT plan's allowance | Decline API-credit prompts to stay on the plans |
| Codex sign-in inside a container | `codex login --device-auth`, after turning on device code login in ChatGPT's security settings; fallback is copying `~/.codex/auth.json` from the Mac |
| VS Code Dev Containers passes the Mac's git and Docker credentials and SSH agent into containers by default | Turn off `dev.containers.copyGitConfig`, `dev.containers.gitCredentialHelperConfigLocation` (`none`) and `dev.containers.dockerCredentialHelper` in the Mac's VS Code settings; the container blanks `SSH_AUTH_SOCK`; `verify` checks |

## Sources

- [Claude Code: development containers](https://code.claude.com/docs/en/devcontainer)
- [Trail of Bits: claude-code-devcontainer](https://github.com/trailofbits/claude-code-devcontainer)
- [Stitchuuuu: devcontainer-tools](https://github.com/Stitchuuuu/devcontainer-tools) (source of the cloud/local switch idea)
- [ChrisSc: devcontainer](https://github.com/ChrisSc/devcontainer) (clone-into-volume pattern)
- [opencode web search docs](https://opencode.ai/docs/websearch/)
- [joyki/opencode-ui](https://hub.docker.com/r/joyki/opencode-ui) (opencode with Ollama via host.docker.internal)
- [Best local LLMs for coding by memory tier](https://aventail.co.uk/guides/best-local-llms-for-coding), [Best Ollama models 2026](https://www.morphllm.com/best-ollama-models)
- [Qwen3.8-27B speed under Ollama on an M4 Pro](https://huggingface.co/Qwen/Qwen3.8-27B/discussions/80)
- [Gemma 4 tool-calling issue under Ollama](https://gist.github.com/daniel-farina/87dc1c394b94e45bb700d27e9ea03193)
- [GitHub: permissions and visibility of forks](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/working-with-forks/about-permissions-and-visibility-of-forks), [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans)
- [Use Claude Code with your Pro or Max plan](https://support.claude.com/en/articles/11145838-using-claude-code-with-your-pro-or-max-plan), [Using Codex with your ChatGPT plan](https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan)
