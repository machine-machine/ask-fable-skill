#!/usr/bin/env bash
# ask-fable.sh — spawn an interactive Claude Code (Fable 5) worker in herdr,
# ask it something, capture the full answer via file protocol, close the worker.
#
# The worker is a REAL Claude Code TUI session (required for Max plan usage —
# headless `claude -p` does not draw on the plan). Robust capture comes from
# the file protocol: the worker WRITES its answer to a file; we never scrape
# the TUI screen for content.
#
# Usage:
#   ask-fable.sh "Your question or task here"
#   ask-fable.sh --file /path/to/prompt.md
#   ask-fable.sh --model claude-sonnet-4-6 "Quick question"
#   ask-fable.sh --keep "Iterative spec work"     # leave worker open for follow-ups
#   ask-fable.sh --cwd /path/to/repo "Spec this codebase's auth module"
#
# Environment overrides:
#   FABLE_TIMEOUT   ms to wait for the answer    (default: 600000 = 10 min)
#   FABLE_CWD       working dir for worker       (default: /tmp)
#   CLAUDE_BIN      full path to claude binary   (default: auto-detected)

set -euo pipefail

TIMEOUT="${FABLE_TIMEOUT:-600000}"
CWD="${FABLE_CWD:-/tmp}"
MODEL_ARGS=()
KEEP=0

# ---------- args -------------------------------------------------------------
PROMPT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --file|-f)  PROMPT=$(cat "$2"); shift 2 ;;
    --model|-m) MODEL_ARGS=(--model "$2"); shift 2 ;;
    --timeout)  TIMEOUT="$2"; shift 2 ;;
    --cwd)      CWD="$2"; shift 2 ;;
    --keep|-k)  KEEP=1; shift ;;
    -h|--help)  sed -n '2,20p' "$0"; exit 0 ;;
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
if [ -z "${CLAUDE_BIN:-}" ]; then
  CLAUDE_BIN=$(command -v claude || true)
  [ -z "$CLAUDE_BIN" ] && [ -x /opt/homebrew/bin/claude ] && CLAUDE_BIN=/opt/homebrew/bin/claude
fi
if [ -z "${CLAUDE_BIN:-}" ] || [ ! -x "$CLAUDE_BIN" ]; then
  echo "ERROR: claude binary not found. Set CLAUDE_BIN or install Claude Code." >&2
  exit 1
fi

# ---------- file protocol setup ----------------------------------------------
ASK_ID="$(date +%s)-$$"
PROMPT_FILE="/tmp/ask-fable-$ASK_ID.prompt.md"
ANSWER_FILE="/tmp/ask-fable-$ASK_ID.answer.md"
SENTINEL="FABLE_ANSWER_COMPLETE_$ASK_ID"

cat > "$PROMPT_FILE" <<EOF
You are a Fable 5 worker called from another agent session via herdr.

## Task
$PROMPT

## Output protocol (mandatory)
1. Write your COMPLETE answer to the file: $ANSWER_FILE
   (markdown; the full answer goes in the file, not the terminal)
2. After the file is fully written, output this exact line in the terminal:
   $SENTINEL
Do not print the answer itself to the terminal — the file is the deliverable.
EOF

# ---------- safety: identify self ---------------------------------------------
SELF=$(herdr agent list | jq -r '.result.agents[] | select(.focused==true) | .pane_id' 2>/dev/null || echo "")

# ---------- helper: handle blocked state ---------------------------------------
# Auto-accepts the folder-trust prompt; surfaces anything else and exits.
handle_blocked() {
  local pane="$1"
  local screen
  screen=$(herdr pane read "$pane" --source visible 2>&1 || true)
  if printf '%s' "$screen" | grep -qi "trust the files\|trust this folder\|Yes, proceed"; then
    echo "  → auto-accepting folder-trust prompt" >&2
    herdr pane send-keys "$pane" Enter >/dev/null 2>&1
    return 0
  fi
  echo "WORKER BLOCKED on an unrecognized prompt — surface this to the user:" >&2
  printf '%s\n' "$screen" >&2
  return 1
}

# Wait for idle; if the agent goes blocked along the way, try to unblock once.
wait_idle() {
  local pane="$1" timeout="$2" waited=0 chunk=15000 status
  while [ "$waited" -lt "$timeout" ]; do
    if herdr agent wait "$pane" --status idle --timeout "$chunk" >/dev/null 2>&1; then
      return 0
    fi
    waited=$((waited + chunk))
    status=$(herdr agent list 2>/dev/null \
      | jq -r --arg p "$pane" '.result.agents[] | select(.pane_id==$p) | .agent_status' || echo unknown)
    case "$status" in
      idle)    return 0 ;;
      blocked) handle_blocked "$pane" || return 1 ;;
      "" )     echo "ERROR: worker pane disappeared" >&2; return 1 ;;
    esac
  done
  return 1
}

# ---------- spawn worker -------------------------------------------------------
echo "→ spawning Fable 5 worker (TUI, cwd: $CWD)..." >&2
SPAWN=$(herdr agent start claude --cwd "$CWD" --no-focus \
  -- "$CLAUDE_BIN" --dangerously-skip-permissions ${MODEL_ARGS[@]+"${MODEL_ARGS[@]}"} 2>&1)
PANE=$(printf '%s' "$SPAWN" | jq -r '.result.agent.pane_id // .result.pane_id // empty' 2>/dev/null || true)
if [ -z "$PANE" ] || [ "$PANE" = "null" ]; then
  echo "ERROR: failed to spawn worker:" >&2
  printf '%s\n' "$SPAWN" >&2
  exit 1
fi
[ "$PANE" = "$SELF" ] && { echo "ERROR: spawned pane equals SELF — aborting." >&2; exit 1; }
herdr pane rename "$PANE" "ask-fable" >/dev/null 2>&1 || true
echo "  worker: $PANE" >&2

cleanup() {
  if [ "$KEEP" -eq 0 ]; then
    herdr pane close "$PANE" >/dev/null 2>&1 || true
    rm -f "$PROMPT_FILE"
  fi
}
trap cleanup EXIT

# ---------- wait for startup ----------------------------------------------------
echo "→ waiting for Claude Code startup..." >&2
wait_idle "$PANE" 45000 || { echo "ERROR: worker never reached idle after startup." >&2; exit 1; }

# ---------- dispatch (short pointer line — never stream long text into a TUI) ----
echo "→ dispatching (prompt: ${#PROMPT} chars via $PROMPT_FILE)..." >&2
herdr agent send "$PANE" "Read $PROMPT_FILE and follow its instructions exactly." >/dev/null
herdr pane send-keys "$PANE" Enter >/dev/null

# ---------- wait for the sentinel, then the answer file ---------------------------
echo "→ waiting for answer (timeout: ${TIMEOUT}ms)..." >&2
if ! herdr wait output "$PANE" --match "$SENTINEL" --source recent --timeout "$TIMEOUT" >/dev/null 2>&1; then
  # Sentinel not seen — maybe the worker blocked, or finished without echoing it.
  STATUS=$(herdr agent list | jq -r --arg p "$PANE" \
    '.result.agents[] | select(.pane_id==$p) | .agent_status' 2>/dev/null || echo unknown)
  if [ "$STATUS" = "blocked" ]; then
    handle_blocked "$PANE" && herdr wait output "$PANE" --match "$SENTINEL" --source recent --timeout "$TIMEOUT" >/dev/null 2>&1 || true
  fi
fi

# The file is the source of truth regardless of sentinel visibility.
DEADLINE=$(( $(date +%s) + 30 ))
while [ ! -s "$ANSWER_FILE" ] && [ "$(date +%s)" -lt "$DEADLINE" ]; do sleep 1; done

if [ ! -s "$ANSWER_FILE" ]; then
  echo "ERROR: no answer file produced ($ANSWER_FILE). Worker screen:" >&2
  herdr pane read "$PANE" --source visible 2>&1 >&2 || true
  KEEP=1  # leave the pane open for diagnosis
  exit 1
fi

# ---------- output ----------------------------------------------------------------
cat "$ANSWER_FILE"

# ---------- session handle for follow-ups ------------------------------------------
SESSION=$(herdr agent list | jq -r --arg p "$PANE" \
  '.result.agents[] | select(.pane_id==$p) | .agent_session.value // empty' 2>/dev/null || true)
{
  echo ""
  [ -n "$SESSION" ] && echo "→ session: $SESSION  (resume later: claude --resume $SESSION)"
  if [ "$KEEP" -eq 1 ]; then
    echo "→ worker kept open: pane $PANE (follow up: herdr agent send $PANE \"...\" && herdr pane send-keys $PANE Enter)"
  else
    echo "→ worker closed. answer saved at: $ANSWER_FILE"
  fi
} >&2

herdr notification show "Fable answered" \
  --body "$(head -c 80 "$ANSWER_FILE")" --position top-right --sound done >/dev/null 2>&1 || true
