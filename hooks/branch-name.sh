#!/usr/bin/env bash
# policy/hooks/branch-name.sh
# Fires on: pre-push. Enforces topic-branch naming so history stays
# scannable and tooling (auto-changelog, release notes) can group by type.
#
# Convention:
#   <type>/<kebab-slug>
#   types: feat, fix, hotfix, chore, docs, refactor, perf, test, build, ci, release
#
# Allowed examples:
#   feat/stripe-webhook
#   fix/null-user-response
#   release/2026-04
#
# Protected branches (main/master/trunk/production/release) bypass this check —
# `no-direct-main` already prevents commits there; pushes are usually fast-forwards
# from CI or maintainers and shouldn't be name-policed.

set -u

BOLD=$'\e[1m'; DIM=$'\e[2m'; RED=$'\e[31m'; CYAN=$'\e[36m'; RST=$'\e[0m'
if [ "${FORCE_COLOR:-0}" != "1" ] && [ ! -t 2 ]; then BOLD= DIM= RED= CYAN= RST=; fi

PROTECTED='^(main|master|trunk|production|release)$'
PATTERN='^(feat|fix|hotfix|chore|docs|refactor|perf|test|build|ci|release)/[a-z0-9]([a-z0-9._-]*[a-z0-9])?$'

ZERO='0000000000000000000000000000000000000000'
bad=()
while read -r local_ref local_sha _remote_ref _remote_sha; do
    [ -z "${local_ref:-}" ] && continue
    [ "$local_sha" = "$ZERO" ] && continue            # branch deletion
    [[ "$local_ref" == refs/heads/* ]] || continue    # only branches, not tags

    branch="${local_ref#refs/heads/}"
    [[ "$branch" =~ $PROTECTED ]] && continue
    [[ "$branch" =~ $PATTERN ]]   && continue
    bad+=("$branch")
done

if [ "${#bad[@]}" -gt 0 ]; then
    printf '\n%b✗%b %bbranch-name%b — branch name does not match policy\n\n' \
        "$RED$BOLD" "$RST" "$BOLD" "$RST"
    for b in "${bad[@]}"; do
        printf '  %bGot:%b %b%s%b\n' "$DIM" "$RST" "$RED" "$b" "$RST"
    done
    printf '\n  %bExpected:%b %b<type>/<kebab-slug>%b   (type ∈ feat fix hotfix chore docs refactor perf test build ci release)\n\n' \
        "$DIM" "$RST" "$BOLD" "$RST"
    printf '  %bRename and re-push:%b\n' "$DIM" "$RST"
    printf '    %bgit branch -m feat/your-change%b\n' "$CYAN" "$RST"
    printf '    %bgit push -u origin feat/your-change%b\n\n' "$CYAN" "$RST"
    exit 1
fi
exit 0
