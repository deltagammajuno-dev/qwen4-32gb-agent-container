# code-container plan

The design record for this repo: what was decided, why, and what was measured. Decided on 2026-12-01; local models revised on 2026-12-10 (Qwen4 on oMLX as the default, the Ollama models kept as the fallback). `README.md` has the setup steps.

## Overview

This repo holds a VS Code dev container, based on Anthropic's reference container. It runs a frontier planner (Claude Code or OpenAI's Codex CLI, each on its own subscription) and opencode on local models side by side, behind a default-deny firewall with an allowlist you edit. The local models run natively on the Mac, using the Apple GPU, through one of two model servers: **oMLX** running Qwen4-35B-A3B (the default) or **Ollama** running two smaller Qwen models (the fallback). The container reaches them at `host.docker.internal:8000` (oMLX) and `host.docker.internal:11434` (Ollama).

The sandbox contains the agents: their shell commands, file edits and web fetches. Projects are cloned fresh into a container volume, never mounted from the Mac. At first, local guards in the container keep the agents off `main`, backed by a narrow token. A later step moves the agents to a bot account that GitHub itself blocks from pushing to your repos.

```
Mac (32 GB, Apple silicon)
├── oMLX (Apple GPU, MLX): Qwen4-35B-A3B oQ4e + MTP, n-gram table on SSD    ← default
├── Ollama (Apple GPU): qwen3.8:27b (strong), qwen3-coder:30b (fast)        ← fallback
└── Docker Desktop
    └── Dev container
        ├── Claude Code or Codex CLI (planner)
        ├── opencode (local executor) ──► host.docker.internal:8000 (oMLX)
        │                                  or host.docker.internal:11434 (Ollama)
        └── Firewall (allowlist only) ──► GitHub, Anthropic / OpenAI, allowlisted sites
```

## Decisions

| Area | Decision | Why |
| --- | --- | --- |
| Base | Anthropic's reference dev container, kept lean | Official, three files, easy to understand fully |
| Agents | Planner: Claude Code (Claude Pro) or Codex CLI (ChatGPT Plus). Executor: opencode on a local model | Both plans include their CLI: no API credits, no Anthropic or OpenAI API keys in the container. (The one key in it is oMLX's, which only works against the Mac's own oMLX.) |
| Model hosts | oMLX on the Mac for Qwen4 (default); Ollama on the Mac for the fallback models. Both outside the container | Docker on macOS can't use the Apple GPU. Only oMLX can keep Qwen4's n-gram table on the SSD, which is what makes it fit in 32 GB |
| Default model | `mlx-community/Qwen4-35B-A3B-oQ4e-mtp`, pinned to revision `b2ba2a3`. Mixture of experts, 3B active per token. 22.4 GB in memory with SSD N-gram Offload (35.2 GB without) | Beats Qwen3.8-27B on Qwen's coding benchmarks (DeepSWE 61.8 vs 42.2, Terminal Bench 21.2 vs 5.6, NL2Repo 51.7 vs 42.3) and is much faster: 3B active parameters instead of 27B, plus multi-token prediction (MTP) |
| Context | 128K for Qwen4: oMLX's MoE Expert Offload at 90% resident, MTP on, KV compression off. opencode compacts with a 20% buffer | Chosen on 2026-12-14 (issue #8) over 64K at full speed. Offload frees about 2 GB and fits a 124K prompt under the ceiling; it costs about 30% of the decode speed (36 vs 52 tok/s). oMLX allows MTP beside offload for Qwen4, which keeps compression unnecessary |
| Fallback strong model | `qwen3.8:27b` on Ollama (dense, about 17 GB at 4-bit) | If Qwen4 or oMLX doesn't work out. Best coder that fits under Ollama; slow (about 12 tok/s) |
| Fallback fast model | `qwen3-coder:30b` on Ollama (MoE, 3.3B active, about 19 GB) | Much quicker per token; good for small tasks |
| Memory | GPU memory limit (`iogpu.wired_limit_mb`) raised from the default (about 75% of RAM, so about 24 GB) to 28 GB; oMLX's memory guard on custom, 27.5 GB; Docker at 3 GB with 1 GB swap; context 128K | Measured on 2026-12-11, 2026-12-12 and 2026-12-14 (below): a 62K-token prompt peaked at 25.1 GB with the container running, a 124K-token prompt with expert offload at 25.0 GB, and a 3-worker e2e suite fit in 3 GB even while Qwen4 read a 24K-token prompt. oMLX's other guard levels subtract other apps' memory and refuse to load Qwen4 on 32 GB |
| Trust Remote Code | On, for the pinned model revision only | Qwen4's tokenizer and chat format ship as Python in the model repo and run on the Mac, outside the sandbox. Read at `b2ba2a3`: a tokenizer, a chat formatter and a tool-call parser, with no network calls, subprocesses or file writes beyond the usual vocabulary save. Read them again before moving to a new revision |
| Network | Default-deny firewall + editable allowlist file | Limits where a hijacked agent can send secrets |
| Code | Repos cloned into a container volume | Mac files stay out of reach |
| GitHub | Now: narrow token + local guards (pre-push hook, deny rules). Later: bot account in a free org | Simple to start; GitHub enforcement added later at no cost; you merge |
| Runtime | Docker Desktop + VS Code Dev Containers | Common on macOS, and VS Code's container support is mature |
| Repo | This repo, private; protecting `main` can wait | Mostly maintained by Claude, so it needs less scrutiny than the project repos the local models will work in |

Only one model fits in memory at a time, across both servers: never have a model loaded in oMLX and in Ollama at once. Ollama unloads a model after 5 idle minutes; `ollama stop <model>` unloads it at once. In oMLX, unload from the menu bar app or the admin page.

### Memory on 32 GB (measured 2026-12-11)

Qwen4 loaded takes 21.2 GB. Qwen4 prompts, measured with the container running, GPU limit 28 GB, oMLX custom ceiling 27.5 GB:

| Prompt | Time | oMLX peak | oMLX pressure | Swap written / read back |
| --- | --- | --- | --- | --- |
| 1,900 tokens | about 10 s | 22.9 GB | soft | none |
| 24,187 tokens | 34 s | 23.5 GB | soft | 278 MB / 16 MB |
| 45,412 tokens | 55 s | under 25 GB | ok | 155 MB / 22 MB |
| 62,046 tokens | 93 s | 25.1 GB | soft (hard limit never reached) | 946 MB / 95 MB |

Without expert offload, generation runs at about 60 tokens per second on short prompts. Re-measured on 2026-12-14 with `host/measure-context`, same settings: 1,509 tokens peaked at 23.0 GB, 61,664 tokens took 75 s and peaked at 25.1 GB, and decode ran at 52 tok/s. oMLX reads a long prompt in smaller chunks to stay under its ceiling, so memory grows slowly with prompt length; at the earlier limits (26 GB GPU, 25 GB ceiling) a 45K prompt hit the hard limit and took 82 s. The container used about 310 MB with opencode running. Long prompts push about 1 GB of other apps' memory to swap with little read back, and macOS drops parts of the n-gram table from its file cache, which oMLX then re-reads from the SSD.

### 128K with MoE Expert Offload (measured 2026-12-14)

oMLX 0.8.5, MoE Expert Offload at 90% resident, Lightning MTP on (oMLX allows it beside offload for Qwen4), KV compression off, memory guard 27.5 GB. Measured with `host/measure-context`, one run per size:

| Prompt | Context cap | Read time | oMLX peak | Swap grew | Decode |
| --- | --- | --- | --- | --- | --- |
| 1,517 tokens | 93,000 | 3 s | 21.1 GB | none | 39 tok/s |
| 61,279 tokens | 93,000 | 62 s | 24.8 GB | 886 MB | |
| 91,298 tokens | 93,000 | 103 s | 24.0 GB | 247 MB | |
| 1,517 tokens | 128,000 | 4 s | 21.6 GB | none | 36 tok/s |
| 123,564 tokens | 128,000 | 144 s | 25.0 GB | 1.6 GB | |

Without offload (same day, same script): 1,509 tokens at 23.0 GB, 61,664 tokens in 75 s at 25.1 GB, 52 tok/s. So offload frees about 2 GB with the model loaded and costs about 30% of decode speed; long prompts read no slower. Peaks don't grow steadily with prompt length (91K peaked below 62K), since oMLX reads long prompts in chunks: treat them as about ±0.5 GB. 80% residency and KV compression weren't needed for 128K and weren't measured.

Browser (e2e) tests in the container, measured on 2026-12-12 with Docker at 3 GB: a web app's 314-test Playwright suite on Chromium with 3 workers.

| Run | Time | Container peak | Mac minimum free | Swap written / read back |
| --- | --- | --- | --- | --- |
| E2E alone | 8.2 min | 2.57 of 2.9 GB | 9% | 788 MB / 33 MB |
| E2E while Qwen4 reads a 24K-token prompt | 8.1 min | 2.59 of 2.9 GB | 8% | 759 MB / 434 MB |

No processes were killed and no browsers crashed in either run. During the overlap Qwen4 answered in 51 s instead of 34 s. At 2 GB, the same suite with the default worker count ran out of memory and Linux killed processes in the container.

What this means: the rest of the Mac gets about 5 GB during long prompts. Keep heavy apps (a browser tab of several GB, Keynote) closed while the agent works; watch `vm_stat 5` for steadily climbing swap traffic; run e2e suites with 3 workers. The n-gram table is read from the SSD, so keep the model on the internal SSD.

## Setup (one time)

Steps 3 to 6 set up Qwen4 on oMLX. Step 7 sets up the Ollama fallback; you already have Ollama, so do it now or only if Qwen4 doesn't work out.

1. **Install host tools.** Docker Desktop, VS Code with the Dev Containers extension, Ollama (Mac app, already installed), Git, GitHub CLI and the Hugging Face CLI: `brew install gh hf`.
2. **Stop VS Code passing your Mac's logins into containers.** In VS Code's user settings (JSON) add `"dev.containers.copyGitConfig": false`, `"dev.containers.gitCredentialHelperConfigLocation": "none"` and `"dev.containers.dockerCredentialHelper": false`. Otherwise the agents could act as you on GitHub instead of with the narrow token.
3. **Raise the GPU memory limit to 28 GB.** By default macOS lets the GPU use about 75% of RAM (about 24 GB here); Qwen4 with a 128K context needs more. Try it for this session first:

   ```sh
   sudo sysctl iogpu.wired_limit_mb=28672
   ```

   It resets on reboot. To make it permanent, install the LaunchDaemon from this repo (`host/local.iogpu.wired-limit.plist`, see the build spec):

   ```sh
   sudo cp host/local.iogpu.wired-limit.plist /Library/LaunchDaemons/
   sudo chown root:wheel /Library/LaunchDaemons/local.iogpu.wired-limit.plist
   sudo chmod 644 /Library/LaunchDaemons/local.iogpu.wired-limit.plist
   sudo launchctl bootstrap system /Library/LaunchDaemons/local.iogpu.wired-limit.plist
   ```

   Check with `sysctl iogpu.wired_limit_mb` (should print 28672). To undo: `sudo launchctl bootout system/local.iogpu.wired-limit`, delete the plist, then `sudo sysctl iogpu.wired_limit_mb=0` (0 means the macOS default).
4. **Install oMLX 0.8.5 and download Qwen4.**
   - Download `oMLX-0.8.5-macos26-27.dmg` from [the v0.8.5 release](https://github.com/jundot/omlx/releases/tag/v0.8.5), drag oMLX to Applications and open it. In the Welcome screen, choose `~/.omlx/models` as the model directory and start the server. Decline the app's update prompts: the version is pinned, and updates happen deliberately (then rerun `verify`).
   - Download the model at the pinned revision (35 GB; keep it on the internal SSD, which serves the n-gram table on every token):

     ```sh
     hf download mlx-community/Qwen4-35B-A3B-oQ4e-mtp \
       --revision b2ba2a33a33b9885ec2795ad418bcf54735499d1 \
       --local-dir ~/.omlx/models/Qwen4-35B-A3B-oQ4e-mtp
     ```

     Or run `host/get-qwen4`, which does the same and also checks that the model's Python files match the reviewed ones (by SHA-256).
   - Restart oMLX (`~/.omlx/bin/omlx restart`) so it picks up the model: it skips a model it sees mid-download and only rescans on restart (found 2026-12-11).
5. **Configure Qwen4 in oMLX.** Open the admin page at <http://localhost:8000/admin>, go to Settings → Model Settings, and click the model's settings icon ("Sampling Settings"). The dialog's sections are Model Settings, Acceleration, Memory Saving and Advanced Settings; Pin is a toggle in the model list. Set:

   | Setting (oMLX's key) | Value | Why |
   | --- | --- | --- |
   | Trust Remote Code (`trust_remote_code`) | On | Its tokenizer ships as code; reviewed at the pinned revision |
   | SSD N-gram Offload (`qwen4_ple_ssd_offload`) | On | Keeps the 12.8 GB n-gram table on the SSD: 22.4 GB in memory instead of 35.2 GB |
   | MTP (`mtp_enabled`) | On | Multi-token prediction: faster generation, same output |
   | Context Window (`max_context_window`) | 128000 | Matches opencode's 128K; can be set once in Global Settings instead |
   | MoE Expert Offload (`moe_expert_offload_enabled`, `moe_expert_offload_resident_fraction`), under Experimental Features | On, 0.9 | Streams 10% of the experts from the SSD: frees about 2 GB for 128K of context; about 30% slower decode (measured 2026-12-14) |
   | Model alias (`model_alias`) | `qwen4-35b-a3b` | The name the container asks for |
   | Pin (`is_pinned`, a toggle in the model list) | On while using the container; off otherwise | Avoids a one-minute reload after each idle spell; off frees 21 GB on other days |
   | KV cache compression | Off | oMLX's settings dialog won't combine MTP with KV compression in any format, 8-bit (Affine8) included: "they patch the same path MTP relies on". An oMLX limitation, not a Qwen4 bug |

   **128K context: expert offload on, MTP on, compression off.** oMLX can't run Lightning MTP with KV cache compression in any format (TurboQuant, Affine4 or Affine8, which are one switch); its settings dialog says they "patch the same path MTP relies on". It's an oMLX limitation, not a Qwen4 bug. MoE Expert Offload is different: oMLX lets it run beside MTP for Qwen4 (checked 2026-12-14). Offload frees about 2 GB, and Qwen4's cache is small, so a 124K-token prompt peaked at 25.0 GB, under the 27.5 GB ceiling, without compression. The price is speed: about 36 tokens per second instead of about 52 without offload. If you'd rather have the speed than the context, turn MoE Expert Offload off, set the Context Window to `65536`, set the `qwen4-35b-a3b` model's `limit.context` in `.devcontainer/opencode.json` to `65536`, and rebuild the container.

   And in oMLX's global settings: keep the server on `127.0.0.1:8000` (it listens only on this Mac); note its API key, which the oMLX app sets up and requires on every request, even from this Mac (found 2026-12-11); set the SSD cache limit to 20 GB (its default is half your free disk); set the memory guard to **custom, 27.5 GB** (safe, balanced and aggressive subtract other apps' memory and refuse to load Qwen4 on 32 GB); then restart the oMLX server (`~/.omlx/bin/omlx restart`) so the guard takes effect.
6. **Smoke-test Qwen4.**

   ```sh
   read -rs OMLX_KEY    # paste oMLX's API key
   curl -s localhost:8000/v1/models -H "Authorization: Bearer $OMLX_KEY" | jq -r '.data[].id'   # lists qwen4-35b-a3b
   curl -s localhost:8000/v1/chat/completions -H "Authorization: Bearer $OMLX_KEY" -H 'Content-Type: application/json' \
     -d '{"model":"qwen4-35b-a3b","max_tokens":300,"messages":[{"role":"user","content":"write a bash one-liner that counts lines in *.py"}]}' \
     | jq -r '.choices[0].message.content'
   ```

   Watch Activity Monitor → Memory while it answers: memory pressure should stay green or yellow. oMLX's dashboard shows tokens per second.
7. **Fallback: set up the Ollama models.** Tune Ollama, then restart it: context length 64K in Ollama's settings (or `launchctl setenv OLLAMA_CONTEXT_LENGTH 65536`); optional `launchctl setenv OLLAMA_FLASH_ATTENTION 1` and `launchctl setenv OLLAMA_KV_CACHE_TYPE q8_0`. Then `ollama pull qwen3.8:27b`, `ollama pull qwen3-coder:30b` and `ollama run qwen3-coder:30b "write a bash one-liner that counts lines in *.py"`. Unload it afterwards (`ollama stop qwen3-coder:30b`) before using Qwen4.
8. **Set Docker's memory to 3 GB and swap to 1 GB** (Settings → Resources; CPUs at the maximum). Qwen4 needs up to about 25 GB on long prompts. 3 GB fits the agents plus an e2e suite with 3 workers (measured above).
9. **Later, optional: protect this repo's main.** Not needed now: Claude maintains this repo and you merge its PRs. The guards that matter are for the project repos (steps 10 and 13).
10. **Create a narrow GitHub token.** Fine-grained, limited to the repos the agents work on: Contents, Pull requests and Issues read/write, Metadata read. Administration off. 90-day expiry. On private repos GitHub won't stop a push to main; the local guards do until step 13.
11. **Hand the build to Claude Code** in this repo. `CLAUDE.md` points it at the build spec below.
12. **First launch.** Clone this repo, open it in VS Code, Dev Containers: Reopen in Container. Inside:
    - `claude` and sign in with the Claude Pro account, never an API key. Optionally `codex login --device-auth` and sign in with ChatGPT. `/status` in each should name the plan.
    - `gh auth login --with-token`, pasting the token from step 10, then `gh auth setup-git`.
    - `git config --global user.name` and `user.email`.
    - `model omlx-key <key>` with oMLX's API key, then `model` (should show Qwen4 served).
    - `verify --repo owner/repo`.
13. **Later: let GitHub enforce the rules.** Create a free GitHub organization and transfer the product repos into it; allow forking of private repos; create a second GitHub account for the agents (e.g. `my-agent-bot`, with two-factor auth) and give it the **Triage** role, base permission No access; in the container, `gh auth login` as the bot and use `clone --fork`. PRs then come from the bot's forks; you merge as yourself.

## Build spec (for the agent building this repo)

**Goal.** A VS Code dev container derived from Anthropic's reference container (`anthropics/claude-code`, `.devcontainer/`) that runs Claude Code, Codex CLI and opencode behind a default-deny firewall. Models are served on the macOS host by oMLX at `http://host.docker.internal:8000` (default: Qwen4) and Ollama at `http://host.docker.internal:11434` (fallback). Both are optional at build time: everything must work with either one running. Start by fetching the current reference files; don't write them from memory.

**Ground rules.** Work on a branch named `build/initial-container`. Pin every tool version. Don't add CI. Open a PR and stop; the maintainer merges.

| Path | Contents |
| --- | --- |
| `.devcontainer/Dockerfile` | The reference Dockerfile, plus opencode (`npm i -g @opencode/cli@<pinned>`; opencode 2.x moved there from `opencode-ai`, which is now the old 1.x line), OpenAI's Codex CLI (`npm i -g @openai/codex@<pinned>`) and Playwright's Chromium for e2e suites, with a stable path to it in `PW_CHROMIUM` (`/usr/local/bin/playwright-chromium`). Projects run e2e on that Chromium whatever their Playwright version; CI keeps its own browsers (a project's CI may test WebKit, for example). Keep its GitHub CLI, zsh and git-delta. |
| `.devcontainer/devcontainer.json` | The reference config: `NET_ADMIN`/`NET_RAW` caps and the firewall at `postStartCommand`. Named volumes for `/workspace`, `~/.claude`, `~/.codex`, `~/.config/opencode`, `~/.local/share/opencode`, `~/.config/gh` and shell history. Set `OMLX_HOST=http://host.docker.internal:8000`, `OLLAMA_HOST=http://host.docker.internal:11434` and `OPENCODE_DISABLE_FREE_MODELS=1` (also set in opencode's background service on create), and `NODE_OPTIONS=--max-old-space-size=2048` (the reference's 4096 is more than Docker's 3 GB). Never set `ANTHROPIC_API_KEY` or `OPENAI_API_KEY`, and unset them if inherited, so both CLIs bill the subscriptions. Install the Claude Code VS Code extension. |
| `.devcontainer/init-firewall.sh` | The reference script, changed to read domains from `allowlist.txt` instead of a hard-coded list. Always allow the Mac on ports 8000 (oMLX) and 11434 (Ollama), and GitHub's published IP ranges. End by proving a blocked site fails and an allowed one works, as the reference does. |
| `.devcontainer/allowlist.txt` | One domain per line, `#` comments. Seed: `api.anthropic.com`, `sentry.io` (`statsig.anthropic.com` dropped: it no longer resolves), `registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org`, `models.dev`, `api.exa.ai`, `mcp.exa.ai`, `developer.mozilla.org`, `docs.python.org`, `nodejs.org`, plus OpenAI's API and sign-in domains for Codex from Codex's current docs (at least `api.openai.com`, `auth.openai.com`, `chatgpt.com`). Also `claude.ai`, `claude.com`, `platform.claude.com` (Claude subscription sign-in) and the reference's VS Code marketplace domains. Domains added with `allow` go to a second list in a Docker volume. `opencode.ai` is deliberately **not** allowed (it was in the first seed): it serves OpenCode's hosted models, so blocking it keeps a run from reaching a cloud model by accident (2026-12-12). |
| `.devcontainer/opencode.json` | Two custom OpenAI-compatible providers (package `@opencode/ai/providers/openai-compatible` in opencode 2.x): `omlx` at `http://host.docker.internal:8000/v1` with model `qwen4-35b-a3b` (the default), and `ollama-mac` at `http://host.docker.internal:11434/v1` with `qwen3.8:27b` and `qwen3-coder:30b`. Tool calling on; context 128000 for Qwen4 and 65536 for the Ollama models, output 16384. `compaction.buffer` is `"20%"`: opencode compacts Qwen4 sessions at about 102K, leaving room for a 16K reply plus tool output, since it doesn't reserve `limit.output` separately (opencode's compaction docs, checked 2026-12-15). The buffer is global, so the 64K Ollama models get about 13K free instead of the default's 16K. Only the two local providers are enabled (`enabled_providers`; `disabled_providers` adds `ollama` and `opencode`). The built-in `ollama` provider stays disabled, because it replaces configured models with discovered ones. Web search through Exa. Copied into the image at build and into `~/.config/opencode/` on create, keeping the model chosen with `model`; an edit takes a rebuild, not a restart. |
| `.devcontainer/claude-settings.json` | Claude Code deny rules: pushes to `main` or to an `upstream` remote, force pushes, `git branch -D main`, `gh repo delete`, `gh api -X DELETE`. Installed as managed settings in `/etc/claude-code/`, with `forceLoginMethod: claudeai`. A backstop with the hook until the bot account exists. `.devcontainer/opencode-policies.json` holds the same refusals for opencode, installed in `/etc/opencode/`, where it also allows only the local providers (`provider.use`: deny `*`, allow `omlx` and `ollama-mac`); user and project configs can't override it. |
| `.devcontainer/git-hooks/pre-push` | Refuses any push to `main` or `master`, force pushes, and any push to an `upstream` remote. Enabled for every repo with `git config --system core.hooksPath` (root-owned `/etc/gitconfig`). A repo that sets its own `core.hooksPath` (husky) bypasses it; `clone` and `verify` warn. |
| `templates/handoff/` | The handoff kit for project repos (below): `PLANNER.md` complete and vendor-neutral, plus templates for `AGENTS.md`, `tests.md` and the task card, each with short instructions in comments. |
| `bin/allow` | `allow <domain>`: appends to the allowlist and reloads the firewall. |
| `bin/model` | `model qwen4` (default, oMLX), `model strong` or `model fast` (Ollama): switches opencode's default model. `model` alone shows the current one and whether its server answers. `model omlx-key <key>` stores oMLX's API key in opencode's config; the oMLX app requires one on every request. |
| `bin/clone` | `clone org/repo`: clones into `/workspace`; warns if the repo has no `.handoff/` and offers to copy in `PLANNER.md`. `clone --fork org/repo` (bot stage): forks to the signed-in account with `gh repo fork --clone`, keeping the original as `upstream`. |
| `bin/handoff` | `handoff <issue>`: fetches the issue's latest `## Task card` comment, checks out the card's branch, starts opencode with the card as its first message, on a private opencode server (`--standalone`). Refuses any model whose provider isn't `omlx` or `ollama-mac`, before touching the repo. `--run` and `--mini` pass `--model` explicitly; the full screen has no `--model` flag in opencode 2.4.3, so it relies on the config and the system policy. Afterwards it runs `handoff-stats` and posts the report on the branch's PR (or the issue), then has Claude Code review the PR headless (no tests; exit 4 if it flags code). `--plan` has Claude Code write the card from the issue first; `--review` runs only the review; `--check` reports on the repo's latest session. |
| `bin/kit-check` | Read-only check of a repo's handoff kit and agent context: kit files present and `PLANNER.md` matching the template, no template text left, size budgets (`CLAUDE.md` 200 lines, `AGENTS.md` and each skill 150), `CLAUDE.md`'s routing table naming every decisions file and skill, every path the docs name existing (from the repo root or `src/`, with or without an extension), `tests.md`'s commands and selector working and its optional `kitcheck:` line (the repo's own map check) passing, the baseline under 30 days old, skills' frontmatter. A "Shadow references" section warns on defer clauses, a spec still longer than an index after the fold (or a kit onboarded before it), history docs still routed from the kit files, decisions files or skills (code may cite them as the origin), unbannered or missing, citations (`tests.md`'s `anchors:` pattern) no live heading holds, routing rows with two homes for one area, and versions in decisions headings. `--review` adds a read-only Claude Code pass for knowledge in the wrong home. Exit 1 on any FAIL. Tests: `tests/kit-check.sh`. |
| `bin/handoff-stats` | Reads an opencode session from `~/.local/share/opencode/opencode.db` (Node's `node:sqlite`): the model of every turn, turns, tool calls by name and failures, tokens, model time, time to first token, streaming speed, and the branch's commits and diff stats, and each test or check command the executor ran with its time and result, as Markdown. Exits 2 if any turn ran on a non-local provider. |
| `bin/test-quiet` | Runs the commands in the repo's `.handoff/tests.md` and prints only each failing test's name and first few error lines. When `tests.md` names a focused-test selector (a script that picks the specs for a branch's changes), it runs that selector's specs instead of guessing. One run at a time per repo (a lock); a Playwright run stops if `PW_CHROMIUM` is missing. |
| `bin/verify` | The checks under Verification, pass or fail for each. |
| `host/` | Mac-side files, not used inside the container: `local.iogpu.wired-limit.plist` (the LaunchDaemon from step 3, setting `iogpu.wired_limit_mb=28672` at boot) and `get-qwen4` (downloads the pinned model revision with `hf`, checks the model's Python files against the reviewed SHA-256 checksums, then prints the oMLX settings from step 5) and `measure-context` (times prompts of given sizes on oMLX and prints a results row each: prompt tokens, read time, peak memory from the oMLX process's `footprint`, swap growth, decode tok/s; every prompt starts with a random tag so oMLX's prompt cache can't serve it). |
| `README.md` | Setup (including oMLX, Qwen4 and the GPU limit, with Ollama as the fallback), daily use, the handoff kit, editing the allowlist, the Codex sign-in that works in a container (look up a device-code login in Codex's docs), and the later switch to the bot account. |

**Done means** the container builds, `verify` passes every check, and the PR description lists anything that differed from this spec and why.

## Handoff kit

Every project repo gets a small kit so a frontier model (Claude or any other) can prepare work for the local model, and the local model can pick it up without reading the project's full docs. Plain markdown and shell, nothing tied to one vendor.

Why: in a real project, a local model could likely do an issue's mechanical changes, but the repo's `CLAUDE.md` (about 700 lines) and spec (about 2,300 lines) would fill most of a 64K context, and deciding which of 11 failed e2e tests were expected took judgment. The planner reads and judges once, then hands over a short card.

| File | What it is | Who writes it |
| --- | --- | --- |
| `.handoff/PLANNER.md` | Instructions for the planner, whatever tool it runs in. It starts by reading the project's full docs (`CLAUDE.md`, the spec), because Codex and opencode load only the short `AGENTS.md`. Then: onboarding a repo, when to hand off, the task card format, how to review. | Copied from this repo, same in every project |
| `AGENTS.md` (project root) | The local agent's brief, about 150 lines at most: the project in three lines, commands, layout, test helpers with one short example, the hard rules. | The planner, once per repo |
| `.handoff/tests.md` | Focused and full test commands, the repo's focused-test selector if it has one (for example `node scripts/e2e-specs.mjs`), how to regenerate fixtures, the baseline of tests already failing, and the result of the scoping check below. | The planner, once per repo |
| Task card | One per handoff, posted as an issue comment headed `## Task card`. | The planner, per issue |

**Onboarding a repo (planner, once).** Read the repo's docs. Write `AGENTS.md` and `.handoff/tests.md`. Run the full test suite twice and record failures as the baseline; tests that pass in one run and fail in the other are flaky. File a cleanup issue for flaky tests and fix them before handing off work in their area, as with scoping. Then check that the tests are scoped (below). Open a PR; you merge.

**Scoped tests (planner, at onboarding).** A local model can only follow a task card if a change breaks the tests the card predicts and no others. So each rule should have one owning test, tests should reach UI controls by id rather than by assumed layout (which tab, which position), and each test should set up the state it reads rather than rely on defaults. To check, temporarily reorder something many tests touch, such as a tray's tabs, run the suite, and count the failures; don't commit the change. If many tests fail besides the owner, file and fix a scoping cleanup before handing off work in that area. For example, in one project, rotating every module's tabs broke 38 tests before its scoping cleanup; after it, only each module's one owning test. Record the result in `tests.md`.

**When to hand off.** Hand off settled decisions in any code: well-specified changes to a known set of files, about 300 changed lines or fewer, with tests that follow existing patterns. Keep with the planner the decisions not made yet (unclear requirements, a new design rule, a new shared structure) and deciding whether a failing test is a regression. The local model never edits docs. Split bigger work into cards that each leave the branch working.

**When the planner runs.** Only to write task cards for a local-model handoff, and case by case for a change spanning several areas. A Claude Code build reads the issue and the area file and plans for itself.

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

**Review (planner).** `handoff` runs it after the local run, as Claude Code headless (`claude -p`) with only read, git, gh and edit tools: no test or check command is allowed. The executor's test runs, listed with results in the stats comment, are the evidence; the review is a code review that flags code it suspects will fail (untested callers and edge cases, the spec map's specs the card didn't run, logic errors, files off the card). Anything flagged: the review comment lists it and stops; the maintainer decides. Nothing flagged: it writes docs, sets the version, finishes the PR description. The full suite runs in CI or when the maintainer asks. The maintainer merges.

**Where knowledge lives.** Each kind of knowledge has one home: `CLAUDE.md` only what every task needs, plus a routing table naming one area file per area; `docs/decisions/<area>.md` each area's behavior and settled decisions, one heading per module (areas follow the spec map); `design/` visual rules; `.claude/skills/` procedures (steps and links, never rules; opencode loads them too, from `.claude/skills/`); `AGENTS.md` the executor's brief; `docs/history/` retired docs, bannered, never routed; code may cite them as the origin. One copy of each fact: no doc defers to another, code cites stable anchors, no versions in headings. A handoff spec from a prototype is a seed: onboarding folds it into the area files first, in its own PR, and no card runs before that. Onboarding then reviews the rest of the context; a large restructure gets its own issue and PR. `kit-check` catches drift afterwards, with fixture tests in `tests/kit-check.sh`.

**Keeping the docs true.** One section of `PLANNER.md` lists every doc, who keeps it true and when. The local model never edits docs; it ends each run with a `## Behavior changes` section in the PR. The reviewer of a local-model build updates the area file and routing row from it, in the same PR; a Claude Code build updates them itself. Either way the review checks the PR updated them or says why not. A behavior change with no new decision updates its area file too; a retired doc moves to `docs/history/` and loses its routing row, reading-list entries and mentions in the kit files, decisions files and skills in the same PR; citations from code may stay.

**Big issues.** One sub-issue per card, all on one branch and one PR. `handoff <parent>` runs the cards not yet marked `## Card done`, in order, each with its stats and a review of its own commits; only the last card's review finishes the PR. A card marked `**Executor:** planner` stops the run for the planner. Each card leaves the branch working (type check and its tests pass); if any card changes a file the spec map runs the whole suite for, the last card runs `test-quiet full` once. Visual cards end with a screenshot on the PR.

**Writing the card from the grooming.** `handoff --plan <issue>` runs the planner headless on the issue and its comments to write and post the card, shows it, and asks before running it (`--yes` skips the question). It posts nothing if the grooming leaves a design choice open.

## Day-to-day use

| To do this | Run |
| --- | --- |
| Start a project | `clone owner/repo`, then `cd /workspace/repo` |
| Onboard a repo for handoffs | Ask the planner to follow `.handoff/PLANNER.md` |
| Planning, tricky code, reviews | `claude` (or `codex`) |
| Run a task card on the local model | `handoff 153` |
| Switch local model | `model qwen4` (default) / `model strong` / `model fast` |
| Tests with short output | `test-quiet` |
| Let agents reach a new site | `allow docs.example.com` |
| Check everything works | `verify` |

## Verification and risks

`verify` checks:

- `curl https://example.com` fails and `curl https://api.github.com` succeeds.
- `curl http://host.docker.internal:8000/v1/models` lists `qwen4-35b-a3b`, and `curl http://host.docker.internal:11434/api/tags` lists both fallback models. A server that isn't running is a warning, not a failure, as long as the server of opencode's current default model answers.
- A tool-calling smoke test: opencode, on its current default model, creates a file when asked instead of describing it. Only the current model is tested, because two models don't fit in memory together; to test another, switch with `model` and rerun `verify`.
- A warning if Ollama has a model loaded (`/api/ps`) while oMLX is serving Qwen4: both at once don't fit.
- `gh pr create` works on a test branch, and the pre-push hook refuses `git push origin main`.
- Nothing from the Mac's home folder is visible, and no `ANTHROPIC_API_KEY` or `OPENAI_API_KEY` is set.

| Risk | What to do |
| --- | --- |
| A container can't stop a hijacked agent leaking what's inside it, credentials included | Narrow, short-lived token; the allowlist limits where data can go |
| The firewall resolves IPs at startup; CDN sites change IPs | Rebuild or rerun `allow` if an allowed site stops loading |
| Web research is limited to allowlisted sites | Add docs sites with `allow` as needed |
| Local models fumble long multi-step tool use | Small, scoped task cards; planning stays with the frontier model |
| Memory is tight: during long prompts the rest of the Mac gets about 5 GB, and about 1 GB goes to swap | Keep heavy apps closed while the agent works; watch `vm_stat 5`; if swap traffic climbs steadily, `model fast` |
| More than 3 e2e workers run out of memory in Docker's 3 GB (at 2 GB, the default worker count got processes killed) | `--workers=3` in each repo's `tests.md` commands |
| The container tests e2e on Chromium while a project's CI may use WebKit, so a few results can differ | The planner notes Chromium-only failures in `tests.md`; CI stays the reference |
| Two servers each holding a model don't fit | One at a time: `ollama stop <model>`, or unload in oMLX; `verify` warns |
| opencode silently falls back to its first available model when the configured one isn't available, and when signed out that's a free cloud model (`opencode/big-pickle`, which may train on what it's sent). Seen 2026-12-12: a full-screen `handoff` ran a card on it | A system policy (`/etc/opencode`) allows only `omlx` and `ollama-mac`; `OPENCODE_DISABLE_FREE_MODELS=1`; `opencode.ai` blocked by the firewall; `handoff` refuses non-local models, uses a private server, and its posted stats flag any non-local turn; `verify` fails if opencode offers any non-local model |
| Some models' tool calling breaks under a given server (Gemma 4 did under Ollama in April 2026); Qwen4's under oMLX is untested here | Stick to the tested models; rerun the smoke test after updating oMLX, Ollama, opencode or a model |
| Trust Remote Code runs Python from the model repo on the Mac, outside the sandbox | Pinned revision, reviewed; read the `.py` files again before changing it |
| oMLX is young and changes fast (0.8.x, releases every few days) | Pinned to 0.8.5 from the DMG; decline in-app updates; update deliberately and rerun `verify` |
| Raising the GPU limit leaves less memory for macOS; if macOS kills oMLX mid-load, the GPU memory it held can stay stuck until a restart | 28 GB leaves about 4 GB; oMLX's custom ceiling (27.5 GB) keeps it below that; undo steps in step 3 |
| oMLX's SSD prompt cache defaults to half the free disk | Capped at 20 GB in step 5 |
| Until step 13, only local guards keep agents off main on private repos | Narrow token; review PRs before merging |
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
- [mlx-community/Qwen4-35B-A3B-oQ4e-mtp](https://huggingface.co/mlx-community/Qwen4-35B-A3B-oQ4e-mtp) (memory with and without SSD N-gram Offload), [Qwen/Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B) (architecture, benchmarks)
- [oMLX](https://github.com/jundot/omlx) and its [v0.8.5 release notes](https://github.com/jundot/omlx/releases/tag/v0.8.5) (Qwen4 support, MTP, Trust Remote Code), [v0.8.6rc1](https://github.com/jundot/omlx/releases/tag/v0.8.6rc1) (PLE SSD offload speeds)
- [Use Claude Code with your Pro or Max plan](https://support.claude.com/en/articles/11145838-using-claude-code-with-your-pro-or-max-plan), [Using Codex with your ChatGPT plan](https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan)
