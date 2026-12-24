#!/usr/bin/env bash
# Isolated verification suite for ljg-skills instructions and helper scripts.
# Runs entirely on repository files and temporary synthetic fixtures; never
# modifies ~/.claude/skills, ~/.codex/skills, or any remote repository.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ljg-skills-verify.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

pass() { printf '[PASS] %s\n' "$1"; PASS=$((PASS + 1)); }
fail() { printf '[FAIL] %s\n' "$1" >&2; FAIL=$((FAIL + 1)); }

echo "=== ljg-skills isolated verification ==="
echo "Repo: $REPO_ROOT"

# 1. Shell & JS syntax checks
for sh_file in \
  "$REPO_ROOT/scripts/install.sh" \
  "$REPO_ROOT/scripts/sync-push.sh" \
  "$REPO_ROOT/scripts/verify-repo.sh" \
  "$REPO_ROOT/skills/ljg-push/Tools/Push.sh" \
  "$REPO_ROOT/skills/ljg-skill-map/scripts/scan.sh"; do
  if bash -n "$sh_file"; then
    pass "bash -n ${sh_file#"$REPO_ROOT/"}"
  else
    fail "bash -n ${sh_file#"$REPO_ROOT/"}"
  fi
done

if command -v node >/dev/null 2>&1; then
  if node --check "$REPO_ROOT/skills/ljg-card/assets/capture.js"; then
    pass "node --check skills/ljg-card/assets/capture.js"
  else
    fail "node --check skills/ljg-card/assets/capture.js"
  fi
fi

# 2. CLAUDE.md referenced paths exist
for rel in \
  ".claude-plugin/plugin.json" \
  ".claude-plugin/marketplace.json" \
  "scripts/install.sh" \
  "scripts/sync-push.sh" \
  "scripts/verify-repo.sh" \
  "skills/ljg-skill-map/scripts/scan.sh" \
  "skills/ljg-push/Tools/Push.sh" \
  "README.md" \
  "skills"; do
  if [ -e "$REPO_ROOT/$rel" ]; then
    pass "CLAUDE.md referenced path exists: $rel"
  else
    fail "CLAUDE.md referenced path missing: $rel"
  fi
done

# 3. Skill frontmatter & README coverage
EXPECTED_SKILLS=0
for skill_dir in "$REPO_ROOT"/skills/ljg-*; do
  [ -d "$skill_dir" ] || continue
  EXPECTED_SKILLS=$((EXPECTED_SKILLS + 1))
  dir_name="$(basename "$skill_dir")"
  skill_md="$skill_dir/SKILL.md"
  if [ ! -f "$skill_md" ]; then
    fail "Missing SKILL.md in skills/$dir_name"
    continue
  fi
  clean_fm=$(tr -d '\r' < "$skill_md" | sed -n '/^---$/,/^---$/p' | sed '1d;$d')
  fm_name=$(printf '%s\n' "$clean_fm" | grep -m1 '^name:' | sed 's/^name:[[:space:]]*//' | tr -d '"' || true)
  if [ "$fm_name" != "$dir_name" ]; then
    fail "Frontmatter name mismatch in skills/$dir_name (got '$fm_name')"
  fi
  if ! printf '%s\n' "$clean_fm" | grep -q '^description:'; then
    fail "Missing description in skills/$dir_name/SKILL.md"
  fi
  if ! grep -q "$dir_name" "$REPO_ROOT/README.md"; then
    fail "README.md missing skill: $dir_name"
  fi
done
pass "Frontmatter and README coverage checked across $EXPECTED_SKILLS skills"

# 4. Regression guards: no removed runtime traps or stale contradictions
check_absent() {
  local label="$1"
  local pattern="$2"
  shift 2
  if grep -rnE "$pattern" "$@" >/dev/null 2>&1; then
    fail "Forbidden pattern still present ($label): $pattern"
    grep -rnE "$pattern" "$@" >&2 || true
  else
    pass "Absent guard passed: $label"
  fi
}

check_absent "localhost:31337 daemon call" 'localhost:31337' "$REPO_ROOT/CLAUDE.md" "$REPO_ROOT/skills"
check_absent "foreign PAI NATIVE/Algorithm jargon" '强制 NATIVE 模式|Algorithm 七步|OBSERVE/THINK/PLAN' "$REPO_ROOT/CLAUDE.md" "$REPO_ROOT/skills"
check_absent "hardcoded 12-agent concurrency" '12 个 Agent 并行' "$REPO_ROOT/skills"
check_absent "destructive git reset --hard in Push.sh" 'git reset --hard' "$REPO_ROOT/skills/ljg-push/Tools/Push.sh"
check_absent "stale skill identifiers & qa contradiction" 'ljg-explain-words|# ljg-paper-connects|# ljg-travel-flow|写 A 三段' "$REPO_ROOT/skills"

# 5. Isolated scan.sh tests (UTF-8 locale, LC_ALL=C, and empty dir)
for mode in default C; do
  if [ "$mode" = "C" ]; then
    out=$(LC_ALL=C SKILLS_DIR="$REPO_ROOT/skills" bash "$REPO_ROOT/skills/ljg-skill-map/scripts/scan.sh")
  else
    out=$(SKILLS_DIR="$REPO_ROOT/skills" bash "$REPO_ROOT/skills/ljg-skill-map/scripts/scan.sh")
  fi
  if python3 -c '
import json, sys
data = json.loads(sys.stdin.read())
expected = int(sys.argv[1])
assert isinstance(data, list) and len(data) == expected, f"expected {expected}, got {len(data)}"
for item in data:
    assert item["name"].startswith("ljg-"), item
    assert isinstance(item["invocable"], bool), item
    assert isinstance(item["desc"], str) and len(item["desc"]) > 0, item
' "$EXPECTED_SKILLS" <<< "$out"; then
    pass "scan.sh isolated JSON & UTF-8 valid (locale=$mode, count=$EXPECTED_SKILLS)"
  else
    fail "scan.sh isolated JSON failed (locale=$mode)"
  fi
done

empty_out=$(SKILLS_DIR="$TMP_DIR/nonexistent-skills" bash "$REPO_ROOT/skills/ljg-skill-map/scripts/scan.sh")
if python3 -c 'import json, sys; assert json.loads(sys.stdin.read()) == []' <<< "$empty_out"; then
  pass "scan.sh empty/missing SKILLS_DIR returns valid []"
else
  fail "scan.sh empty/missing SKILLS_DIR failed"
fi

# 6. Isolated synthetic git repo tests for Push.sh & sync-push.sh
BARE_REMOTE="$TMP_DIR/alongor666-ljg-skills.git"
WORK_REPO="$TMP_DIR/work-ljg-skills"
SYNTH_LOCAL="$TMP_DIR/local-skills"

git init --bare --quiet "$BARE_REMOTE"
git -C "$BARE_REMOTE" symbolic-ref HEAD refs/heads/master
git clone --quiet "$BARE_REMOTE" "$WORK_REPO" 2>/dev/null
(
  cd "$WORK_REPO"
  git config user.name "Synthetic Tester"
  git config user.email "synthetic@example.invalid"
  git checkout -B master --quiet
  mkdir -p .claude-plugin skills/ljg-demo
  printf '{"name":"ljg-skills","version":"1.0.0"}\n' > .claude-plugin/plugin.json
  printf '{"name":"ljg-skills","version":"1.0.0"}\n' > .claude-plugin/marketplace.json
  printf '# README\n- ljg-demo\n' > README.md
  printf -- '---\nname: ljg-demo\ndescription: demo\n---\nOrg-mode original\n' > skills/ljg-demo/SKILL.md
  git add .
  git commit -m "init master" --quiet
  git push -u origin master --quiet

  git checkout -b md --quiet
  printf -- '---\nname: ljg-demo\ndescription: demo\n---\nMarkdown original\n' > skills/ljg-demo/SKILL.md
  git add .
  git commit -m "init md" --quiet
  git push -u origin md --quiet
  git checkout master --quiet
)

mkdir -p "$SYNTH_LOCAL/ljg-demo"
printf -- '---\nname: ljg-demo\ndescription: demo\n---\nOrg-mode updated\n' > "$SYNTH_LOCAL/ljg-demo/SKILL.md"

# 6a. Push.sh --dry-run detects change without modifying commits or branch
before_head=$(git -C "$WORK_REPO" rev-parse HEAD)
before_branch=$(git -C "$WORK_REPO" symbolic-ref --short HEAD)
dry_out=$(SKILLS_REPO="$WORK_REPO" SKILLS_LOCAL="$SYNTH_LOCAL" bash "$REPO_ROOT/skills/ljg-push/Tools/Push.sh" --dry-run 2>&1)
after_head=$(git -C "$WORK_REPO" rev-parse HEAD)
after_branch=$(git -C "$WORK_REPO" symbolic-ref --short HEAD)
if [ "$before_head" = "$after_head" ] && [ "$before_branch" = "$after_branch" ] && printf '%s' "$dry_out" | grep -q 'would sync ljg-demo'; then
  pass "Push.sh --dry-run detects changed skill without mutating repo/branch"
else
  fail "Push.sh --dry-run failed: $dry_out"
fi

# 6b. Push.sh blocks missing README entry on non-dry-run
mkdir -p "$SYNTH_LOCAL/ljg-unlisted"
printf -- '---\nname: ljg-unlisted\ndescription: unlisted\n---\n' > "$SYNTH_LOCAL/ljg-unlisted/SKILL.md"
if SKILLS_REPO="$WORK_REPO" SKILLS_LOCAL="$SYNTH_LOCAL" bash "$REPO_ROOT/skills/ljg-push/Tools/Push.sh" >/dev/null 2>&1; then
  fail "Push.sh should have blocked unlisted skill missing from README"
else
  pass "Push.sh blocks push when local skill is missing from README"
fi
rm -rf "$SYNTH_LOCAL/ljg-unlisted"

# 6c. Push.sh fails cleanly when SKILLS_REPO missing and REPO_URL unset (never clones upstream)
if SKILLS_REPO="$TMP_DIR/missing-repo" SKILLS_LOCAL="$SYNTH_LOCAL" REPO_URL="" bash "$REPO_ROOT/skills/ljg-push/Tools/Push.sh" --dry-run >/dev/null 2>&1; then
  fail "Push.sh should fail when SKILLS_REPO is missing and REPO_URL is unset"
else
  pass "Push.sh refuses to auto-clone when REPO_URL is unset"
fi

# 6d. Push.sh rejects non-ljg-skills origin
OTHER_REPO="$TMP_DIR/other-repo"
git init --quiet "$OTHER_REPO"
git -C "$OTHER_REPO" remote add origin "https://example.invalid/someone/unrelated.git"
if SKILLS_REPO="$OTHER_REPO" SKILLS_LOCAL="$SYNTH_LOCAL" bash "$REPO_ROOT/skills/ljg-push/Tools/Push.sh" --dry-run >/dev/null 2>&1; then
  fail "Push.sh should reject non-ljg-skills origin"
else
  pass "Push.sh rejects non-ljg-skills repository origin"
fi

# 6e. Push.sh preserves local unpushed commit on rebase conflict (no git reset --hard)
OTHER_CLONE="$TMP_DIR/other-clone"
git clone --quiet "$BARE_REMOTE" "$OTHER_CLONE"
(
  cd "$OTHER_CLONE"
  git config user.name "Other Tester"
  git config user.email "other@example.invalid"
  git checkout master --quiet
  printf 'remote conflict line\n' >> README.md
  git add README.md
  git commit -m "remote edit" --quiet
  git push origin master --quiet
)
(
  cd "$WORK_REPO"
  git checkout master --quiet
  printf 'local unpushed line\n' >> README.md
  git add README.md
  git commit -m "local unpushed edit" --quiet
)
local_sha=$(git -C "$WORK_REPO" rev-parse HEAD)
if SKILLS_REPO="$WORK_REPO" SKILLS_LOCAL="$SYNTH_LOCAL" bash "$REPO_ROOT/skills/ljg-push/Tools/Push.sh" >/dev/null 2>&1; then
  fail "Push.sh should fail on rebase conflict"
else
  after_conflict_sha=$(git -C "$WORK_REPO" rev-parse HEAD)
  if [ "$local_sha" = "$after_conflict_sha" ] && grep -q 'local unpushed line' "$WORK_REPO/README.md"; then
    pass "Push.sh aborts rebase conflict and preserves local unpushed commit"
  else
    fail "Push.sh lost local commit on rebase conflict"
  fi
fi

# 6f. sync-push.sh --dry-run positive & negative checks
sync_out=$(REPO="$WORK_REPO" LOCAL="$SYNTH_LOCAL/ljg-demo" bash "$REPO_ROOT/scripts/sync-push.sh" --dry-run ljg-demo "test msg" 2>&1)
if printf '%s' "$sync_out" | grep -q '\[dry-run\] target repo:' && [ "$(git -C "$WORK_REPO" rev-parse HEAD)" = "$local_sha" ]; then
  pass "sync-push.sh --dry-run previews sync without mutating repo"
else
  fail "sync-push.sh --dry-run failed: $sync_out"
fi

if REPO="$OTHER_REPO" LOCAL="$SYNTH_LOCAL/ljg-demo" bash "$REPO_ROOT/scripts/sync-push.sh" --dry-run ljg-demo "test msg" >/dev/null 2>&1; then
  fail "sync-push.sh should reject non-ljg-skills origin"
else
  pass "sync-push.sh rejects non-ljg-skills origin"
fi

if REPO="$WORK_REPO" LOCAL="$TMP_DIR/no-such-skill" bash "$REPO_ROOT/scripts/sync-push.sh" --dry-run ljg-missing "test msg" >/dev/null 2>&1; then
  fail "sync-push.sh should reject missing local skill"
else
  pass "sync-push.sh rejects missing local skill"
fi

echo "=== Summary: PASS=$PASS FAIL=$FAIL ==="
[ "$FAIL" -eq 0 ]
