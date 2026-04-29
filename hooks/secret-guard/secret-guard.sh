#!/usr/bin/env bash
# secret-guard.sh — Claude Code PreToolUse hook.
# Matcher: Bash|Read|Write|Edit (any tool whose tool_input has command or file_path).
#
# Two input shapes are handled:
#
#   1. Bash: extracts .tool_input.command. Blocks (exit 2) when the command
#      both invokes a known reader/mover (cat/grep/python/cp/...) AND
#      references a path token that looks like a secret-bearing file
#      (.env, .pem, .key, ~/.ssh/, ~/.aws/, ~/.gnupg/, .npmrc, ...).
#
#   2. Read|Write|Edit (or anything else with tool_input.file_path): blocks
#      if the file_path itself matches the secret token regex.
#
# Fail-open on any internal error so a broken hook never wedges legit work.

set -u

command -v jq >/dev/null 2>&1 || exit 0

INPUT="$(cat)"

if ! echo "$INPUT" | jq -e . >/dev/null 2>&1; then
  exit 0
fi

# Shared secret-path / secret-name regex. Errs toward false-positive — renaming
# or rephrasing is cheap; leaking a credential isn't.
SECRET_RE='(\.env(\.|\b|/|$)|\.envrc\b|\.dev\.vars\b|\.pem\b|\.key\b|\.p12\b|\.pfx\b|\.p8\b|\.pkcs12\b|\.jks\b|\.keystore\b|(id_rsa|id_ed25519|id_ecdsa)([^a-zA-Z]|$)|known_hosts([^a-zA-Z]|$)|/\.ssh/|/\.aws/|/\.gnupg/|/\.kube/|/\.azure/|/\.config/gcloud/|/\.docker/config\.json|\.npmrc\b|\.pypirc\b|\.netrc\b|\.git-credentials\b|/secrets?/|secret|credential|token|passphrase|mnemonic|MetaMask|Exodus|Phantom|Solflare|Electrum)'

TOOL_NAME="$(echo "$INPUT" | jq -r '.tool_name // empty')"
FILE_PATH="$(echo "$INPUT" | jq -r '.tool_input.file_path // empty')"
CMD="$(echo "$INPUT" | jq -r '.tool_input.command // empty')"

# --- File-path-based tools (Read|Write|Edit|MultiEdit) -----------------------
if [[ -n "$FILE_PATH" ]]; then
  if echo "$FILE_PATH" | grep -qEi "$SECRET_RE"; then
    path_hit="$(echo "$FILE_PATH" | grep -oEi "$SECRET_RE" | head -n1)"
    {
      echo ""
      echo "==================== SECRET-FILE BLOCKED (PreToolUse hook) ===================="
      echo ""
      echo "The $TOOL_NAME tool targets a path that may contain secrets."
      echo ""
      echo "  Tool: $TOOL_NAME"
      echo "  Path: $FILE_PATH"
      echo "  Matched path token: $path_hit"
      echo ""
      echo "If you legitimately need a value from this file, ask the user to share the"
      echo "specific value out-of-band rather than reading or modifying the file."
      echo ""
      echo "If this is a false positive (filename happens to contain 'token' or 'key'"
      echo "but isn't a credential), rename the path."
      echo ""
      echo "================================================================================"
    } >&2
    exit 2
  fi
  exit 0
fi

# --- Bash command path -------------------------------------------------------
[[ -z "$CMD" ]] && exit 0

# Reader detection. Word-bounded so `nodemon` doesn't trip the `node` rule.
# Anchored at start-of-string OR after a shell separator/operator.
READER_RE='(^|[[:space:];|&(`])(cat|tac|less|more|bat|head|tail|nl|xxd|od|hexdump|strings|grep|egrep|fgrep|rg|ag|ack|awk|gawk|mawk|sed|cut|sort|uniq|tr|tee|dd|wc|column|jq|yq|tomlq|xmllint|python|python2|python3|node|deno|bun|ruby|perl|php|lua|gpg|openssl)([[:space:](]|$)'

# Shell input-redirection: `< path`, `<<<`, `$(<path)`. Excludes `<<` heredocs
# (writing) and `&<` / `<&` fd redirection.
REDIR_RE='(<[[:space:]]*[^&<(]|\$\([[:space:]]*<)'

# File-motion commands that can launder a secret to a neutral name without
# tripping reader detection. Word-bounded like READER_RE.
MOVER_RE='(^|[[:space:];|&(`])(cp|mv|rsync|scp|sftp|install|ln|link|tar|zip|gzip|bzip2|xz|7z|7za|cpio|pax|ditto)([[:space:](]|$)'

reader_hit=""
if echo "$CMD" | grep -qEi "$READER_RE"; then
  reader_hit="$(echo "$CMD" | grep -oEi "$READER_RE" | head -n1 | tr -d '[:space:];|&(`')"
fi
if [[ -z "$reader_hit" ]] && echo "$CMD" | grep -qE "$REDIR_RE"; then
  reader_hit="< (input redirection)"
fi

mover_hit=""
if [[ -z "$reader_hit" ]] && echo "$CMD" | grep -qEi "$MOVER_RE"; then
  mover_hit="$(echo "$CMD" | grep -oEi "$MOVER_RE" | head -n1 | tr -d '[:space:];|&(`')"
fi

[[ -z "$reader_hit" && -z "$mover_hit" ]] && exit 0

if ! echo "$CMD" | grep -qEi "$SECRET_RE"; then
  exit 0
fi

path_hit="$(echo "$CMD" | grep -oEi "$SECRET_RE" | head -n1)"

if [[ -n "$reader_hit" ]]; then
  banner="SECRET-READ BLOCKED (PreToolUse hook)"
  reason_label="Matched reader"
  reason_value="$reader_hit"
  guidance="appears to read a file that may contain secrets."
else
  banner="SECRET-MOVE BLOCKED (PreToolUse hook)"
  reason_label="Matched mover"
  reason_value="$mover_hit"
  guidance="appears to copy/move a file that may contain secrets — laundering a secret to a neutral name would bypass reader detection."
fi

{
  echo ""
  echo "==================== $banner ===================="
  echo ""
  echo "The command $guidance"
  echo ""
  echo "  $reason_label: $reason_value"
  echo "  Matched path token: $path_hit"
  echo "  Full command: $CMD"
  echo ""
  echo "If you legitimately need a value from this file, ask the user to share the"
  echo "specific value out-of-band rather than reading the file."
  echo ""
  echo "If this is a false positive (filename happens to contain 'token' or 'key'"
  echo "but isn't a credential), rephrase the command or rename the path."
  echo ""
  echo "================================================================================"
} >&2
exit 2
