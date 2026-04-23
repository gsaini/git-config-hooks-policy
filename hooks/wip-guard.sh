#!/usr/bin/env bash
# policy/hooks/wip-guard.sh
# Fires on: pre-push. Refuses to push commits whose subject begins with
# WIP / wip / fixup! / squash! / amend! — i.e. work clearly meant to be
# rebased away before reaching a remote.
#
# Reads the standard pre-push stdin format:
#   <local-ref> <local-sha> <remote-ref> <remote-sha>

set -u

BOLD=$'\e[1m'; DIM=$'\e[2m'; RED=$'\e[31m'; CYAN=$'\e[36m'; RST=$'\e[0m'
if [ "${FORCE_COLOR:-0}" != "1" ] && [ ! -t 2 ]; then BOLD= DIM= RED= CYAN= RST=; fi

ZERO='0000000000000000000000000000000000000000'
# Match WIP / wip as a standalone token (followed by space, colon, or EOL),
# plus the rebase-todo prefixes fixup! / squash! / amend!. We avoid `\b`
# because bash's [[ =~ ]] uses POSIX ERE, which doesn't portably honor it.
PATTERN='^(WIP|wip)([[:space:]:]|$)|^(fixup|squash|amend)!'

bad=()
while read -r local_ref local_sha remote_ref remote_sha; do
    [ -z "${local_sha:-}" ] && continue
    [ "$local_sha" = "$ZERO" ] && continue   # branch deletion — nothing to scan

    if [ "$remote_sha" = "$ZERO" ]; then
        # New branch — limit the walk so we don't scan the whole graph.
        range="$local_sha --not --remotes"
    else
        range="$remote_sha..$local_sha"
    fi

    while IFS= read -r line; do
        [ -z "$line" ] && continue
        sha="${line%% *}"
        subject="${line#* }"
        if [[ "$subject" =~ $PATTERN ]]; then
            bad+=("$sha  $subject")
        fi
    done < <(git log --format='%h %s' $range 2>/dev/null)
done

if [ "${#bad[@]}" -gt 0 ]; then
    printf '\n%b✗%b %bwip-guard%b — refusing to push commits that look unfinished\n\n' \
        "$RED$BOLD" "$RST" "$BOLD" "$RST"
    for entry in "${bad[@]}"; do
        printf '  %b%s%b\n' "$BOLD" "$entry" "$RST"
    done
    printf '\n  %bRebase these out of the branch before pushing:%b\n' "$DIM" "$RST"
    printf '    %bgit rebase -i --autosquash @{upstream}%b   %b# folds fixup!/squash! automatically%b\n' \
        "$CYAN" "$RST" "$DIM" "$RST"
    printf '    %bgit commit --amend%b                       %b# for a single WIP at HEAD%b\n\n' \
        "$CYAN" "$RST" "$DIM" "$RST"
    exit 1
fi
exit 0
