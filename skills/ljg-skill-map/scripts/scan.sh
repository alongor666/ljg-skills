#!/usr/bin/env bash
# Scan installed skills, extract frontmatter metadata
# Output: JSON array
#
# Optional env override:
#   SKILLS_DIR - directory containing skill subdirectories (default: "$HOME/.claude/skills")

set -euo pipefail

SKILLS_DIR="${SKILLS_DIR:-${HOME}/.claude/skills}"

# Ensure UTF-8 character-safe truncation even when invoked under LC_ALL=C
truncate_chars() {
  local text="$1"
  local limit="${2:-80}"
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import sys; s = sys.argv[1]; n = int(sys.argv[2]); print(s[:n], end="")' "$text" "$limit"
  else
    LC_ALL="${LC_ALL_UTF8:-en_US.UTF-8}" awk -v n="$limit" '{ print substr($0, 1, n) }' <<< "$text" | tr -d '\n'
  fi
}

first=1
echo "["

for skill_dir in "$SKILLS_DIR"/*/; do
  skill_file="$skill_dir/SKILL.md"
  [ -f "$skill_file" ] || continue
  dir_name=$(basename "$skill_dir")

  # Strip \r then extract frontmatter
  clean=$(tr -d '\r' < "$skill_file")
  frontmatter=$(printf '%s\n' "$clean" | sed -n '/^---$/,/^---$/p' | sed '1d;$d')
  [ -z "$frontmatter" ] && continue

  name=$(printf '%s\n' "$frontmatter" | grep -m1 '^name:' | sed 's/^name:[[:space:]]*//' | tr -d '"' || true)
  version=$(printf '%s\n' "$frontmatter" | grep -m1 '^version:' | sed 's/^version:[[:space:]]*//' | tr -d '"' || true)
  invocable=$(printf '%s\n' "$frontmatter" | grep -m1 '^user_invocable:' | sed 's/^user_invocable:[[:space:]]*//' | tr -d '"' || true)

  # Extract description
  desc_line=$(printf '%s\n' "$frontmatter" | grep -m1 '^description:' || true)
  desc_value=$(printf '%s\n' "$desc_line" | sed 's/^description:[[:space:]]*//')

  if [[ "$desc_value" == '>'* ]] || [[ "$desc_value" == '|'* ]]; then
    desc=$(printf '%s\n' "$frontmatter" | sed -n '/^description:/,/^[a-z_]*:/{ /^description:/d; /^[a-z_]*:/d; p; }' | sed 's/^[[:space:]]*//' | tr -d '"' | tr '\n' ' ' | sed 's/[[:space:]]*$//')
  else
    desc=$(printf '%s\n' "$desc_value" | tr -d '"')
  fi

  # Truncate: first sentence, max 80 characters (UTF-8 safe)
  first_sentence=$(printf '%s' "$desc" | sed 's/\. .*//' | sed 's/。.*//')
  short=$(truncate_chars "$first_sentence" 80)

  : "${name:=$dir_name}"
  : "${version:=-}"
  case "$invocable" in
    true|false) ;;
    *) invocable="false" ;;
  esac

  if (( first )); then first=0; else echo ","; fi
  short_esc=$(printf '%s' "$short" | sed 's/\\/\\\\/g; s/"/\\"/g')
  printf '  {"name":"%s","version":"%s","invocable":%s,"desc":"%s"}' \
    "$name" "$version" "$invocable" "$short_esc"
done

echo ""
echo "]"
