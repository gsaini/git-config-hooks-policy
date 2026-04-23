# git-config-hooks-policy

![Bash](https://img.shields.io/badge/Bash-4EAA25?style=for-the-badge&logo=gnu-bash&logoColor=white)
![Git](https://img.shields.io/badge/Git%202.54+-F05032?style=for-the-badge&logo=git&logoColor=white)
![macOS](https://img.shields.io/badge/macOS-000000?style=for-the-badge&logo=apple&logoColor=white)
![Linux](https://img.shields.io/badge/Linux-FCC624?style=for-the-badge&logo=linux&logoColor=black)
![Conventional Commits](https://img.shields.io/badge/Conventional%20Commits-FE5196?style=for-the-badge&logo=conventionalcommits&logoColor=white)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow?style=for-the-badge)

A drop-in **Policy Bundle** that uses Git 2.54's new config-based hooks to
enforce a consistent set of pre-commit / commit-msg / pre-push checks across
every repository on a developer machine — **without** touching any repo's
`.git/hooks/` directory, **without** using the all-or-nothing `core.hooksPath`
setting, and **with** one-line per-repo opt-outs.

> Companion walkthrough repo: **[git-config-hooks-demo](https://github.com/gsaini/git-config-hooks-demo)**
> — a narrated, sandboxed demo you can run in ~60 seconds.

---

## At a glance

| Aspect | Detail |
| --- | --- |
| **What it is** | A `policy.gitconfig.tmpl` fragment + eight hook scripts. |
| **What it does** | Blocks leaked secrets, oversized blobs, whitespace/conflict-marker bugs, and WIP/fixup pushes; enforces Conventional Commits and branch-naming convention; guards protected branches; reminds you to run tests. |
| **How it deploys** | Ship to a known path on every dev box; add one `[include]` line to `/etc/gitconfig` or `~/.gitconfig`. |
| **Dependencies** | `git >= 2.54`, `bash`, POSIX `grep`. Nothing else. |
| **Opt-outs** | One line per-repo: `git config set hook.<name>.enabled false`. |
| **Reversibility** | Remove the `[include]` line; machine is instantly back to stock. |

---

## Requirements

- **Git 2.54 or later.** Check with `git --version`. The `hook.<name>.*` config
  schema and the `git hook list/run` subcommands were introduced in 2.54.
  ([highlights blog](https://github.blog/open-source/git/highlights-from-git-2-54/),
  `man git-hook`)
- **Bash 3.2+.** macOS default `/bin/bash` is fine. Hook scripts use
  `#!/usr/bin/env bash`.
- **POSIX `grep` with `-E`.** Standard on every modern Unix.

---

## Install (single machine)

```bash
# 1. Clone to a stable path (this IS the policy's runtime location — no build step).
git clone https://github.com/gsaini/git-config-hooks-policy.git ~/.git-policy

# 2. Render the template — substitute __POLICY_ROOT__ with the absolute path.
sed "s|__POLICY_ROOT__|$HOME/.git-policy|g" \
    ~/.git-policy/policy.gitconfig.tmpl \
    > ~/.git-policy/policy.gitconfig

# 3. Include the rendered fragment from your ~/.gitconfig.
git config --global include.path ~/.git-policy/policy.gitconfig

# Verify — run this inside any existing repo on your machine.
git hook list --show-scope pre-commit
#   global  secret-scan
#   global  no-direct-main
```

**Upgrade path:** `cd ~/.git-policy && git pull` — no re-install, no re-render
if paths didn't change. The `[include]` stays put.

**Uninstall:** `git config --global --unset include.path` (or edit
`~/.gitconfig` and remove the `[include]` stanza). Every repo is instantly
back to stock behavior.

---

## Install (org-wide / fleet)

For a managed fleet (MDM, dotfiles, Ansible, Chef, Jamf, etc.), install at
**system scope** so new repos get the policy before a developer ever touches
them.

```bash
# Ship the repo to /opt/git-policy on every workstation.
sudo git clone https://github.com/gsaini/git-config-hooks-policy.git /opt/git-policy

# Render with the system-wide path.
sudo sh -c 'sed "s|__POLICY_ROOT__|/opt/git-policy|g" \
    /opt/git-policy/policy.gitconfig.tmpl \
    > /opt/git-policy/policy.gitconfig'

# Include from /etc/gitconfig (system scope).
sudo git config --system include.path /opt/git-policy/policy.gitconfig
```

Hooks listed inside any repo now show `scope=system`. Users can still override
at `global` or `local` scope — including `enabled = false` — without needing
root access.

---

## What's in the bundle

Eight hooks. Each is a standalone bash script in `hooks/`.

### 1. `secret-scan` — block leaked credentials

**Fires on:** `pre-commit`, `pre-push`

Scans staged content (pre-commit) or all tracked files (pre-push) for
well-known credential patterns:

| Pattern | Catches |
| --- | --- |
| `AKIA[0-9A-Z]{16}` | AWS access key IDs |
| `-----BEGIN (RSA &#124; EC &#124; DSA &#124; OPENSSH &#124; PGP )?PRIVATE KEY-----` | PEM-encoded private keys |
| `ghp_[A-Za-z0-9]{36,}` | GitHub personal access tokens |
| `xox[baprs]-[A-Za-z0-9-]{10,}` | Slack API tokens |
| `"type": "service_account"` | Google service-account JSON keys |
| `sk-[A-Za-z0-9]{32,}` | OpenAI-style secret keys |

Output on hit: file:line, the matched line, a descriptive label, and
actionable next-steps. Blocks the commit/push with a non-zero exit.

### 2. `no-direct-main` — protected-branch guard

**Fires on:** `pre-commit`

Refuses to commit on any branch whose name matches
`^(main|master|trunk|production|release)$`. Suggests `git switch -c
feat/your-change` in the error output.

### 3. `whitespace-check` — trailing whitespace + conflict-marker guard

**Fires on:** `pre-commit`

Runs `git diff-index --check --cached` against the staged tree, which is
git's own canonical checker for trailing whitespace, space-before-tab, and
unresolved merge-conflict markers (`<<<<<<<`, `=======`, `>>>>>>>`). Catches
the "I forgot to finish resolving the merge" footgun before it reaches a
review.

### 4. `large-file-guard` — oversized-blob blocker

**Fires on:** `pre-commit`

Rejects any staged file larger than the configured threshold (default
**5 MiB**). Sized via the staged blob (`git cat-file -s :path`), so a
modified working-tree copy doesn't escape the check. Tunable per-repo:

```bash
git config hook.large-file-guard.maxbytes 10485760   # 10 MiB
HOOK_MAX_FILE_BYTES=20971520 git commit ...          # 20 MiB, one-shot
```

Suggests Git LFS or `git restore --staged` in the error output.

### 5. `conventional-commit` — subject-line validator

**Fires on:** `commit-msg`

Enforces [Conventional Commits 1.0](https://www.conventionalcommits.org/):

```text
^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([^)]+\))?!?: .{1,72}$
```

Valid examples:

- `feat(payments): add Stripe webhook receiver`
- `fix(api): handle null response from /users`
- `refactor(auth)!: rename Session → AuthSession  (BREAKING)`
- `docs: clarify retry behavior`

### 6. `branch-name` — topic-branch naming policy

**Fires on:** `pre-push`

Enforces `<type>/<kebab-slug>` for any branch being pushed, where `type`
is one of: `feat`, `fix`, `hotfix`, `chore`, `docs`, `refactor`, `perf`,
`test`, `build`, `ci`, `release`. Protected branches
(`main|master|trunk|production|release`) are skipped — `no-direct-main`
already guards them at commit time. Keeps history scannable and lets
release-note tooling group changes by type.

### 7. `wip-guard` — block half-finished commits from reaching the remote

**Fires on:** `pre-push`

Walks the commits being pushed and refuses any whose subject starts with
`WIP`, `fixup!`, `squash!`, or `amend!`. Limits the walk so first-time
pushes don't scan the whole graph. Suggests `git rebase -i --autosquash
@{upstream}` to fold them out before retrying.

### 8. `tests-reminder` — pre-push nudge

**Fires on:** `pre-push`

Non-blocking. Prints a three-item checklist (tests, docs, PR description)
and exits 0. Use it to get a "have you?" reminder without breaking CI-less
push flows.

---

## How it works (30-second tour)

Git 2.54 introduced three config keys and two new subcommands:

```ini
[hook "<friendly-name>"]
    command = <path or shell oneliner>   # what to run
    event   = <hook-event>               # multi-valued — fire on multiple events
    enabled = true | false               # opt-in/opt-out without deleting config
```

```text
git hook list --show-scope <event>     # inspect configured hooks + scope/disabled badges
git hook run <event> [-- <args>]       # invoke the hook chain manually
```

Hooks from config fire in **the order git encounters their config during
parse**. Traditional `.git/hooks/<event>` scripts still work and run **last**.

Our policy fragment defines four `[hook "..."]` sections. Including the
fragment from `~/.gitconfig` or `/etc/gitconfig` registers all of them at
global (or system) scope. No repo setup needed.

See `man git-hook` and `man githooks` for the full spec.

---

## Per-repo opt-outs

The killer feature. You have a documentation repo that legitimately commits
on `main`? One line:

```bash
cd ~/code/docs
git config set hook.no-direct-main.enabled false
```

Verify:

```bash
git hook list --show-scope pre-commit
# global           secret-scan
# global  disabled no-direct-main
```

The global hook is still *configured* — it just skips for this repo.
Re-enable with `git config set hook.no-direct-main.enabled true` or
`git config unset hook.no-direct-main.enabled`.

---

## Customizing / adding hooks

All hook scripts are plain bash. Fork this repo and edit them directly.

**Add a new hook:**

1. Drop an executable script into `hooks/` (e.g. `hooks/my-check.sh`).
2. Add a stanza to `policy.gitconfig.tmpl`:
   ```ini
   [hook "my-check"]
       command = __POLICY_ROOT__/hooks/my-check.sh
       event = pre-commit
   ```
3. Re-render (`sed … > policy.gitconfig`) — done.

**Honor `FORCE_COLOR=1`** in your script so the demo driver and CI logs render
with color; check `[ -t 2 ]` otherwise. All four bundled hooks follow this
convention.

---

## Testing your changes

The easiest way to exercise the bundle end-to-end is the companion demo
repo — it sandboxes `$GIT_CONFIG_GLOBAL` and `$GIT_CONFIG_SYSTEM` so your
real config is never touched:

```bash
git clone https://github.com/gsaini/git-config-hooks-demo.git
cd git-config-hooks-demo
./run.sh
```

For isolated unit testing, call the scripts directly:

```bash
cd /tmp && git init test-sbx && cd test-sbx
echo 'AWS_ACCESS_KEY_ID=AKIAIOSFODNN7EXAMPLE' > leak.env
git add leak.env
FORCE_COLOR=1 ~/.git-policy/hooks/secret-scan.sh
# prints findings, exits 1
```

---

## Troubleshooting

### `git hook list` shows nothing

- Is `git --version` ≥ 2.54?
- Did the `[include]` line actually land in the right config file? Check
  `git config --list --show-origin | grep hook.` — the `origin` column tells
  you which file each key came from.
- Was the template rendered? An un-rendered `policy.gitconfig` still contains
  `__POLICY_ROOT__` and git won't expand it.

### Hook works on commit but not on `git commit --amend`

Both invoke `pre-commit` and `commit-msg` — check exit codes. `--amend` with
`-n` / `--no-verify` bypasses all hooks; if you suspect bypass, verify the
commit command.

### Colors missing in CI logs

Set `FORCE_COLOR=1` in the CI environment. All bundled hooks honor it.

### "Unknown hook event" warnings

You're registering an event name Git doesn't recognize. Use one from
`man githooks`. For wrapper-tool hooks, use `--allow-unknown-hook-name` when
invoking `git hook run` — **do not** use it to silence typos.

---

## Security notes

- Config-based hooks are **executed as the current user**. Git provides no
  trust/allowlist mechanism. A malicious entry in a user-writable global
  config is equivalent to a malicious entry in `.git/hooks/` — treat them
  the same way.
- Never deploy via a mechanism that lets untrusted input mutate the
  `command` field. System-scope installation from root-owned paths is the
  most defensible rollout.
- `enabled = false` disables at parse time; the command is never exec'd.

---

## Related

- **[git-config-hooks-demo](https://github.com/gsaini/git-config-hooks-demo)** — interactive, sandboxed walkthrough.
- [Git 2.54 highlights (GitHub blog)](https://github.blog/open-source/git/highlights-from-git-2-54/)
- [`man git-hook`](https://git-scm.com/docs/git-hook)
- [`man githooks`](https://git-scm.com/docs/githooks) — complete list of hook events.
- [Conventional Commits 1.0](https://www.conventionalcommits.org/)

---

## License

MIT — see [LICENSE](./LICENSE).
