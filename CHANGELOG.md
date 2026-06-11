# Changelog

All notable changes follow [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and [Semantic Versioning](https://semver.org/).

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

[1.0.0]: #100---2026-06-11
