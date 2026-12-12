#!/bin/bash
# Runs once when the container is created (and again after each rebuild).
# Installs the agents' config files into their named volumes.
set -euo pipefail

SHARE=/usr/local/share/code-container

# opencode: always install the repo's config, so changes in this repo reach
# the container on rebuild, but keep the default model chosen with `model`
# (if it still exists) and an oMLX API key set with `model omlx-key`.
oc_dir="$HOME/.config/opencode"
oc_conf="$oc_dir/opencode.json"
mkdir -p "$oc_dir"
cp "$SHARE/opencode.json" "$oc_conf.tmp"
if [ -f "$oc_conf" ]; then
    current_model="$(jq -r '.model // empty' "$oc_conf" 2>/dev/null || true)"
    provider="${current_model%%/*}"
    model_id="${current_model#*/}"
    if [ -n "$current_model" ] &&
        jq -e --arg p "$provider" --arg m "$model_id" '.providers[$p].models[$m]' "$oc_conf.tmp" >/dev/null; then
        jq --arg m "$current_model" '.model = $m' "$oc_conf.tmp" > "$oc_conf.tmp2" && mv "$oc_conf.tmp2" "$oc_conf.tmp"
    fi
    omlx_key="$(jq -r '.providers.omlx.settings.apiKey // empty' "$oc_conf" 2>/dev/null || true)"
    if [ -n "$omlx_key" ] && [ "$omlx_key" != "local" ]; then
        jq --arg k "$omlx_key" '.providers.omlx.settings.apiKey = $k' "$oc_conf.tmp" > "$oc_conf.tmp2" && mv "$oc_conf.tmp2" "$oc_conf.tmp"
    fi
fi
mv "$oc_conf.tmp" "$oc_conf"
chmod 600 "$oc_conf"
echo "opencode config installed at $oc_conf (model: $(jq -r .model "$oc_conf"))"

# opencode's shared background service has its own environment: hide the
# free cloud models there too, so nothing can fall back to them.
opencode service set env OPENCODE_DISABLE_FREE_MODELS 1 >/dev/null 2>&1 || true

# Codex: install the config only if there isn't one, so later edits stay.
codex_conf="$HOME/.codex/config.toml"
mkdir -p "$HOME/.codex"
if [ ! -f "$codex_conf" ]; then
    cp "$SHARE/codex-config.toml" "$codex_conf"
    echo "Codex config installed at $codex_conf"
fi

# GitHub CLI as git's credential helper, once `gh auth login` has run.
# (VS Code's own helper, which would hand out the Mac's credentials, is
# switched off on the Mac: README step "Configure VS Code".)
if gh auth status >/dev/null 2>&1; then
    gh auth setup-git
fi
