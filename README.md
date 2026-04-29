# claude-guard

Shared Claude Code config that blocks reading, writing, or editing files that look like secrets — `.env`, `.pem`, `~/.ssh/`, `~/.aws/`, anything with `secret`/`token`/`credential` in the name, etc.

Simplified version of [dwarvesf/claude-guardrails](https://github.com/dwarvesf/claude-guardrails/blob/main/full/SETUP.md).

## Contents

- `settings.json` — permission `deny` rules + hook wiring
- `hooks/secret-guard/secret-guard.sh` — PreToolUse hook on `Bash|Read|Write|Edit`
- `hooks/scan-secrets/scan-secrets.sh` — UserPromptSubmit hook
- `CLAUDE.md` — global instruction reminding Claude not to read env files / secret stores

## Setup

```bash
cp -r hooks/* ~/.claude/hooks/
cp CLAUDE.md ~/.claude/CLAUDE.md

# Merge settings.json's `deny` array and `hooks` block into your existing
# ~/.claude/settings.json — do NOT overwrite, or you'll lose your personal
# `allow` rules, theme, etc.
```

Then open `/hooks` once in Claude Code (or restart) so the matcher reloads.

## How it works

Two layers:

1. **`deny` rules** in `settings.json` — enforced by Claude Code's permission system. Block `Read`, `Write`, and `Edit` of secret-shaped paths (`**/.env`, `**/*.pem`, `~/.ssh/**`, etc.).
2. **`secret-guard.sh` hook** — fires on every `Bash|Read|Write|Edit`. Two responsibilities:
   - Block Bash readers/movers (`cat`, `grep`, `cp`, `tar`, ...) when paired with a secret-shaped path token. Catches both reads and laundering attempts (`cp .env /tmp/neutral.txt`).
   - Re-check `Read`/`Write`/`Edit` `file_path` against the same regex. Catches absolute paths that the `**/...` deny patterns silently miss (e.g. `/tmp/foo/.env`).

Keep both layers — the deny rules alone are insufficient for paths outside the workspace, and the hook alone misses some permission-system shortcuts.

## False positives

The path regex is intentionally broad — any path containing `secret`, `token`, `credential`, `passphrase`, `mnemonic` will trip it, even if the file isn't actually a credential. Rename the path or rephrase the command rather than bypassing the guard.
