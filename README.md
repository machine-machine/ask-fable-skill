# ask-fable

A Hermes (and Claude Code) skill that delegates hyper-complex tasks — specs,
architecture decisions, deep research, big ideas — to a **Claude Code (Fable 5)**
worker spawned inside **herdr**. The user talks to Hermes; Hermes asks Fable.

## Why

Hermes is fast and conversational. Fable 5 is Anthropic's most capable generally
available model. For work that benefits from deeper reasoning — writing a
production-grade spec, reasoning about a hard architectural trade-off, doing a
comprehensive research synthesis — routing through Fable gives better output without
the user leaving their Hermes session.

## What it does

1. Accepts a question or task from Hermes (or directly via CLI).
2. Spawns a fresh `claude --dangerously-skip-permissions` worker inside herdr
   (confirmed working on this machine via dry run 2026-06-11: Fable 5, Claude Max).
3. Sends the prompt, waits for idle, reads the `⏺` reply block from scrollback.
4. Surfaces the response back and closes the worker.

## Trigger phrases

> "ask fable to…", "send this to fable", "let fable think about this",
> "get a fable spec for…", "fable, what do you think about…"

When Hermes hears these, it loads the skill and runs the workflow.

## Install

```bash
./scripts/install.sh                 # hermes + claude + ~/.local/bin/ask-fable
./scripts/install.sh --hermes        # hermes only
./scripts/install.sh --claude        # claude only
./scripts/install.sh --bin           # CLI only
./scripts/install.sh --uninstall
```

## Direct CLI usage

```bash
# Ask a question
ask-fable "Design a rate-limiting architecture for a multi-tenant SaaS API"

# From a file (good for long specs)
ask-fable --file my-problem.md

# Use Sonnet instead for quick/cheap tasks
ask-fable --model claude-sonnet-4-6 "What's the right data structure for X?"

# Override timeout for long research (ms)
FABLE_TIMEOUT=600000 ask-fable --file big-research-prompt.md
```

## How Hermes should use this

1. **Re-state the question fully** — the Fable worker has no prior conversation context.
2. **Prefix the prompt** with a Hermes-caller framing:
   ```
   You are a Fable 5 worker called from a Hermes session via herdr.
   The user wants: <restated question>.
   Output: <format — structured spec / prose / list / etc.>
   ```
3. **Relay verbatim** or lightly edit to remove the `━━━` framing.
4. "ask Fable" is **explicit authorization** to spawn — no confirmation needed.

## Repository layout

```
ask-fable-skill/
├── README.md
├── CHANGELOG.md
├── LICENSE
├── skill/
│   └── SKILL.md          ← loaded by Hermes / Claude Code
└── scripts/
    ├── ask-fable.sh      ← one-shot CLI wrapper (symlinked to ~/.local/bin/)
    ├── install.sh        ← skill + bin installer
    └── lint.sh           ← frontmatter + file checks
```

## Versioning

Semver. MAJOR = breaking workflow change, MINOR = new pattern/option added,
PATCH = fix / clarification.

## License

MIT
