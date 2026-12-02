# code-container

A VS Code dev container for the maintainer's coding agents: a frontier planner (Claude Code or Codex CLI, on subscriptions) and opencode on local Qwen models served by Ollama on the Mac host, behind a default-deny firewall with an editable allowlist.

- **Planner:** Claude Code (Claude Pro plan) or Codex CLI (ChatGPT Plus plan). No API keys anywhere.
- **Executor:** opencode on `qwen3.8:27b` (strong) or `qwen3-coder:30b` (fast), served by Ollama on the Mac's GPU at `host.docker.internal:11434`.
- **Firewall:** everything outbound is blocked except GitHub, Ollama on the Mac, and the domains in [`.devcontainer/allowlist.txt`](.devcontainer/allowlist.txt).
- **Code:** projects are cloned into a container volume. No folder from the Mac is mounted.

The full plan, and the reasons behind each choice, are in [`docs/PLAN.md`](docs/PLAN.md).

## Set up a new Mac

Do these once, in order.

1. **Install the host tools.**
   - [Docker Desktop](https://www.docker.com/products/docker-desktop/)
   - [VS Code](https://code.visualstudio.com/) and its **Dev Containers** extension
   - [Ollama](https://ollama.com/download) (the Mac app)
   - Git and the GitHub CLI: `brew install git gh`

2. **Stop VS Code from passing your Mac's logins into containers.** By default, Dev Containers hands the container your Mac's git credentials and Docker credentials, which would let the agents act as you on GitHub instead of with the narrow token from step 7. In VS Code: Command Palette → **Preferences: Open User Settings (JSON)**, and add:

   ```json
   "dev.containers.copyGitConfig": false,
   "dev.containers.gitCredentialHelperConfigLocation": "none",
   "dev.containers.dockerCredentialHelper": false
   ```

   These are Mac-side settings; they can't be set from this repo. VS Code also forwards your SSH agent; the container blanks `SSH_AUTH_SOCK` for that, and `verify` checks all of this.

3. **Tune Ollama, then restart it.** Set the context length to 64K in Ollama's settings, or run:

   ```sh
   launchctl setenv OLLAMA_CONTEXT_LENGTH 65536
   ```

   Optional, saves memory:

   ```sh
   launchctl setenv OLLAMA_FLASH_ATTENTION 1
   launchctl setenv OLLAMA_KV_CACHE_TYPE q8_0
   ```

   Quit Ollama from the menu bar and open it again.

4. **Pull and smoke-test both models.**

   ```sh
   ollama pull qwen3.8:27b
   ollama pull qwen3-coder:30b
   ollama run qwen3-coder:30b "write a bash one-liner that counts lines in *.py"
   ```

5. **Cap Docker's memory at about 6 GB.** Docker Desktop → Settings → Resources → Memory. The models run outside Docker and need 18 to 22 GB.

6. **Allow device-code sign-in for Codex** (only if you'll use Codex). In ChatGPT's settings, under Security, turn on device code login for Codex (OpenAI's docs say it must be enabled there first). The container signs in to Codex this way (step 9).

7. **Create a narrow GitHub token.** GitHub → Settings → Developer settings → Fine-grained tokens → Generate new token:
   - Repository access: only the repos the agents will work on.
   - Permissions: Contents, Pull requests and Issues **read and write**; Metadata **read**. Leave Administration and everything else off.
   - Expiration: 90 days.

   Keep the token for step 9. On private repos GitHub won't stop a push to `main`; until step 11, the container's own guards do.

8. **Open the container.**

   ```sh
   gh repo clone code-container
   code code-container
   ```

   In VS Code: Command Palette → **Dev Containers: Reopen in Container**. The first build takes several minutes.

9. **Sign in, inside the container.** Open a terminal in VS Code (it runs in the container) and run:

   1. `claude`, then choose the Claude account login and sign in with your Claude Pro account. Never use an API key. If no browser opens, copy the URL it shows into your Mac's browser and paste the code back. `/status` should name the Pro plan.
   2. Optional: `codex login --device-auth`. Open the link on your Mac, sign in with ChatGPT, and enter the code. `codex login status` should say ChatGPT.
   3. `gh auth login --with-token`, then paste the token from step 7 and press Ctrl-D.
   4. `gh auth setup-git` (lets git push with that token).
   5. `git config --global user.name "Your Name"` and `git config --global user.email "you@example.com"`.

   Your sign-ins live in Docker volumes and survive rebuilds.

10. **Check everything works.**

    ```sh
    verify --repo owner/some-repo
    ```

    Use a repo the token can write to. `verify` opens a draft PR there and closes it straight away. Every line should say PASS. The model checks take a few minutes the first time, while Ollama loads each model. `verify --quick` skips them.

11. **Later, optional: let GitHub enforce the rules** (see "Moving to a bot account" below).

## Daily use

| To do this | Run |
| --- | --- |
| Start a project | `clone owner/repo`, then `cd /workspace/repo` |
| Onboard a repo for handoffs | Ask the planner to follow `.handoff/PLANNER.md` |
| Planning, tricky code, reviews | `claude` (or `codex`) |
| Run a task card on the local model | `handoff 153` |
| Strong / fast local model | `model strong` / `model fast` |
| Tests with short output | `test-quiet` (`test-quiet full` for everything) |
| Let agents reach a new site | `allow docs.example.com` |
| Check everything works | `verify` |

Only one model fits in memory at a time. Ollama swaps them when you switch, which takes a minute.

## The handoff kit

Each project repo gets a small kit so the planner can prepare work and the local model can pick it up without reading the project's full docs. The templates are in [`templates/handoff/`](templates/handoff/) and inside the container at `/usr/local/share/code-container/handoff/`.

| File | What it is | Who writes it |
| --- | --- | --- |
| `.handoff/PLANNER.md` | The planner's instructions: onboarding, when to hand off, the task card, review | Copied from this repo; `clone` offers to copy it in |
| `AGENTS.md` | The local model's brief, about 150 lines | The planner, once per repo |
| `.handoff/tests.md` | Test commands, selector, baseline failures, scoping check | The planner, once per repo |
| Task card | One issue comment starting `## Task card` | The planner, per handoff |

The flow:

1. `clone owner/repo`. If the repo has no `.handoff/`, say yes to copying in `PLANNER.md`.
2. Start `claude` (or `codex`) in the repo and ask it to onboard the repo by following `.handoff/PLANNER.md`. It opens a PR; you merge it.
3. For an issue, ask the planner to write a task card. It posts it on the issue.
4. `handoff <issue>` checks out the card's branch and starts opencode with the card. `handoff --print <issue>` shows the card without changing anything; `handoff --run <issue>` runs without the interactive screen.
5. The local model opens a PR. Ask the planner to review it. You merge.

## Editing the allowlist

The firewall blocks everything outbound except GitHub, Ollama on the Mac, and the domains in the allowlist. Domains are looked up when the firewall starts, so list every host you need (`docs.example.com`, not `example.com`).

- **For this container:** `allow docs.example.com`. It asks you to type `yes`, adds the domain to a list kept in a Docker volume (it survives rebuilds), and reloads the firewall.
- **For good:** add the domain to [`.devcontainer/allowlist.txt`](.devcontainer/allowlist.txt), commit, and rebuild the container (Command Palette → **Dev Containers: Rebuild Container**).
- **If an allowed site stops loading**, its IP addresses probably changed. Run `sudo init-firewall.sh` to look them up again.

`allow` asks for a typed `yes`, and Claude Code and opencode are configured to refuse to run it, so an agent can't easily widen its own access. That is a speed bump, not a wall: a determined agent with a shell could get around it. Review what you allow.

## Signing in to Codex in a container

Codex's normal sign-in opens a browser and waits for a callback on `localhost:1455` inside the container, which the Mac's browser can't reach. Use the device-code login instead:

1. In ChatGPT's security settings, turn on device code login for Codex (step 6).
2. In the container: `codex login --device-auth`.
3. Open the link it shows on the Mac, sign in, and enter the code.

The container's Codex config ([`.devcontainer/codex-config.toml`](.devcontainer/codex-config.toml)) allows only ChatGPT sign-in, so Codex can't fall back to API billing. If device-code sign-in isn't available on your account, sign in with `codex login` on the Mac and copy `~/.codex/auth.json` into the container: `docker cp ~/.codex/auth.json <container>:/home/node/.codex/auth.json`. Treat that file like a password.

## Playwright

The image includes Chromium for Playwright 1.65.2, in `/opt/ms-playwright`. A project pinned to a different Playwright version wants a different Chromium build and will try to download it, which the firewall blocks. Either bump `PLAYWRIGHT_VERSION` in the [Dockerfile](.devcontainer/Dockerfile) to match the project and rebuild (better), or run `npx playwright install chromium` in the project, `allow` each download host its error names, and run it again.

## Updating tools

Every version is pinned at the top of [`.devcontainer/Dockerfile`](.devcontainer/Dockerfile). To update, change the version there on a branch, rebuild, run `verify`, and open a PR. Claude Code's and opencode's self-updaters are switched off, so versions change only this way. After updating opencode or Ollama, rerun `verify` to confirm tool calling still works.

## Moving to a bot account

Until this step, only the container's guards (a pre-push hook and the agents' deny rules) keep the agents off `main`. To have GitHub enforce it:

1. Create a free GitHub organization and transfer the product repos into it.
2. In the organization's settings, allow forking of private repos.
3. Create a second GitHub account for the agents (for example `my-agent-bot`), with two-factor sign-in.
4. Add it to the organization with the **Triage** role; set the base permission to **No access**.
5. In the container, `gh auth login` as the bot.
6. Clone with `clone --fork owner/repo`. It forks the repo to the bot account; your repo becomes the `upstream` remote, which the guards refuse to push to.

PRs then come from the bot's forks, and you merge as yourself.

## What's in this repo

| Path | What it is |
| --- | --- |
| `.devcontainer/Dockerfile` | The image: Anthropic's reference container plus Codex, opencode and Playwright's Chromium |
| `.devcontainer/devcontainer.json` | Volumes, firewall start-up, environment |
| `.devcontainer/init-firewall.sh` | The default-deny firewall |
| `.devcontainer/allowlist.txt` | Domains the container may reach |
| `.devcontainer/opencode.json` | opencode's models (Ollama on the Mac) and web search |
| `.devcontainer/opencode-policies.json` | opencode's system policies: the same refusals as Claude Code's |
| `.devcontainer/claude-settings.json` | Claude Code's managed settings: deny rules, subscription login only |
| `.devcontainer/codex-config.toml` | Codex's config: ChatGPT login only |
| `.devcontainer/git-hooks/pre-push` | Refuses pushes to `main`/`master`, force pushes and pushes to `upstream` |
| `bin/` | `allow`, `clone`, `handoff`, `model`, `test-quiet`, `verify` |
| `templates/handoff/` | The handoff kit |
