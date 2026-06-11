---
name: ask-fable
version: 1.1.0
description: Delegate hyper-complex tasks — specs, architecture, deep research, and big ideas — to an interactive Claude Code worker running Fable 5, spawned inside herdr. Trigger when the user says "ask fable", "send to fable", "let fable think about this", or asks you (Hermes) to get a second opinion or a deep spec from a more capable model.
---

# ask-fable Skill

**ask-fable** delegates a question or task to a fresh **Claude Code (Fable 5)** worker
spawned inside herdr, waits for the answer, surfaces it back to you (Hermes), and
closes the worker. The user never leaves Hermes — they ask you, you ask Fable.

Use this for:
- Deep specification work (architecture decisions, SDD specs, interface design)
- Hyper-complex reasoning that benefits from Fable's stronger capability
- A strong second opinion before committing to a plan
- Long research prompts that need nuanced, multi-step thinking

## Design constraints (read first)

1. **The worker MUST be an interactive Claude Code TUI session** — headless
   `claude -p` does not draw on the user's Max plan. Always spawn the full TUI
   via `herdr agent start`.
2. **Never scrape the TUI screen for the answer.** Use the **file protocol**:
   the prompt file instructs the worker to write its complete answer to an
   answer file and echo a sentinel line. The file is the deliverable —
   untruncated, unwrapped, no TUI chrome.
3. **Never stream long prompts into the TUI input.** Write the prompt to a file
   and dispatch a one-line pointer: `Read <file> and follow its instructions.`

## How to invoke

The whole workflow is implemented in [`../scripts/ask-fable.sh`](../scripts/ask-fable.sh)
(symlinked to `~/.local/bin/ask-fable` by the installer). **Run the script — do not
re-implement the flow inline.**

```bash
ask-fable "Design a rate-limiting architecture for a multi-tenant SaaS API"
ask-fable --file /path/to/long-prompt.md            # long prompts always via file
ask-fable --cwd /path/to/repo "Spec the auth module" # give the worker repo context
ask-fable --keep "Draft the spec for X"              # leave worker open for follow-ups
ask-fable --model claude-sonnet-4-6 "Quick question" # cheaper model for small asks
FABLE_TIMEOUT=1200000 ask-fable --file big.md        # 20 min for very deep work
```

Output: the complete answer on stdout. On stderr: the worker pane id, the Claude
**session UUID** (`claude --resume <uuid>` continues the conversation later), and
the saved answer-file path.

## What the script does (so you can supervise and debug)

1. **Identify self** — never send keys to or close your own pane.
2. **Write the prompt file** `/tmp/ask-fable-<id>.prompt.md` containing the task
   plus the output protocol (answer → `/tmp/ask-fable-<id>.answer.md`, then echo
   sentinel `FABLE_ANSWER_COMPLETE_<id>`).
3. **Spawn**: `herdr agent start claude --cwd <dir> --no-focus -- <full-path-to-claude> --dangerously-skip-permissions`
   — herdr requires the **full binary path as argv[0]**; flags alone fail with
   "No viable candidates found in PATH".
4. **Rename the pane** to `ask-fable` so the fleet view stays readable.
5. **Wait for startup idle**, auto-accepting the folder-trust prompt if the
   worker goes `blocked` on it. Any other blocked prompt is surfaced, never
   auto-approved.
6. **Dispatch** the one-line pointer, then `herdr wait output --match <sentinel>`.
7. **Read the answer file** (source of truth even if the sentinel scrolled away).
8. **Surface the session UUID**, close the worker (unless `--keep`), notify.

## Hermes usage pattern

1. **Re-state the question fully** — the worker has no conversation context.
   Expand terse user asks into a complete prompt: context, constraints, desired
   output format.
2. **Pass it via `--file`** for anything longer than a sentence or two.
3. **Relay the answer verbatim** (it's already clean markdown from the file).
4. "ask Fable" is **explicit authorization to spawn** — don't ask permission.
   Do confirm before acting on destructive recommendations Fable makes.
5. **Iterative spec work**: use `--keep`, then follow up directly:
   ```bash
   herdr agent send <pane> "Revise section 3: <feedback>. Update the same answer file, then echo the sentinel again."
   herdr pane send-keys <pane> Enter
   ```
   Or resume a closed worker's session: `claude --resume <uuid>`.

## Failure modes

| Situation | What to do |
|-----------|-----------|
| Spawn returns `pane_id: null` | Binary path wrong — `which claude`, set `CLAUDE_BIN` |
| Startup idle timeout | `herdr pane read <pane> --source visible` — likely auth or update prompt |
| Worker `blocked` mid-task | Script auto-accepts folder-trust only; everything else → read visible, surface to user |
| Sentinel seen but file empty | Worker disobeyed protocol; script waits 30s for the file, then leaves the pane open and dumps the screen |
| State looks wrong | `herdr agent explain <pane>` shows why herdr classified the state (hook vs heuristic) |
| Answer too short / cut off | It can't be — the file is written by the worker itself; if it looks partial, the worker stopped early: follow up via `--keep`/resume |

## Quick reference

| Goal | Command |
|------|---------|
| Ask | `ask-fable "question"` / `ask-fable --file prompt.md` |
| With repo context | `ask-fable --cwd /repo "…"` |
| Keep worker for follow-ups | `ask-fable --keep "…"` → then `herdr agent send <pane> "…"` + Enter |
| Resume later | `claude --resume <uuid>` (uuid printed on stderr) |
| Watch the worker live | `herdr agent read <pane> --source visible` |
| Diagnose state | `herdr agent explain <pane>` |
| Cheap model | `ask-fable --model claude-sonnet-4-6 "…"` |
