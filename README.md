# qwen4-32gb-agent-container

A sandboxed VS Code dev container for coding agents, tuned and measured for Qwen4 on a 32 GB Apple-silicon Mac.

It runs a frontier planner (Claude Code or Codex CLI, on their subscriptions) alongside opencode on local Qwen models running on the Mac's GPU, all behind a default-deny firewall with an editable allowlist.

- **Planner:** Claude Code (Claude Pro plan) or Codex CLI (ChatGPT Plus plan). No API keys anywhere.
- **Executor:** opencode on a local model:
  - **Qwen4-35B-A3B** on **oMLX** (the default), at `host.docker.internal:8000`;
  - or, as the fallback, `qwen3.8:27b` (strong) or `qwen3-coder:30b` (fast) on **Ollama**, at `host.docker.internal:11434`.
- **Firewall:** everything outbound is blocked except GitHub, the two model servers on the Mac, and the domains in [`.devcontainer/allowlist.txt`](.devcontainer/allowlist.txt).
- **Code:** projects are cloned into a container volume. No folder from the Mac is mounted.

The full plan, and the reasons behind each choice, are in [`docs/PLAN.md`](docs/PLAN.md).

## Set up a new Mac

Do these once, in order. Steps 3 to 6 set up Qwen4 on oMLX. Step 7 sets up the Ollama fallback: do it now, or only if Qwen4 doesn't work out.

1. **Install the host tools.**
   - [Docker Desktop](https://www.docker.com/products/docker-desktop/)
   - [VS Code](https://code.visualstudio.com/) and its **Dev Containers** extension
   - [Ollama](https://ollama.com/download) (the Mac app; for the fallback)
   - Git, the GitHub CLI and the Hugging Face CLI:

     ```sh
     brew install git gh hf
     ```

2. **Stop VS Code from passing your Mac's logins into containers.** By default, Dev Containers hands the container your Mac's git credentials and Docker credentials, which would let the agents act as you on GitHub instead of with the narrow token from step 10. In VS Code: Command Palette → **Preferences: Open User Settings (JSON)**, and add:

   ```json
   "dev.containers.copyGitConfig": false,
   "dev.containers.gitCredentialHelperConfigLocation": "none",
   "dev.containers.dockerCredentialHelper": false
   ```

   These are Mac-side settings; they can't be set from this repo. VS Code also forwards your SSH agent; the container blanks `SSH_AUTH_SOCK` for that, and `verify` checks all of this.

3. **Raise the GPU memory limit to 28 GB.** By default macOS lets the GPU use about 75% of memory, about 24 GB on a 32 GB Mac. Qwen4 with a 128K context needs more. Try it for this session first:

   ```sh
   sudo sysctl iogpu.wired_limit_mb=28672
   ```

   That resets when the Mac restarts. To make it permanent, install the small startup file from this repo. In a Terminal on the Mac, in your clone of this repo (step 12 clones it; you can also clone it now with `gh repo clone deltagammajuno-dev/qwen4-32gb-agent-container`):

   ```sh
   sudo cp host/local.iogpu.wired-limit.plist /Library/LaunchDaemons/
   sudo chown root:wheel /Library/LaunchDaemons/local.iogpu.wired-limit.plist
   sudo chmod 644 /Library/LaunchDaemons/local.iogpu.wired-limit.plist
   sudo launchctl bootstrap system /Library/LaunchDaemons/local.iogpu.wired-limit.plist
   ```

   Check it: `sysctl iogpu.wired_limit_mb` should print `28672`.

   To undo it later:

   ```sh
   sudo launchctl bootout system/local.iogpu.wired-limit
   sudo rm /Library/LaunchDaemons/local.iogpu.wired-limit.plist
   sudo sysctl iogpu.wired_limit_mb=0
   ```

   (`0` means the macOS default.)

4. **Install oMLX 0.8.5 and download Qwen4.**
   1. Download `oMLX-0.8.5-macos26-27.dmg` from the [oMLX 0.8.5 release](https://github.com/jundot/omlx/releases/tag/v0.8.5). Open it and drag oMLX to Applications.
   2. Open oMLX. In its Welcome screen, choose `~/.omlx/models` as the model directory and start the server.
   3. When oMLX offers an update, decline it. The version is pinned; update deliberately later (see "Updating tools").
   4. Download the model, about 35 GB. In your clone of this repo:

      ```sh
      host/get-qwen4
      ```

      It downloads `mlx-community/Qwen4-35B-A3B-oQ4e-mtp` at a pinned revision into `~/.omlx/models`, checks that the model's Python code is exactly the code that was reviewed, and prints the settings for step 5. Keep the model on the Mac's internal SSD: oMLX reads part of it from disk on every token.
   5. Restart oMLX so it picks up the model: `~/.omlx/bin/omlx restart` (or restart the server from the menu bar app). oMLX skips a model it sees mid-download and doesn't look again until it restarts.

      Without the script, the same download is:

      ```sh
      hf download mlx-community/Qwen4-35B-A3B-oQ4e-mtp \
        --revision b2ba2a33a33b9885ec2795ad418bcf54735499d1 \
        --local-dir ~/.omlx/models/Qwen4-35B-A3B-oQ4e-mtp
      ```

5. **Configure Qwen4 in oMLX.** Open <http://localhost:8000/admin> and go to **Settings → Model Settings**. Find the row **Qwen4-35B-A3B-oQ4e-mtp** (if it isn't there, do step 4.5) and click its settings icon (tooltip "Sampling Settings"). The dialog has five sections; set:

   | Section | Setting | Value | Why |
   | --- | --- | --- | --- |
   | Model Settings | Context Window | `128000` | Matches opencode's 128K setting. (Setting it once in Global Settings works too) |
   | Model Settings | Model Alias | `qwen4-35b-a3b` | The name the container asks for |
   | Acceleration | Lightning MTP | On (oMLX turns it on for this model) | Generates several tokens at a time: faster, same output |
   | Experimental Features | MoE Expert Offload | On, **90%** resident | Streams the other 10% of the model's experts from the SSD. Frees about 2 GB, which makes room for 128K of context; costs about 30% of the speed (see below) |
   | Memory Saving | SSD N-gram Offload | On | Keeps a 12.8 GB table on the SSD: 22.4 GB in memory instead of 35.2 GB |
   | Memory Saving | KV cache compression | Off | oMLX can't combine any compression format with MTP (see below) |
   | Advanced Settings | Trust Remote Code | On | Its tokenizer ships as Python code in the model; `get-qwen4` checked it is the reviewed code |

   **128K context: expert offload on, MTP on, compression off.** oMLX can't run Lightning MTP with KV cache compression in any format (TurboQuant, Affine4 or Affine8, which are one switch); its settings dialog says they "patch the same path MTP relies on". It's an oMLX limitation, not a Qwen4 bug. MoE Expert Offload is different: oMLX lets it run beside MTP for Qwen4 (checked 2026-12-14). Offload frees about 2 GB, and Qwen4's cache is small, so a 124K-token prompt peaked at 25.0 GB, under the 27.5 GB ceiling, without compression. The price is speed: about 36 tokens per second instead of about 52 without offload. If you'd rather have the speed than the context, turn MoE Expert Offload off, set the Context Window to `65536`, set the `qwen4-35b-a3b` model's `limit.context` in `.devcontainer/opencode.json` to `65536`, and rebuild the container.

   Click **Save**. Then, back in the model list, turn on **Pin** for the model while you use the container: it keeps Qwen4 loaded, so it doesn't take a minute to reload after each idle spell. Turn Pin off on days you don't use the local model, so it isn't holding 21 GB.

   Then in oMLX's global settings:
   - Keep the server on `127.0.0.1`, port `8000`. It's only reachable from this Mac (and the container).
   - Note the **API key**. The oMLX app sets one up, and every request needs it, even from this Mac. Copy it from oMLX's settings (or set your own there). The smoke test below and the container (step 12) both use it.
   - Set the SSD cache limit to **20 GB**. Its default is half your free disk.
   - Set the memory guard to **custom**, with a ceiling of **27.5 GB**. The other levels (safe, balanced, aggressive) subtract what other apps are using and, on a 32 GB Mac, refuse to load Qwen4.
   - Restart the oMLX server so the memory guard takes effect: `~/.omlx/bin/omlx restart` (or stop and start the server from the menu bar app).

6. **Smoke-test Qwen4.** In a Terminal on the Mac, put oMLX's API key (step 5) in a variable for this Terminal window:

   ```sh
   read -rs OMLX_KEY    # paste the key, press Enter (it isn't shown)
   ```

   Then list the models:

   ```sh
   curl -s localhost:8000/v1/models -H "Authorization: Bearer $OMLX_KEY" | jq -r '.data[].id'
   ```

   It should list `qwen4-35b-a3b`. (`API key required` means the key is missing or wrong.) Then ask it something:

   ```sh
   curl -s localhost:8000/v1/chat/completions -H "Authorization: Bearer $OMLX_KEY" \
     -H 'Content-Type: application/json' \
     -d '{"model":"qwen4-35b-a3b","max_tokens":300,"messages":[{"role":"user","content":"write a bash one-liner that counts lines in *.py"}]}' \
     | jq -r '.choices[0].message.content'
   ```

   The first answer takes longer while the model loads. Keep Activity Monitor → Memory open while it answers: memory pressure should stay green or yellow. oMLX's dashboard shows the speed in tokens per second.

7. **Fallback: set up the Ollama models.** Skip this if Qwen4 works and you don't want a fallback yet.
   1. Set Ollama's context length to 64K in Ollama's settings, or run:

      ```sh
      launchctl setenv OLLAMA_CONTEXT_LENGTH 65536
      ```

      Optional, saves memory:

      ```sh
      launchctl setenv OLLAMA_FLASH_ATTENTION 1
      launchctl setenv OLLAMA_KV_CACHE_TYPE q8_0
      ```

   2. Quit Ollama from the menu bar and open it again.
   3. Pull and try the models:

      ```sh
      ollama pull qwen3.8:27b
      ollama pull qwen3-coder:30b
      ollama run qwen3-coder:30b "write a bash one-liner that counts lines in *.py"
      ```

   4. Unload it before going back to Qwen4: `ollama stop qwen3-coder:30b`. Only one model fits in memory at a time.

8. **Set Docker's memory to 3 GB and swap to 1 GB** (Docker Desktop → Settings → Resources; CPUs can stay at the maximum). Qwen4 needs about 25 GB of the Mac's 32 GB on long prompts. 3 GB fits the agents plus a browser (e2e) test suite with 3 workers, even while Qwen4 is busy: see "Local models".

9. **Later, optional: protect this repo's `main`.** Not needed now: Claude maintains this repo and you merge its PRs. The guards that matter are for the project repos (steps 10 and 13).

10. **Create a narrow GitHub token.** GitHub → Settings → Developer settings → Fine-grained tokens → Generate new token:
    - Repository access: only the repos the agents will work on.
    - Permissions: Contents, Pull requests and Issues **read and write**; Metadata **read**. Leave Administration and everything else off.
    - Expiration: 90 days.

    Keep the token for step 12. On private repos GitHub won't stop a push to `main`; until step 13, the container's own guards do.

11. **Hand the build to Claude Code** in this repo. Already done: this README is part of it.

12. **Open the container and sign in.**
    1. On the Mac:

       ```sh
       gh repo clone deltagammajuno-dev/qwen4-32gb-agent-container
       code qwen4-32gb-agent-container
       ```

    2. In VS Code: Command Palette → **Dev Containers: Reopen in Container**. The first build takes several minutes.
    3. Open a terminal in VS Code (it runs inside the container) and sign in:
       1. `claude`, then choose the Claude account login and sign in with your Claude Pro account. Never use an API key. If no browser opens, copy the URL it shows into your Mac's browser and paste the code back. `/status` should name the Pro plan.
       2. Optional: Codex. First turn on device code login for Codex in ChatGPT's security settings. Then `codex login --device-auth`, open the link on your Mac, sign in with ChatGPT and enter the code. `codex login status` should say ChatGPT.
       3. `gh auth login --with-token`, then paste the token from step 10 and press Ctrl-D.
       4. `gh auth setup-git` (lets git push with that token).
       5. `git config --global user.name "Your Name"` and `git config --global user.email "you@example.com"`.

       Your sign-ins live in Docker volumes and survive rebuilds.
    4. Give the container oMLX's API key (step 5): `model omlx-key <key>`. It's kept across rebuilds. Then `model` should say `qwen4` and that oMLX serves it.
    5. Check everything:

       ```sh
       verify --repo owner/some-repo
       ```

       Use a repo the token can write to: `verify` opens a draft PR there and closes it straight away. Every line should say PASS. The model check takes a few minutes the first time, while the model loads. `verify --quick` skips it. A WARN about Ollama is fine if you skipped step 7.

13. **Later, optional: let GitHub enforce the rules** (see "Moving to a bot account" below).

## Daily use

| To do this | Run |
| --- | --- |
| Start a project | `clone owner/repo`, then `cd /workspace/repo` |
| Onboard a repo for handoffs | Ask the planner to follow `.handoff/PLANNER.md` |
| Planning, tricky code, reviews | `claude` (or `codex`) |
| Run a task card on the local model | `handoff 153` (`handoff --plan 153` has Claude write the card first; on a parent issue, its cards in a row) |
| Check a repo's kit and docs for drift | `kit-check` |
| See or switch the local model | `model` / `model qwen4` / `model strong` / `model fast` |
| Tests with short output | `test-quiet` (`test-quiet full` for everything) |
| Let agents reach a new site | `allow docs.example.com` |
| Check everything works | `verify` |

Every command and its options: see "Commands" below.

## Commands

Run these in the container's terminal, except the last table's Mac commands. Each prints its usage when run without valid arguments; `verify -h` and `test-quiet -h` print full help.

### `clone`: get a project

| Command | What it does |
| --- | --- |
| `clone owner/repo` | Clones into `/workspace/repo`. Then warns if the repo has no `.handoff/` (and offers to copy in `PLANNER.md`), or if it sets its own `core.hooksPath`, which would bypass the pre-push guard |
| `clone --fork owner/repo` | Bot-account stage (step 13): forks to the signed-in account, clones the fork as `origin`, and adds the original as `upstream` |

### `handoff`: run a task card on the local model

Run inside the project's clone. It finds the newest comment on the issue that starts with `## Task card`, and checks out the branch on its `**Branch:**` line. That fails if you have uncommitted changes. When the run ends it posts the run's stats on the PR, then Claude Code reviews the PR (see "The handoff kit").

| Command | What it does |
| --- | --- |
| `handoff 153` | Starts opencode's interactive screen with the card as the first message |
| `handoff --plan 153` | First, Claude Code writes the card from the issue's grooming and posts it; you see it and answer y to run it. Add `--yes` to run it without asking |
| `handoff --run 153` | Runs the card without the interactive screen (`opencode run`), printing as it goes |
| `handoff --mini 153` | Runs it in opencode's minimal screen |
| `handoff --print 153` | Shows the card and its branch, and changes nothing (with `--plan`: writes the card, shows it, runs nothing) |
| `handoff --review 153` | Only the review of the card's open PR, for example after you've changed the branch |
| `handoff --no-review 153` | Runs the card, posts the stats, skips the review |
| `handoff --check` | Shows the stats report for this repo's latest session, posting nothing |

**A big issue** has one sub-issue per card, all on one branch and one PR (`.handoff/PLANNER.md`, "Big issues"). `handoff <parent>` runs its cards in a row: each card without a `## Card done` comment, in GitHub's order, with its stats and a review of that card's commits only. A clean review posts `## Card done` on the sub-issue; only the last card's review finishes the PR. It stops at a failed run, a flagged review, or a card marked `**Executor:** planner` (do that one in a session, post `## Card done` on it, and run `handoff <parent>` again). `handoff --print <parent>` lists the cards and which are done.

Exit status: 0 done (review clean), 1 an error, 2 the run didn't use only the local model (no review), 4 the review flagged code, 5 stopped at a card for the planner.

### `kit-check`: is the handoff kit still in shape?

Run inside a project clone, whenever you like; it changes nothing. It's the onboarding checklist without the writing:

- the kit files exist, and `.handoff/PLANNER.md` matches this container's;
- no template text is left in them;
- `CLAUDE.md`, `AGENTS.md` and the skills are within their size budgets;
- `CLAUDE.md` routes to every decisions file and skill;
- every path the docs name still exists;
- the test commands are there, the selector runs, and the repo's own map check passes;
- the baseline is under 30 days old;
- each skill has a matching name and a description;
- **shadow references**, which make knowledge live in two places that drift apart (`PLANNER.md`, "One copy of each fact"):
  - a doc that defers to another ("where this is silent, X holds", "stays the reference", "still holds");
  - a `SPEC*.md` still longer than an index once `docs/decisions/` exists, or a kit onboarded before the spec was folded;
  - a retired doc (in `docs/history/`, or carrying the history banner) still routed from the kit files, decisions files or skills (code may cite it as the origin), one in `docs/history/` without the banner, or a cited `docs/history/` path that doesn't exist;
  - citations that no live heading holds, if `tests.md` has an `anchors:` line with the repo's citation pattern (for example `anchors: SPEC (§[0-9.]+[a-z]?)`);
  - a routing row naming two docs that hold rules for one area;
  - version numbers in the decisions files' headings.

Its tests are in `tests/kit-check.sh`: a small fixture repo per check. Run it in the container after changing `kit-check`.

| Command | What it does |
| --- | --- |
| `kit-check` | The checks above. Exit 1 if anything FAILs; WARNs are things to look at |
| `kit-check --review` | Also has Claude Code, read-only, look for knowledge in the wrong home over the last 30 days: decisions left in `CLAUDE.md`, docs that defer to other docs, sections restated in two places, history docs the kit files, decisions files or skills still route to or rely on, built decisions no decisions file records, procedures that should be skills, docs that contradict each other |
| `kit-check --review --since 2026-12-01` | The same, over the history since that date |

### `model`: choose the local model

| Command | What it does |
| --- | --- |
| `model` | Shows the current model and whether its server answers and serves it |
| `model qwen4` | Qwen4-35B-A3B on oMLX (the default) |
| `model strong` | `qwen3.8:27b` on Ollama (fallback) |
| `model fast` | `qwen3-coder:30b` on Ollama (fallback) |
| `model omlx-key <key>` | Stores oMLX's API key for opencode; kept across rebuilds |

Only one model fits in memory at a time: unload the other server's model first (see "Local models").

### `test-quiet`: tests with short output

Reads the `focused:`, `full:` and `selector:` lines in the repo's `.handoff/tests.md`, prints only the failing tests with their first few error lines, and keeps the full log (its path is printed at the end).

| Command | What it does |
| --- | --- |
| `test-quiet` | Focused tests: the selector's specs for this branch's changes if `tests.md` names a selector, otherwise the `focused:` command |
| `test-quiet full` | The whole suite (for you or CI; a task card and the review never run it) |
| `test-quiet focused path/to/file.spec.ts` | The `focused:` command on the files you name |

`TEST_QUIET_LINES` (default 6) sets the error lines shown per failure; `TEST_QUIET_MAX` (default 40) caps the failures listed.

Only one `test-quiet` runs at a time in a repo: a second one stops at once, since two runs slow each other until tests time out. A run that uses Playwright stops if `PW_CHROMIUM` doesn't point at a browser; that means the container is older than the image, so rebuild it.

### `verify`: check everything

| Command | What it does |
| --- | --- |
| `verify` | Every check: tools, firewall, model servers, a tool-calling test on the current model, git guards, isolation from the Mac, no API keys. Skips the GitHub PR test |
| `verify --repo owner/repo` | Also pushes a test branch to that repo, opens a draft PR, then closes it and deletes the branch. Or set `VERIFY_REPO` |
| `verify --quick` | Skips the tool-calling test, which can take minutes while a model loads |

It prints PASS, FAIL, WARN or SKIP per check, and exits with an error if anything failed. To test another model, `model strong` (say), then `verify` again.

### `allow`: let the agents reach a site

| Command | What it does |
| --- | --- |
| `allow docs.example.com` | Asks you to type `yes`, adds the domain to this container's allowlist (kept across rebuilds) and reloads the firewall. Accepts a URL too; only the host name is used |

Agents can't run it: it needs a person at a terminal. To allow a domain in every container built from this repo, add it to `.devcontainer/allowlist.txt`.

### Maintenance and Mac-side commands

| Command | Where | What it does |
| --- | --- | --- |
| `sudo init-firewall.sh` | Container | Rebuilds the firewall and looks up every allowed domain's addresses again: run it if an allowed site stops loading |
| `host/get-qwen4 [models folder]` | Mac | Downloads the pinned Qwen4 build (default `~/.omlx/models`), checks its Python code against the reviewed checksums, prints the oMLX settings |
| `host/measure-context [token counts]` | Mac | With `OMLX_KEY` exported, times prompts of about those sizes (default 2000 and 62000) and prints a row each: read time, oMLX's peak memory, swap growth, decode speed |
| `~/.omlx/bin/omlx restart` | Mac | Restarts the oMLX server: after downloading a model, or changing the memory guard |
| `ollama stop <model>` | Mac | Unloads an Ollama model now, before switching to Qwen4 |
| `vm_stat 5` | Mac | Swap traffic every 5 seconds: steadily climbing swapins and swapouts mean memory is thrashing |

## Local models

| `model` name | Model | Server | In memory |
| --- | --- | --- | --- |
| `qwen4` (default) | Qwen4-35B-A3B oQ4e, MTP, expert offload | oMLX | about 21 GB loaded, up to about 25 GB on a 124K prompt |
| `strong` | qwen3.8:27b | Ollama | about 17 GB |
| `fast` | qwen3-coder:30b | Ollama | about 19 GB |

Only one model fits in memory at a time, across both servers. When you switch:

- **From Qwen4 to an Ollama model:** unload Qwen4 in oMLX first (menu bar app or <http://localhost:8000/admin>), then `model strong` or `model fast` in the container.
- **From an Ollama model to Qwen4:** on the Mac, `ollama stop <model>` (Ollama also unloads after 5 idle minutes), then `model qwen4`.

`verify` warns if both servers have a model loaded. It tests tool calling on the current model only; to test another, switch with `model` and run `verify` again.

**Changing opencode's config.** [`.devcontainer/opencode.json`](.devcontainer/opencode.json) is copied into the image when it's built, and installed when the container is created. Starting or reopening the container doesn't pick up an edit: rebuild it (Command Palette → **Dev Containers: Rebuild Container**). Your model choice, oMLX key, sign-ins and `/workspace` are kept.

**Long sessions.** opencode compacts a session (summarizes the older part) once it fills 80% of the model's window, about 102K tokens for Qwen4. The free 20% (`compaction.buffer`) is room for the next reply and tool output. Qwen4 has to read the whole session to compact it, which takes about 2 minutes.

**Memory on a 32 GB Mac.** Qwen4 prompts with expert offload at 90% and MTP on, measured on 2026-12-14 with `host/measure-context`:

| Prompt | Time to read it | oMLX peak | Swap grew |
| --- | --- | --- | --- |
| 1,517 tokens | 3 s | 21.1 GB | none |
| 61,279 tokens | 62 s | 24.8 GB | 886 MB |
| 91,298 tokens | 103 s | 24.0 GB | 247 MB |
| 123,564 tokens | 144 s | 25.0 GB | 1.6 GB |

Short answers run at about 36 tokens per second (about 52 without expert offload). Long prompts push 1 to 2 GB of other apps' memory to swap, which is fine as long as little comes back. While the agent works:

- Keep the Mac lean: Chrome with a couple of tabs is fine, a heavy tab (several GB) isn't. Quit Keynote and other big apps.
- Watch swap traffic with `vm_stat 5` in a Mac Terminal. If the swapins and swapouts columns climb steadily, memory is thrashing: close apps, or switch to `model fast`.
- Run browser (e2e) suites with **3 workers** (`--workers=3`) on the image's Chromium, whose path is in `$PW_CHROMIUM`. More workers run out of memory in the container.

Browser (e2e) tests in the container, measured on 2026-12-12 with Docker at 3 GB: a web app's 314-test Playwright suite on Chromium with 3 workers.

| Run | Time | Container peak | Mac minimum free | Swap written / read back |
| --- | --- | --- | --- | --- |
| E2E alone | 8.2 min | 2.57 of 2.9 GB | 9% | 788 MB / 33 MB |
| E2E while Qwen4 reads a 24K-token prompt | 8.1 min | 2.59 of 2.9 GB | 8% | 759 MB / 434 MB |

No processes were killed and no browsers crashed in either run. During the overlap Qwen4 answered in 51 s instead of 34 s. At 2 GB, the same suite with the default worker count ran out of memory and Linux killed processes in the container.

**oMLX's API key:** the container sends the key stored with `model omlx-key <key>` (step 12). If oMLX's key changes, or `model` says oMLX doesn't answer while it's running, store the key again.

## The handoff kit

Each project repo gets a small kit so the planner can prepare work and the local model can pick it up without reading the project's full docs. The templates are in [`templates/handoff/`](templates/handoff/) and inside the container at `/usr/local/share/code-container/handoff/`.

| File | What it is | Who writes it |
| --- | --- | --- |
| `.handoff/PLANNER.md` | The planner's instructions: where knowledge lives, onboarding, when to hand off, big issues, the task card, review, keeping the docs true | Copied from this repo; `clone` offers to copy it in |
| `CLAUDE.md` | Rules for every task, about 200 lines, and a "Where things are" table routing each area to its one area file, the design docs and the skills | Claude Code, at onboarding (from the template); then kept true by every PR |
| `docs/decisions/<area>.md` | One area's behavior and settled decisions, one heading per module or feature, current rules only | Whoever finishes the PR that changes it: the reviewer for a local-model build, Claude Code for its own. Never the local model |
| `docs/history/` | Retired docs (old specs, prototype briefs), each with a "History only" banner. Never routed; code may cite one as the origin | The PR that retires a doc |
| `.claude/skills/<name>/SKILL.md` | A repeatable procedure: steps and links. Claude Code and opencode both load these | Claude Code, once a procedure has been done twice |
| `AGENTS.md` | The local model's brief, about 150 lines | The planner, once per repo |
| `.handoff/tests.md` | Test commands, selector, baseline failures, scoping check | The planner, once per repo |
| Task card | An issue comment (or a sub-issue's body) starting `## Task card` | The planner, per handoff |

**Where knowledge lives** is the rule behind those files: each kind of knowledge has one home, and `CLAUDE.md` holds only what every task needs. A spec handed over from a prototype is a seed: onboarding folds it into the area files first. **Keeping the docs true** says who updates which doc and when: the local model never edits docs and ends each run with a `## Behavior changes` summary, and every PR updates its area file and routing row or says why not. Both are sections of `PLANNER.md`; `kit-check` checks them.

The flow:

1. `clone owner/repo`. If the repo has no `.handoff/`, say yes to copying in `PLANNER.md`.
2. Start `claude` (or `codex`) in the repo and ask it to onboard the repo by following `.handoff/PLANNER.md`. If the repo has a handoff spec or older docs, it first folds them into area files in their own PR. Then it opens the onboarding PR. You merge each.
3. Groom the issue with the planner until its comments settle every design choice. A big issue becomes one sub-issue per card (the planner, or `handoff --plan`, splits it).
4. `handoff --plan <issue>`: Claude Code writes the task card from the grooming and posts it on the issue (or says what's still open and posts nothing). You read it and answer y. Or have the planner write the card in a session, then run `handoff <issue>`.
5. The local model works through the card on the card's branch, runs the card's tests, and opens a PR.
6. `handoff` posts a **"Local-model run stats"** comment on the PR (or on the issue, if there's no PR): which model actually ran, turns, tool calls, tokens, timings, and a **Test runs** table of every test command with its result. It warns loudly if any of it ran on a model that isn't local. `handoff --check` shows the same report for the repo's latest session.
7. Claude Code reviews the PR, headless. It runs no tests: it reads the executor's test runs and the diff, and flags code it suspects will fail. If it flags anything, its review comment lists the findings and it stops there; you decide. If not, it finishes the PR: it updates the area file and routing row from the local model's `## Behavior changes` summary (or says why not), sets the version, and writes the description. Either way the review is posted on the PR.
8. You merge. Now and then, run `kit-check` to catch drift in the kit and the docs.

`handoff` only ever runs a local model. It refuses any other, and opencode itself is locked to the local providers: the free cloud models are switched off, and `opencode.ai` is blocked by the firewall.

## Editing the allowlist

The firewall blocks everything outbound except GitHub, the model servers on the Mac, and the domains in the allowlist. Domains are looked up when the firewall starts, so list every host you need (`docs.example.com`, not `example.com`).

- **For this container:** `allow docs.example.com`. It asks you to type `yes`, adds the domain to a list kept in a Docker volume (it survives rebuilds), and reloads the firewall.
- **For good:** add the domain to [`.devcontainer/allowlist.txt`](.devcontainer/allowlist.txt), commit, and rebuild the container (Command Palette → **Dev Containers: Rebuild Container**).
- **If an allowed site stops loading**, its IP addresses probably changed. Run `sudo init-firewall.sh` to look them up again.

`allow` asks for a typed `yes`, and Claude Code and opencode are configured to refuse to run it, so an agent can't easily widen its own access. That is a speed bump, not a wall: a determined agent with a shell could get around it. Review what you allow.

## Signing in to Codex in a container

Codex's normal sign-in opens a browser and waits for a callback on `localhost:1455` inside the container, which the Mac's browser can't reach. Use the device-code login instead:

1. In ChatGPT's security settings, turn on device code login for Codex.
2. In the container: `codex login --device-auth`.
3. Open the link it shows on the Mac, sign in, and enter the code.

The container's Codex config ([`.devcontainer/codex-config.toml`](.devcontainer/codex-config.toml)) allows only ChatGPT sign-in, so Codex can't fall back to API billing. If device-code sign-in isn't available on your account, sign in with `codex login` on the Mac and copy `~/.codex/auth.json` into the container: `docker cp ~/.codex/auth.json <container>:/home/node/.codex/auth.json`. Treat that file like a password.

## Playwright

The image includes Chromium for Playwright 1.65.2, in `/opt/ms-playwright`. A project pinned to a different Playwright version wants a different Chromium build and will try to download it, which the firewall blocks. Either bump `PLAYWRIGHT_VERSION` in the [Dockerfile](.devcontainer/Dockerfile) to match the project and rebuild (better), or run `npx playwright install chromium` in the project, `allow` each download host its error names, and run it again.

## Updating tools

- **Container tools:** every version is pinned at the top of [`.devcontainer/Dockerfile`](.devcontainer/Dockerfile). To update, change the version there on a branch, rebuild, run `verify`, and open a PR. Claude Code's, Codex's and opencode's self-updaters are switched off, so versions change only this way.
- **oMLX:** pinned to 0.8.5. To update, install the newer DMG, run `verify`, and update the version in `docs/PLAN.md` and this README.
- **Qwen4:** pinned to one revision in [`host/get-qwen4`](host/get-qwen4). Before moving to a newer revision, read its Python files (they run on the Mac with Trust Remote Code) and update the checksums in the script.
- After updating oMLX, Ollama, opencode or a model, rerun `verify` to confirm tool calling still works.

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
| `.devcontainer/opencode.json` | opencode's models (oMLX and Ollama on the Mac) and web search |
| `.devcontainer/opencode-policies.json` | opencode's system policies: the same refusals as Claude Code's |
| `.devcontainer/claude-settings.json` | Claude Code's managed settings: deny rules, subscription login only |
| `.devcontainer/codex-config.toml` | Codex's config: ChatGPT login only |
| `.devcontainer/git-hooks/pre-push` | Refuses pushes to `main`/`master`, force pushes and pushes to `upstream` |
| `bin/` | `allow`, `clone`, `handoff`, `model`, `test-quiet`, `verify` (run inside the container; see "Commands") |
| `host/` | Mac-side files: the GPU memory limit startup file, `get-qwen4` and `measure-context` |
| `templates/handoff/` | The handoff kit |

## Credits

- `.devcontainer/Dockerfile`, `.devcontainer/devcontainer.json` and `.devcontainer/init-firewall.sh` are adapted from Anthropic's reference dev container ([`anthropics/claude-code`, `.devcontainer/`](https://github.com/anthropics/claude-code/tree/main/.devcontainer)), © Anthropic PBC, which is subject to [Anthropic's Commercial Terms](https://www.anthropic.com/legal/commercial-terms). The changes from it are marked in each file. If Anthropic asks, those files will be removed.
- [Trail of Bits' `claude-code-devcontainer`](https://github.com/trailofbits/claude-code-devcontainer) (Apache-2.0) was a reference for the design.
- Local models: [Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B) by the Qwen team, the [mlx-community](https://huggingface.co/mlx-community/Qwen4-35B-A3B-oQ4e-mtp) oQ4e build, served by [oMLX](https://github.com/jundot/omlx); fallback models via [Ollama](https://ollama.com).
