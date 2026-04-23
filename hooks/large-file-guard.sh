#!/usr/bin/env bash
# policy/hooks/large-file-guard.sh
# Fires on: pre-commit. Blocks staged files larger than a configurable
# threshold (default 5 MiB) so binaries don't accidentally land in history.
#
# Tunable via:
#   git config hook.large-file-guard.maxbytes 10485760    # 10 MiB, repo-local override
#   HOOK_MAX_FILE_BYTES=10485760 git commit ...           # one-shot env override

set -u

BOLD=$'\e[1m'; DIM=$'\e[2m'; RED=$'\e[31m'; YEL=$'\e[33m'; CYAN=$'\e[36m'; RST=$'\e[0m'
if [ "${FORCE_COLOR:-0}" != "1" ] && [ ! -t 2 ]; then BOLD= DIM= RED= YEL= CYAN= RST=; fi

DEFAULT_MAX=$((5 * 1024 * 1024))   # 5 MiB
max="${HOOK_MAX_FILE_BYTES:-$(git config --type=int hook.large-file-guard.maxbytes 2>/dev/null || echo "")}"
[ -z "$max" ] && max="$DEFAULT_MAX"

human() {
    # Pretty-print bytes as KiB / MiB without bc.
    local b=$1
    if   [ "$b" -ge $((1024 * 1024)) ]; then printf '%d MiB' "$((b / 1024 / 1024))"
    elif [ "$b" -ge 1024 ];              then printf '%d KiB' "$((b / 1024))"
    else                                      printf '%d B'   "$b"
    fi
}

hits=0
while IFS= read -r f; do
    [ -f "$f" ] || continue
    # Use the staged blob size (works even if working-tree copy was modified).
    size="$(git cat-file -s ":$f" 2>/dev/null || stat -f%z "$f" 2>/dev/null || stat -c%s "$f" 2>/dev/null || echo 0)"
    [ "$size" -le "$max" ] && continue
    if [ $hits -eq 0 ]; then
        printf '\n%b✗%b %blarge-file-guard%b — staged files exceed %b%s%b limit\n\n' \
            "$RED$BOLD" "$RST" "$BOLD" "$RST" "$BOLD" "$(human "$max")" "$RST"
    fi
    hits=$((hits + 1))
    printf '  %b%s%b  %b(%s)%b\n' "$BOLD" "$f" "$RST" "$YEL" "$(human "$size")" "$RST"
done < <(git diff --cached --name-only --diff-filter=ACM 2>/dev/null)

if [ $hits -gt 0 ]; then
    printf '\n  %bLarge binaries bloat clones forever — even after deletion.%b\n' "$DIM" "$RST"
    printf '  %b• Move to Git LFS:%b %bgit lfs track "*.<ext>" && git add .gitattributes <file>%b\n' "$DIM" "$CYAN" "$RST"
    printf '  %b• Or unstage:%b      %bgit restore --staged <file>%b\n' "$DIM" "$CYAN" "$RST"
    printf '  %b• Raise the limit (this repo only):%b %bgit config hook.large-file-guard.maxbytes <bytes>%b\n\n' \
        "$DIM" "$CYAN" "$RST"
    exit 1
fi
exit 0
