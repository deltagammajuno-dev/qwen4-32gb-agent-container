#!/bin/bash
# Tests for bin/kit-check's "Shadow references" section: one fixture repo per
# check, each built to trip it, and a clean repo that must pass with no WARN.
#
#   tests/kit-check.sh            uses bin/kit-check next to this folder
#   KIT_CHECK=/path tests/kit-check.sh
#
# Run it in the container (bash 5, perl, GNU tools), where kit-check runs.
# No CI: run it by hand after changing kit-check.
set -uo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
KC="${KIT_CHECK:-$here/../bin/kit-check}"
[ -x "$KC" ] || { echo "kit-check.sh: $KC isn't executable (chmod +x it)" >&2; exit 1; }
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
passed=0
failed=0

# A clean, onboarded repo: kit files, a routed decisions file, some source.
fixture() {
    local d="$work/$1"
    mkdir -p "$d/.handoff" "$d/docs/decisions" "$d/src"
    cd "$d" || exit 1
    git init -q && git config user.name t && git config user.email t@t
    printf '# AGENTS.md\n\nThe brief.\n' > AGENTS.md
    printf '# Tests\n\n```\nfocused: true\nfull: true\n```\n\n## Baseline\n\nNone, as of %s.\n' "$(date +%F)" > .handoff/tests.md
    cat > CLAUDE.md <<'EOF'
# Project

## Where things are

| Working on | Read first | Skill |
| --- | --- | --- |
| the Seq | `docs/decisions/seq.md` | |
| tile faces | `design/LAYOUT.md`, `docs/decisions/seq.md` | |
EOF
    mkdir -p design && printf '# Layout\n' > design/LAYOUT.md
    printf '# The sequencer\n\n## The Seq\n\nIt plays steps (#99).\n' > docs/decisions/seq.md
    printf 'export const a = 1;\n' > src/a.ts
}

# The Shadow references section of a kit-check run in the current fixture.
shadow() {
    "$KC" 2>&1 | sed -n '/^Shadow references/,/^Tests/p'
}

check() {
    # check NAME PATTERN: the section has a WARN matching PATTERN.
    local out
    out="$(shadow)"
    if printf '%s\n' "$out" | grep -E '^  WARN ' | grep -q -E "$2"; then
        echo "ok    $1"; passed=$((passed + 1))
    else
        echo "FAIL  $1: no WARN matching /$2/"; printf '%s\n' "$out" | sed 's/^/      /'
        failed=$((failed + 1))
    fi
}

clean() {
    # clean NAME: the section has no WARN at all.
    local out
    out="$(shadow)"
    if printf '%s\n' "$out" | grep -q -E '^  WARN '; then
        echo "FAIL  $1: expected no WARN"; printf '%s\n' "$out" | sed 's/^/      /'
        failed=$((failed + 1))
    else
        echo "ok    $1"; passed=$((passed + 1))
    fi
}

long_spec() {
    { echo "# Spec"; for i in $(seq 1 150); do echo "Line $i of the old spec."; done; } > "$1"
}

fixture clean
clean "a repo with no handoff spec and no history docs passes"

fixture defer
printf '\nWhere this is silent, the old brief holds.\n' >> docs/decisions/seq.md
check "defer clause" 'defers to another doc'

# The summary counts the section's WARNs (they come from a pipeline).
total="$("$KC" 2>&1 | grep -c '^  WARN ')"
summary="$("$KC" 2>&1 | tail -n1 | grep -o -E '[0-9]+ WARN' | grep -o -E '[0-9]+')"
if [ "$total" = "$summary" ]; then echo "ok    WARNs are counted in the summary ($total)"; passed=$((passed + 1))
else echo "FAIL  the summary says $summary WARN, but $total were printed"; failed=$((failed + 1)); fi

fixture defer-reference
printf '# Index\n\nThe prototype brief stays the reference for colors.\n' > docs/INDEX.md
check "defer clause outside the decisions files" 'docs/INDEX.md:3: defers'

fixture still-hold
printf '\nA still hold on a step sets it alone.\n' >> docs/decisions/seq.md
clean "\"a still hold\" (a gesture) isn't a defer clause"

fixture monolith
long_spec docs/SPEC.md
check "spec still more than an index after the fold started" 'still more than an index'

fixture order
rm -r docs/decisions
long_spec SPEC.md
check "onboarded before the fold" 'onboarded before the fold'

fixture history-routed
mkdir -p docs/history
printf '> History only. Not read for development.\n\n# Old brief\n' > docs/history/BRIEF.md
printf '\nSee `docs/history/BRIEF.md` for colors.\n' >> CLAUDE.md
check "history doc still routed" 'docs/history/BRIEF.md is history but still routed'

fixture history-cited
mkdir -p docs/history
printf '> History only. Not read for development.\n\n# Old brief\n' > docs/history/BRIEF.md
printf '// The colors come from BRIEF.md.\nexport const b = 2;\n' > src/b.ts
clean "history doc cited from code as the origin"

fixture history-cited-by-decisions
mkdir -p docs/history
printf '> History only. Not read for development.\n\n# Old brief\n' > docs/history/BRIEF.md
printf '\nThe colors are in docs/history/BRIEF.md.\n' >> docs/decisions/seq.md
check "history doc cited from a decisions file" 'BRIEF.md is history but still routed, from: docs/decisions/seq.md'

fixture history-no-banner
mkdir -p docs/history
printf '# Old brief\n' > docs/history/BRIEF.md
check "history doc without the banner" 'BRIEF.md is in docs/history/ without the banner'

fixture history-missing
printf '// From docs/history/GONE.md.\nexport const g = 4;\n' > src/g.ts
check "code citing a history doc that doesn't exist" 'src/g.ts names docs/history/GONE.md'

fixture banner-outside
printf '> History only. Not read for development.\n\n# Old plan\n' > docs/OLDPLAN.md
printf '\n| the plan | `docs/OLDPLAN.md` | |\n' >> CLAUDE.md
check "a bannered doc outside docs/history still routed" 'docs/OLDPLAN.md is history'

fixture banner-quoted
{ printf '# Rules\n\n'; for i in 1 2 3 4 5 6; do echo "Line $i."; done; printf 'Retired docs start with "History only. Not read for development."\n'; } > docs/RULES.md
printf '| rules | `docs/RULES.md` | |\n' >> CLAUDE.md
clean "a doc that quotes the banner below its top isn't history"

fixture dangling
printf 'anchors: SPEC (§[0-9.]+[a-z]?)\n' >> .handoff/tests.md
printf '// SPEC §5.38: the step grid.\nexport const c = 3;\n' > src/c.ts
check "citation no heading holds" 'cites §5.38, which no heading holds'

fixture retired
printf 'anchors: SPEC (§[0-9.]+[a-z]?)\n' >> .handoff/tests.md
printf '// SPEC §5.38: the step grid.\nexport const c = 3;\n' > src/c.ts
printf '\n## §5.38 The old grid (retired)\n' >> docs/decisions/seq.md
check "citation only a retired heading holds" 'only a retired heading holds'

fixture resolved
printf 'anchors: SPEC (§[0-9.]+[a-z]?)\n' >> .handoff/tests.md
printf '// SPEC §5.38: the step grid.\nexport const c = 3;\n' > src/c.ts
printf '\n## §5.38 The step grid\n' >> docs/decisions/seq.md
clean "a citation whose anchor is a live heading passes"

fixture two-homes
printf '# Spec index\n' > docs/SPEC.md
printf '| the Arp | `docs/decisions/seq.md`, `docs/SPEC.md` §5.40 | |\n' >> CLAUDE.md
check "routing row with two homes" 'routes "the Arp" to 2 docs'

fixture two-homes-section
printf '| the Arp | `docs/decisions/seq.md` and SPEC §5.40 | |\n' >> CLAUDE.md
check "routing row naming an area file and a spec section" 'routes "the Arp" to 2 docs'

fixture one-area-split
mkdir -p docs/decisions/seq
printf '# The Seq tile\n' > docs/decisions/seq/tile.md
printf '| the Seq tile | `docs/decisions/seq.md`, `docs/decisions/seq/tile.md` | |\n' >> CLAUDE.md
clean "an area file and a module file inside it are one home"

fixture versions
printf '\n## The Arp (0.91.0, #96)\n' >> docs/decisions/seq.md
check "version in a heading" 'version in a heading'

fixture section-numbers
printf '\n## §5.38 The step grid\n' >> docs/decisions/seq.md
clean "a section-number anchor in a heading isn't a version"

echo
echo "$passed passed, $failed failed."
[ "$failed" -eq 0 ]
