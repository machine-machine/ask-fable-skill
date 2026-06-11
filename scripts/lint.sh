#!/usr/bin/env bash
# lint.sh — sanity checks for the ask-fable skill repo.
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"
err() { echo "LINT FAIL: $*" >&2; exit 1; }
ok()  { echo "ok: $*"; }

[ -f skill/SKILL.md ] || err "skill/SKILL.md missing"
head -1 skill/SKILL.md | grep -q '^---$' || err "SKILL.md must start with YAML frontmatter"
ok "SKILL.md exists with frontmatter"
for key in name description; do
  grep -q "^${key}:" skill/SKILL.md || err "frontmatter missing: $key"
done
ok "frontmatter has name + description"
NAME=$(awk '/^---$/{c++; next} c==1 && /^name:/{print $2}' skill/SKILL.md | tr -d '"'"'")
[ "$NAME" = "ask-fable" ] || err "name is '$NAME', expected 'ask-fable'"
ok "frontmatter name == ask-fable"
if grep -q '^version:' skill/SKILL.md; then
  VER=$(awk '/^---$/{c++; next} c==1 && /^version:/{print $2}' skill/SKILL.md | tr -d '"'"'")
  echo "$VER" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$' || err "version '$VER' not semver"
  ok "version: $VER"
  if [ -f CHANGELOG.md ]; then
    LATEST=$(grep -E '^## \[[0-9]+\.[0-9]+\.[0-9]+\]' CHANGELOG.md | head -1 | sed -E 's/^## \[([^]]+)\].*/\1/')
    [ -n "$LATEST" ] && [ "$LATEST" != "$VER" ] && err "CHANGELOG [$LATEST] vs skill [$VER]"
    [ -n "$LATEST" ] && ok "CHANGELOG version matches"
  fi
fi
[ -x scripts/ask-fable.sh ] || err "scripts/ask-fable.sh not executable"
ok "ask-fable.sh is executable"
for f in README.md CHANGELOG.md LICENSE; do
  [ -f "$f" ] || err "$f missing"
done
ok "README, CHANGELOG, LICENSE present"
echo; echo "All lint checks passed."
