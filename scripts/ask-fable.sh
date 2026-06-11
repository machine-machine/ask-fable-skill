#!/usr/bin/env bash
# ask-fable.sh — spawn a Claude Code (Fable 5) worker in herdr, ask it something,
# print the reply, and close the worker. Called by Hermes or directly.
#
# Usage:
#   ask-fable.sh "Your question or task here"
#   ask-fable.sh --file /path/to/prompt.md
#   ask-fable.sh --model claude-sonnet-4-6 "Quick question"
#   FABLE_TIMEOUT=600000 ask-fable.sh "Long research task..."
#
# Environment overrides:
#   FABLE_TIMEOUT   ms to wait for response    (default: 300000 = 5 min)
#   FABLE_LINES     scrollback lines to read   (default: 200)
#   FABLE_CWD       working dir for worker     (default: /tmp)
#   CLAUDE_BIN      full path to claude binary (default: auto-detected)

set -euo pipefail

TIMEOUT="${FABLE_TIMEOUT:-300000}"
LINES="${FABLE_LINES:-200}"
CWD="${FABLE_CWD:-/tmp}"
MODEL_FLAG=""

# ---------- args -------------------------------------------------------------
PROMPT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --file|-f)  PROMPT=$(cat "$2"); shift 2 ;;
    --model|-m) MODEL_FLAG="--model $2"; shift 2 ;;
    --timeout)  TIMEOUT="$2"; shift 2 ;;
    --lines)    LINES="$2"; shift 2 ;;
    --cwd)      CWD="$2"; shift 2 ;;
    -h|--help)
      sed -n '2,14p' "$0"
      exit 0 ;;
    --) shift; PROMPT="$*"; break ;;
    -*) echo "Unknown flag: $1" >&2; exit 1 ;;
    *)  PROMPT="$*"; break ;;
  esac
done

if [ -z "$PROMPT" ]; then
  echo "Usage: ask-fable.sh \"Your question\"  (or --file prompt.md)" >&2
  exit 1
fi

# ---------- resolve binary ---------------------------------------------------
if [ -n "${CLAUDE_BIN:-}" ]; then
  :
elif command -v claude >/dev/null 2>&1; then
  CLAUDE_BIN=$(command -v claude)
elif [ -x "/opt/homebrew/bin/claude" ]; then
  CLAUDE_BIN="/opt/homebrew/bin/claude"
else
  echo "ERROR: claude binary not found. Set CLAUDE_BIN or install Claude Code." >&2
  exit 1
fi

# ---------- safety: identify self -------------------------------------------
SELF=$(herdr agent list | jq -r '.result.agents[] | select(.focused==true) | .pane_id' 2>/dev/null || echo "")

# ---------- spawn worker -----------------------------------------------------
echo "→ spawning Fable 5 worker (cwd: $CWD)..." >&2
SPAWN=$(herdr agent start claude \
  --cwd "$CWD" \
  --no-focus \
  -- "$CLAUDE_BIN" --dangerously-skip-permissions $MODEL_FLAG 2>&1)

PANE=$(echo "$SPAWN" | jq -r '.result.pane_id' 2>/dev/null || echo "null")
if [ "$PANE" = "null" ] || [ -z "$PANE" ]; then
  echo "ERROR: failed to spawn worker:" >&2
  echo "$SPAWN" >&2
  exit 1
fi
[ "$PANE" = "$SELF" ] && { echo "ERROR: spawned pane equals SELF — aborting." >&2; exit 1; }
echo "  pane: $PANE" >&2

# ---------- wait for startup -------------------------------------------------
echo "→ waiting for Claude Code startup..." >&2
herdr agent wait "$PANE" --status idle --timeout 30000 >/dev/null 2>&1 || {
  echo "WARNING: startup idle timeout — checking screen..." >&2
  herdr pane read "$PANE" --source visible 2>&1 >&2 || true
}

# ---------- dispatch prompt --------------------------------------------------
echo "→ sending prompt (${#PROMPT} chars)..." >&2
herdr agent send "$PANE" "$PROMPT" >/dev/null 2>&1
herdr pane send-keys "$PANE" Enter >/dev/null 2>&1

# ---------- wait for response ------------------------------------------------
echo "→ waiting for response (timeout: ${TIMEOUT}ms)..." >&2
herdr agent wait "$PANE" --status working --timeout 10000 >/dev/null 2>&1 || true
herdr agent wait "$PANE" --status idle --timeout "$TIMEOUT" >/dev/null 2>&1 || {
  echo "WARNING: response timeout — reading whatever is visible..." >&2
}

# ---------- read and extract reply -------------------------------------------
RAW=$(herdr pane read "$PANE" --source recent --lines "$LINES" 2>&1)

# Extract the ⏺ reply block (Claude Code marks its output with ⏺)
REPLY=$(printf '%s\n' "$RAW" \
  | sed -n '/^⏺/,/^[✻⊕]/p' \
  | sed '$ { /^[✻⊕]/d }' \
  | sed 's/^⏺ //' \
  | sed 's/^  //')

# Fallback: if no ⏺ found, return the raw screen minus the chrome
if [ -z "$REPLY" ]; then
  REPLY=$(printf '%s\n' "$RAW" \
    | grep -v '^╭\|^│\|^╰\|^─\|^✻\|^⊕\|^❯\|^ ▎\|bypass permissions\|Fable 5 │\|←.*agents' \
    | sed '/^[[:space:]]*$/d' \
    | tail -n 50)
fi

# ---------- output -----------------------------------------------------------
printf '%s\n' "$REPLY"

# ---------- cleanup ----------------------------------------------------------
herdr pane close "$PANE" >/dev/null 2>&1
echo "→ worker $PANE closed." >&2

# Notify if herdr notification is available
herdr notification show "Fable answered" \
  --body "$(echo "$REPLY" | head -1 | cut -c1-80)" \
  --position top-right --sound done >/dev/null 2>&1 || true
