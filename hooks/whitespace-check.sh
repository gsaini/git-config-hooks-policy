#!/usr/bin/env bash
# policy/hooks/whitespace-check.sh
# Fires on: pre-commit. Rejects staged changes with trailing whitespace,
# space-before-tab, or leftover merge-conflict markers — all in one pass
# via `git diff --check`, which is the canonical git-native checker.

set -u

BOLD=$'\e[1m'; DIM=$'\e[2m'; RED=$'\e[31m'; CYAN=$'\e[36m'; RST=$'\e[0m'
if [ "${FORCE_COLOR:-0}" != "1" ] && [ ! -t 2 ]; then BOLD= DIM= RED= CYAN= RST=; fi

# Use the empty-tree as a base when there is no HEAD (fresh repo, first commit).
if git rev-parse --verify HEAD >/dev/null 2>&1; then
    against=HEAD
else
    against=$(git hash-object -t tree /dev/null)
fi

# `--check` reports whitespace errors and conflict markers; non-zero on any hit.
output="$(git diff-index --check --cached "$against" -- 2>&1)" && exit 0

printf '\n%b✗%b %bwhitespace-check%b — staged changes contain whitespace errors or conflict markers\n\n' \
    "$RED$BOLD" "$RST" "$BOLD" "$RST"
printf '%s\n\n' "$output" | sed 's/^/  /'
printf '  %bFix, re-stage, and retry:%b\n' "$DIM" "$RST"
printf '    %bgit diff --check%b      %b# preview the offending lines%b\n' "$CYAN" "$RST" "$DIM" "$RST"
printf '    %bgit add -u && git commit%b\n\n' "$CYAN" "$RST"
exit 1
