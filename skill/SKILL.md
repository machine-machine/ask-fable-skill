---
name: ask-fable
version: 1.0.0
description: Delegate hyper-complex tasks — specs, architecture, deep research, and big ideas — to a Claude Code worker running Fable 5, spawned inside herdr. Trigger when the user says "ask fable", "send to fable", "let fable think about this", or asks you (Hermes) to get a second opinion or a deep spec from a more capable model.
---

# ask-fable Skill

**ask-fable** delegates a question or task to a fresh **Claude Code (Fable 5)** worker
spawned inside herdr, waits for the response, surfaces it back to you (Hermes), and
closes the worker. The user never has to leave Hermes — they ask you, you ask Fable.

Use this for:
- Deep specification work (architecture decisions, SDD specs, interface design)
- Hyper-complex reasoning that benefits from Fable's stronger capability
- Getting a strong second opinion before committing to a plan
- Long research prompts that need nuanced, multi-step thinking

---

## Prerequisites

- herdr server running: `herdr status`
- `claude` CLI on PATH at `/opt/homebrew/bin/claude` (or wherever `which claude` resolves)
- herdr `claude` integration installed: `herdr integration status` → `claude: current`

---

## Core workflow

### 1. Identify self (always first)

```bash
SELF=$(herdr agent list | jq -r '.result.agents[] | select(.focused==true) | .pane_id')
```

Never send keys or close `$SELF`.

### 2. Resolve the claude binary

```bash
CLAUDE_BIN=$(which claude 2>/dev/null || echo "/opt/homebrew/bin/claude")
```

herdr `agent start` requires the **full binary path** as `argv[0]`. The agent name
`claude` is the integration label only — the binary is resolved separately.

### 3. Spawn a Fable 5 worker

```bash
PANE=$(herdr agent start claude \
  --cwd /tmp \
  --no-focus \
  -- "$CLAUDE_BIN" --dangerously-skip-permissions \
  | jq -r '.result.pane_id')
```

`--no-focus` keeps your own pane active. `--dangerously-skip-permissions` lets the
worker act without approval prompts (safe for read-heavy tasks; audit the prompt if
the task is write-heavy).

### 4. Wait for startup (idle)

```bash
herdr agent wait "$PANE" --status idle --timeout 30000
```

Claude Code shows a splash screen on startup; `idle` means it's ready for input.

### 5. Dispatch the question

```bash
herdr agent send "$PANE" "$PROMPT"
herdr pane send-keys "$PANE" Enter
```

`agent send` types the text; `send-keys Enter` submits it. Do **not** combine them.

### 6. Wait for completion, capture response

```bash
herdr agent wait "$PANE" --status working --timeout 10000 2>/dev/null || true
herdr agent wait "$PANE" --status idle --timeout 300000   # 5 min ceiling

RESPONSE=$(herdr pane read "$PANE" --source recent --lines 200 \
  | jq -r '.result.read.text' 2>/dev/null \
  || herdr pane read "$PANE" --source recent --lines 200 2>&1)
```

The `⏺` line(s) in the output hold the model's reply. Parse with:
```bash
echo "$RESPONSE" | grep -A 100 '^⏺ ' | sed '/^✻/,$d'
```

### 7. Surface the response, close the worker

```bash
echo "$RESPONSE"            # surface to Hermes, which relays to the user
herdr pane close "$PANE"
```

---

## Full one-shot script

Copy-paste pattern for any `ask-fable` invocation:

```bash
#!/usr/bin/env bash
set -euo pipefail

PROMPT="${1:-Tell me something complex.}"
CLAUDE_BIN=$(which claude 2>/dev/null || echo "/opt/homebrew/bin/claude")
SELF=$(herdr agent list | jq -r '.result.agents[] | select(.focused==true) | .pane_id')

echo "→ spawning Fable 5 worker..."
SPAWN=$(herdr agent start claude --cwd /tmp --no-focus -- "$CLAUDE_BIN" --dangerously-skip-permissions 2>&1)
PANE=$(echo "$SPAWN" | jq -r '.result.pane_id')
[ "$PANE" = "null" ] || [ -z "$PANE" ] && { echo "SPAWN FAILED: $SPAWN" >&2; exit 1; }
echo "  worker: $PANE (self: $SELF)"

echo "→ waiting for startup idle..."
herdr agent wait "$PANE" --status idle --timeout 30000 >/dev/null

echo "→ dispatching prompt..."
herdr agent send "$PANE" "$PROMPT"
herdr pane send-keys "$PANE" Enter

echo "→ waiting for response..."
herdr agent wait "$PANE" --status working --timeout 10000 2>/dev/null || true
herdr agent wait "$PANE" --status idle --timeout 300000 >/dev/null

echo "→ reading response..."
RAW=$(herdr pane read "$PANE" --source recent --lines 200 2>&1)
REPLY=$(echo "$RAW" | grep -oP '(?<=⏺ ).*' | head -20 || echo "$RAW" | grep -A 50 '⏺' | sed '/^✻/,$d')

echo ""
echo "━━━ Fable 5 says ━━━"
echo "$REPLY"
echo "━━━━━━━━━━━━━━━━━━━━"

herdr pane close "$PANE"
echo "→ worker closed."
```

---

## Inline Hermes usage pattern

When Hermes receives a user request to "ask Fable" about something, the flow is:

1. **Re-state the question concretely.** Don't forward the raw user message verbatim
   if it's terse — expand it into a full prompt with context, constraints, and the
   desired output format. The worker has no prior conversation context.

2. **Prefix the prompt** with a brief framing so Fable understands the caller:
   ```
   You are a Fable 5 worker called from a Hermes session via herdr.
   The user (Hermes's principal) wants: <restated question>.
   Constraints: <any>.
   Desired output: <format — e.g. "a structured spec", "a bulleted list", "prose explanation">.
   ```

3. **Relay the response** back to the user verbatim (with the `━━━ Fable 5 says ━━━`
   framing stripped if you prefer prose).

4. **Do not ask the user for permission** to spawn — treat "ask Fable" as explicit
   authorization. Do confirm destructive follow-up actions that Fable recommends.

---

## Timeouts and failure modes

| Situation | Behaviour |
|-----------|-----------|
| `agent start` → `pane_id: null` | Binary not found; resolve `CLAUDE_BIN` manually |
| `agent wait idle` times out at startup | Claude Code may be prompting for auth; `pane read --source visible` to diagnose |
| `agent wait idle` times out after dispatch | Task too long; extend `--timeout`; or set `--model claude-sonnet-4-6` for faster turnaround on smaller tasks |
| Response is empty after idle | The TUI cleared the buffer; read `--source recent --lines 300` and filter for `⏺` |
| Worker goes `blocked` | `pane read --source visible` → surface prompt to user → `pane send-keys` to answer |

---

## Choosing the right model for the worker

The worker inherits whatever model Claude Code is configured for (`Fable 5` on this
machine). To override for lighter/faster tasks:

```bash
# Faster, cheaper — good for small specs or quick answers
herdr agent start claude --cwd /tmp --no-focus \
  -- "$CLAUDE_BIN" --dangerously-skip-permissions --model claude-sonnet-4-6

# Fable 5 (default on this machine — best for hyper-complex work)
herdr agent start claude --cwd /tmp --no-focus \
  -- "$CLAUDE_BIN" --dangerously-skip-permissions
```

---

## Quick reference

| Goal | Command / action |
|------|-----------------|
| Spawn Fable 5 worker | `herdr agent start claude --cwd /tmp --no-focus -- $(which claude) --dangerously-skip-permissions` |
| Wait for startup | `herdr agent wait $PANE --status idle --timeout 30000` |
| Send prompt | `herdr agent send $PANE "$PROMPT"` + `herdr pane send-keys $PANE Enter` |
| Wait for answer | `herdr agent wait $PANE --status idle --timeout 300000` |
| Read reply | `herdr pane read $PANE --source recent --lines 200` → grep for `⏺` |
| Diagnose blank | `herdr pane read $PANE --source visible` |
| Close worker | `herdr pane close $PANE` |
| Notify user | `herdr notification show "Fable answered" --body "..." --sound done` |
