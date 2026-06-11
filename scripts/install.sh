#!/usr/bin/env bash
# install.sh — install the ask-fable skill for Hermes and/or Claude Code.
#
# Usage:
#   ./scripts/install.sh                 # install for all detected agents
#   ./scripts/install.sh --hermes        # ~/.hermes/skills/ask-fable
#   ./scripts/install.sh --claude        # ~/.claude/skills/ask-fable
#   ./scripts/install.sh --bin           # symlink ask-fable.sh to ~/.local/bin/ask-fable
#   ./scripts/install.sh --uninstall

set -euo pipefail

SKILL_NAME="ask-fable"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SKILL_SRC="$SCRIPT_DIR/../skill"

install_hermes=0
install_claude=0
install_bin=0
uninstall=0
for arg in "$@"; do
  case "$arg" in
    --hermes)    install_hermes=1 ;;
    --claude)    install_claude=1 ;;
    --bin)       install_bin=1 ;;
    --uninstall) uninstall=1 ;;
    -h|--help)   sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "Unknown arg: $arg" >&2; exit 1 ;;
  esac
done

if [ "$install_hermes" -eq 0 ] && [ "$install_claude" -eq 0 ] && [ "$install_bin" -eq 0 ]; then
  install_hermes=1; install_claude=1; install_bin=1
fi

install_skill() {
  local dir="$1" label="$2"
  mkdir -p "$dir"
  local link="$dir/$SKILL_NAME"
  if [ "$uninstall" -eq 1 ]; then
    [ -L "$link" ] && rm "$link" && echo "[$label] removed $link" || echo "[$label] nothing to remove"
    return
  fi
  [ -L "$link" ] || [ -e "$link" ] && rm -rf "$link"
  ln -s "$SKILL_SRC" "$link"
  echo "[$label] linked $link → $SKILL_SRC"
}

[ "$install_hermes" -eq 1 ] && install_skill "$HOME/.hermes/skills"  "hermes"
[ "$install_claude" -eq 1 ] && install_skill "$HOME/.claude/skills"  "claude"

if [ "$install_bin" -eq 1 ]; then
  BIN="$HOME/.local/bin/ask-fable"
  SRC="$SCRIPT_DIR/ask-fable.sh"
  chmod +x "$SRC"
  if [ "$uninstall" -eq 1 ]; then
    [ -L "$BIN" ] && rm "$BIN" && echo "[bin] removed $BIN" || echo "[bin] nothing to remove"
  else
    mkdir -p "$HOME/.local/bin"
    [ -L "$BIN" ] || [ -e "$BIN" ] && rm -f "$BIN"
    ln -s "$SRC" "$BIN"
    echo "[bin] linked $BIN → $SRC"
  fi
fi

[ "$uninstall" -eq 1 ] && echo "Uninstall complete." || echo "Install complete. Restart your agent session to load the skill."
