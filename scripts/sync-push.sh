#!/bin/bash
# Usage: sync-push.sh [--dry-run] <skill-name> <commit-message>
# Syncs a local ljg-* skill to a target ljg-skills repo and pushes.
# Auto-bumps patch version in marketplace.json and plugin.json.
#
# Optional env overrides:
#   REPO  - local ljg-skills checkout (default: "$HOME/.claude/ljg-skills-repo")
#   LOCAL - local skill source dir (default: "$HOME/.claude/skills/<skill-name>")

set -euo pipefail

DRY_RUN=0
if [ "${1:-}" = "--dry-run" ]; then
  DRY_RUN=1
  shift
fi

if [ "$#" -lt 2 ]; then
  echo "Usage: $0 [--dry-run] <skill-name> <commit-message>" >&2
  exit 2
fi

SKILL="$1"
MSG="$2"
REPO="${REPO:-$HOME/.claude/ljg-skills-repo}"
LOCAL="${LOCAL:-$HOME/.claude/skills/$SKILL}"
TARGET="$REPO/skills/$SKILL"

if [ ! -d "$LOCAL" ]; then
  echo "ERROR: $LOCAL does not exist" >&2
  exit 1
fi

if [ ! -d "$REPO/.git" ] && [ ! -f "$REPO/.git" ]; then
  echo "ERROR: $REPO is not a git repository" >&2
  exit 1
fi

cd "$REPO"
ORIGIN_URL=$(git remote get-url origin 2>/dev/null || echo "")
if [[ "$ORIGIN_URL" != *"ljg-skills"* ]]; then
  echo "ERROR: $REPO origin '$ORIGIN_URL' is not an ljg-skills repository" >&2
  exit 1
fi

if [ "$DRY_RUN" = "1" ]; then
  echo "[dry-run] target repo: $REPO (origin: $ORIGIN_URL)"
  echo "[dry-run] source: $LOCAL -> target: $TARGET"
  rsync -av --dry-run --delete --exclude='.git' "$LOCAL/" "$TARGET/"
  echo "[dry-run] would commit with message: $MSG"
  exit 0
fi

if [ -n "$(git status --porcelain)" ]; then
  echo "ERROR: working tree in $REPO is dirty; commit or stash first." >&2
  exit 1
fi

git pull --rebase --quiet
rsync -av --delete --exclude='.git' "$LOCAL/" "$TARGET/"

# Auto-bump patch version in plugin metadata
bump_version() {
  local file="$1"
  local current
  current=$(grep -m1 '"version"' "$file" | sed 's/.*"\([0-9]*\.[0-9]*\.[0-9]*\)".*/\1/')
  local major minor patch
  major=$(echo "$current" | cut -d. -f1)
  minor=$(echo "$current" | cut -d. -f2)
  patch=$(echo "$current" | cut -d. -f3)
  local new_version="$major.$minor.$((patch + 1))"
  sed -i '' "s/\"version\": \"$current\"/\"version\": \"$new_version\"/" "$file"
  echo "$new_version"
}

NEW_VER=$(bump_version ".claude-plugin/plugin.json")
bump_version ".claude-plugin/marketplace.json" > /dev/null

git add "skills/$SKILL" .claude-plugin/
git diff --cached --quiet && { echo "No changes to push."; exit 0; }
git commit -m "$MSG (v$NEW_VER)"
git push
echo "Pushed $SKILL at collection v$NEW_VER"
