# Changelog

All notable changes follow [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and [Semantic Versioning](https://semver.org/).

## [1.1.0] - 2026-06-11

Self-review pass after the v1.0.0 dry run. The worker stays an interactive
Claude Code TUI (mandatory: only interactive sessions draw on the Max plan),
but answer capture is rebuilt on a file protocol instead of screen scraping.

### Changed
- **File protocol replaces TUI scraping.** The prompt file now instructs the
  worker to write its complete answer to `/tmp/ask-fable-<id>.answer.md` and
  echo a unique sentinel; the script waits on `herdr wait output --match` and
  reads the file. Untruncated, unwrapped, chrome-free answers of any length.
- **Long prompts go via file** — dispatch is a one-line pointer
  ("Read <file> and follow its instructions"), never streamed into the TUI input.
- SKILL.md no longer duplicates the script inline (it had drifted and carried a
  macOS-incompatible `grep -oP`); it now teaches the pattern and points at
  `scripts/ask-fable.sh` as the single source of truth.

### Added
- `--keep` flag — leave the worker open for iterative follow-ups.
- Session UUID surfaced on stderr (`claude --resume <uuid>` continues later).
- Blocked-state handling: auto-accepts the folder-trust prompt only; any other
  approval prompt is surfaced verbatim, never auto-approved.
- `herdr pane rename <pane> ask-fable` so the fleet view stays readable.
- `--cwd` documented as the way to give the worker repo context.
- Failure-modes table includes `herdr agent explain` for state misdetection.

### Removed
- The chrome-strip fallback grep (silent-garbage risk; the file protocol makes
  it dead code — missing answers now fail loudly with the screen dumped).
- `--lines`/`FABLE_LINES` scrollback knob (obsolete with the file protocol).

### Fixed
- `grep -oP` (GNU-only) removed — previous extraction silently failed on macOS.
- Spawn parse handles the actual `agent start` result shape
  (`.result.agent.pane_id`).
- Worker pane is left open on failure for diagnosis instead of being closed.

## [1.0.0] - 2026-06-11

### Added
- **skill/SKILL.md** — full Hermes skill: spawn pattern, wait/read/close workflow,
  inline one-shot script, Hermes usage pattern, timeout/failure mode table,
  model-override guidance, quick reference table.
- **scripts/ask-fable.sh** — production CLI wrapper with `--file`, `--model`,
  `--timeout`, `--cwd`, `--lines` flags and `⏺` reply extraction + chrome-strip
  fallback.
- **scripts/install.sh** — idempotent installer for hermes, claude, and
  `~/.local/bin/ask-fable`.
- **scripts/lint.sh** — frontmatter, semver, executable bit, and required file checks.

### Notes
- Dry-run validated 2026-06-11: `herdr agent start claude … -- /opt/homebrew/bin/claude
  --dangerously-skip-permissions` spawns successfully; Fable 5 responds as expected;
  `pane read --source recent --lines 120` captures the reply; `pane close` cleans up.
- Confirmed: herdr requires the **full binary path** as `argv[0]` after `--`, not
  flags. The `claude` agent name is an integration label only.

[1.1.0]: #110---2026-06-11
[1.0.0]: #100---2026-06-11
