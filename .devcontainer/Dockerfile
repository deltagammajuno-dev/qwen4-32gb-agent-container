# Derived from Anthropic's reference dev container:
# https://github.com/anthropics/claude-code/tree/main/.devcontainer
# (fetched 2026-12-01 at commit d945a61). Changes from the reference are
# marked "code-container:".
#
# Build context is the repo root (see devcontainer.json), so paths below are
# relative to it.

# code-container: Node 24 LTS instead of the reference's node:20 (end of life
# in April 2026). Pinned by tag and digest.
FROM node:24.23.0-bookworm@sha256:cc20f01f0ea153efb1ec65804424f45637920784bba93874171d228c386fcb5f

ARG TZ
ENV TZ="$TZ"

# code-container: every tool is pinned. Bump these together and rebuild.
ARG CLAUDE_CODE_VERSION=2.1.331
ARG CODEX_VERSION=0.173.0
ARG OPENCODE_VERSION=2.4.3
ARG PLAYWRIGHT_VERSION=1.65.2
ARG GH_VERSION=2.106.0
ARG GIT_DELTA_VERSION=0.23.0
ARG ZSH_IN_DOCKER_VERSION=1.2.1
ARG RUSTUP_VERSION=1.29.3
ARG RUST_VERSION=1.97.0

# Install basic development tools and iptables/ipset
# code-container: gh comes from its pinned release below, not from apt.
RUN apt-get update && apt-get install -y --no-install-recommends \
  less \
  git \
  procps \
  sudo \
  fzf \
  zsh \
  man-db \
  unzip \
  gnupg2 \
  iptables \
  ipset \
  iproute2 \
  dnsutils \
  aggregate \
  jq \
  nano \
  vim \
  && apt-get clean && rm -rf /var/lib/apt/lists/*

# code-container: GitHub CLI from its pinned release (Debian's is years old).
RUN ARCH=$(dpkg --print-architecture) && \
  wget -q "https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_linux_${ARCH}.deb" && \
  dpkg -i "gh_${GH_VERSION}_linux_${ARCH}.deb" && \
  rm "gh_${GH_VERSION}_linux_${ARCH}.deb"

# Ensure default node user has access to /usr/local/share
RUN mkdir -p /usr/local/share/npm-global && \
  chown -R node:node /usr/local/share

ARG USERNAME=node

# Persist bash history.
RUN SNIPPET="export PROMPT_COMMAND='history -a' && export HISTFILE=/commandhistory/.bash_history" \
  && mkdir /commandhistory \
  && touch /commandhistory/.bash_history \
  && chown -R $USERNAME /commandhistory

# Set `DEVCONTAINER` environment variable to help with orientation
ENV DEVCONTAINER=true

# Create workspace and config directories and set permissions
# code-container: also the directories that get named volumes, so Docker
# creates each volume owned by node rather than root.
RUN mkdir -p /workspace /home/node/.claude /home/node/.codex \
    /home/node/.config/opencode /home/node/.config/gh \
    /home/node/.local/share/opencode && \
  chown -R node:node /workspace /home/node

WORKDIR /workspace

RUN ARCH=$(dpkg --print-architecture) && \
  wget -q "https://github.com/dandavison/delta/releases/download/${GIT_DELTA_VERSION}/git-delta_${GIT_DELTA_VERSION}_${ARCH}.deb" && \
  dpkg -i "git-delta_${GIT_DELTA_VERSION}_${ARCH}.deb" && \
  rm "git-delta_${GIT_DELTA_VERSION}_${ARCH}.deb"

# code-container: Playwright's Chromium and its system libraries, for project
# e2e suites. Installed as root into a shared path so any project's Playwright
# finds it. A project pinned to a different Playwright version wants a
# different Chromium build: see README, "Playwright".
ENV PLAYWRIGHT_BROWSERS_PATH=/opt/ms-playwright
RUN npx -y "playwright@${PLAYWRIGHT_VERSION}" install --with-deps chromium && \
  chmod -R a+rX /opt/ms-playwright && \
  ln -s "$(find /opt/ms-playwright -path '*/chrome-linux*/chrome' -type f | head -n1)" /usr/local/bin/playwright-chromium && \
  mkdir -p /opt/pw-browsers && ln -s /usr/local/bin/playwright-chromium /opt/pw-browsers/chromium && \
  /usr/local/bin/playwright-chromium --version && \
  apt-get clean && rm -rf /var/lib/apt/lists/* /root/.npm
# A stable path to that Chromium, whatever its build number or CPU type.
# Projects run their e2e suites on it, whatever Playwright version they use:
# A project's Playwright config can read PW_CHROMIUM or pass it as
# executablePath. /opt/pw-browsers/chromium is the same link, at a path some
# setups expect.
ENV PW_CHROMIUM=/usr/local/bin/playwright-chromium

# code-container: Rust, for projects such as orrisynth. rustup-init is pinned
# by version and SHA-256 (from static.rust-lang.org/rustup/archive). The
# toolchain matches orrisynth's rust-toolchain.toml (1.97.0, minimal profile,
# wasm32-unknown-unknown); a project pinning another version makes rustup
# download it from static.rust-lang.org, which the allowlist permits.
# Installed in /usr/local and owned by node, so cargo can write its registry
# cache. The base image already has gcc, which cargo needs as the linker.
ENV RUSTUP_HOME=/usr/local/rustup CARGO_HOME=/usr/local/cargo
ENV PATH=/usr/local/cargo/bin:$PATH
RUN ARCH=$(dpkg --print-architecture) && \
  case "$ARCH" in \
    amd64) T=x86_64-unknown-linux-gnu; SHA=b1c8cb14e30889e7e2999e6b69e62d9e9b9ffc0f4df8180564d306d9680e6c55 ;; \
    arm64) T=aarch64-unknown-linux-gnu; SHA=9f608c142e0e38a78957d0661ba1dfaf0b6fb37184cfaa4b9a0aa57af6184282 ;; \
    *) echo "no rustup checksum for $ARCH" >&2; exit 1 ;; \
  esac && \
  wget -q "https://static.rust-lang.org/rustup/archive/${RUSTUP_VERSION}/${T}/rustup-init" && \
  echo "${SHA}  rustup-init" | sha256sum -c - && \
  chmod +x rustup-init && \
  ./rustup-init -y --no-modify-path --profile minimal \
    --default-toolchain "${RUST_VERSION}" --target wasm32-unknown-unknown && \
  rm rustup-init && \
  chown -R node:node /usr/local/rustup /usr/local/cargo && \
  rustc --version && cargo --version

# Set up non-root user
USER node

# Install global packages
ENV NPM_CONFIG_PREFIX=/usr/local/share/npm-global
ENV PATH=$PATH:/usr/local/share/npm-global/bin

# Set the default shell to zsh rather than sh
ENV SHELL=/bin/zsh

# Set the default editor and visual
ENV EDITOR=nano
ENV VISUAL=nano

# Default powerline10k theme
RUN sh -c "$(wget -O- https://github.com/deluan/zsh-in-docker/releases/download/v${ZSH_IN_DOCKER_VERSION}/zsh-in-docker.sh)" -- \
  -p git \
  -p fzf \
  -a "source /usr/share/doc/fzf/examples/key-bindings.zsh" \
  -a "source /usr/share/doc/fzf/examples/completion.zsh" \
  -a "export PROMPT_COMMAND='history -a' && export HISTFILE=/commandhistory/.bash_history" \
  -x

# Install Claude
# code-container: plus Codex CLI and opencode. opencode 2.x is published as
# @opencode/cli; the old opencode-ai package is the 1.x line.
RUN npm install -g \
  "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
  "@openai/codex@${CODEX_VERSION}" \
  "@opencode/cli@${OPENCODE_VERSION}" \
  && npm cache clean --force

USER root

# code-container: the container's own files.
#   /usr/local/share/code-container  allowlist seed, configs, handoff kit
#   /usr/local/bin                   firewall script and the bin/ commands
#   /etc/claude-code                 Claude Code managed settings (deny rules)
#   /etc/opencode                    opencode system config (policies only)
#   /etc/git-hooks                   pre-push guard, enabled for every repo
COPY .devcontainer/allowlist.txt .devcontainer/opencode.json \
  .devcontainer/codex-config.toml .devcontainer/post-create.sh \
  /usr/local/share/code-container/
COPY templates/handoff /usr/local/share/code-container/handoff
COPY .devcontainer/claude-settings.json /etc/claude-code/managed-settings.json
COPY .devcontainer/opencode-policies.json /etc/opencode/opencode.json
COPY .devcontainer/git-hooks/ /etc/git-hooks/
COPY bin/ /usr/local/bin/
COPY .devcontainer/init-firewall.sh /usr/local/bin/
COPY .devcontainer/no-api-keys.sh /etc/profile.d/no-api-keys.sh

# Copy and set up firewall script
RUN chmod 0755 /usr/local/bin/init-firewall.sh /usr/local/bin/allow \
    /usr/local/bin/model /usr/local/bin/clone /usr/local/bin/handoff \
    /usr/local/bin/test-quiet /usr/local/bin/verify /usr/local/bin/handoff-stats \
    /usr/local/bin/kit-check \
    /usr/local/share/code-container/post-create.sh /etc/git-hooks/pre-push && \
  chmod 0644 /etc/claude-code/managed-settings.json /etc/opencode/opencode.json && \
  echo "node ALL=(root) NOPASSWD: /usr/local/bin/init-firewall.sh" > /etc/sudoers.d/node-firewall && \
  chmod 0440 /etc/sudoers.d/node-firewall && \
  git config --system core.hooksPath /etc/git-hooks && \
  echo '. /etc/profile.d/no-api-keys.sh' >> /etc/zsh/zshenv && \
  echo '. /etc/profile.d/no-api-keys.sh' >> /etc/bash.bashrc && \
  mkdir -p /var/lib/code-container && chmod 0755 /var/lib/code-container

USER node
