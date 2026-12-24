# CLAUDE.md

This file provides repository-level guidance for coding agents working in `ljg-skills`.

## Overview

`ljg-skills` is a collection of self-contained agent skills organized as a Claude Code plugin (`skills/ljg-*/`).

- **Branches**: `master` (default) uses Org-mode output conventions (`.org`); `md` provides the Markdown variant (`.md`).
- **Fork boundary**: This repository (`alongor666/ljg-skills`) is a fork of `lijigang/ljg-skills`. Remote operations, PRs, and sync scripts must target the intended fork remote explicitly—never push or open PRs against upstream unless explicitly authorized.

## Repository Structure

```text
ljg-skills/
├── .claude-plugin/
│   ├── plugin.json         # Plugin manifest ("skills": "./skills")
│   └── marketplace.json    # Marketplace metadata
├── scripts/
│   ├── install.sh          # Install ljg-card Playwright/Chromium dependencies
│   ├── sync-push.sh        # Legacy single-branch sync helper (requires explicit target confirmation)
│   └── verify-repo.sh      # Isolated repo/script verification suite
├── skills/
│   └── ljg-*/              # Self-contained skill directories (20 skills)
│       ├── SKILL.md        # Skill definition with YAML frontmatter (authoritative contract)
│       ├── references/     # Optional reference docs (or References/)
│       ├── Workflows/      # Optional multi-step workflow specs
│       ├── assets/         # Templates, images, helper scripts
│       └── scripts/        # Optional executable helpers (or Tools/)
├── CLAUDE.md
├── README.md               # Authoritative human-facing skill index & installation guide
└── .gitignore              # Deny-all default; explicitly allowlisted via !pattern
```

Do not duplicate the full skill catalog here; treat `skills/` and `README.md` as the source of truth so this file does not drift.

## Common Commands

```bash
# Run isolated repository and script verification (does not modify ~/.claude/skills or remotes)
bash scripts/verify-repo.sh

# Install ljg-card Playwright dependencies
bash scripts/install.sh

# Test ljg-skill-map scanner against this repository's skills directory (isolated)
SKILLS_DIR="$(pwd)/skills" bash skills/ljg-skill-map/scripts/scan.sh
```

## Working Boundaries & Verification

- **Authoritative per-skill contracts**: Each skill's `SKILL.md` (and its local `references/` / `Workflows/`) defines its own output format, naming rules, and quality checks. Do not force one skill's format (e.g., Org-mode, ASCII-only) onto another (e.g., `ljg-card` outputs PNG; `ljg-present` outputs HTML).
- **Missing external entries**: Some skills mention optional external capabilities (such as a `Research` skill, `ContentAnalysis`, `markdown-proxy`, or personal checklists outside this repo). If an external skill or file is not installed in the current environment, fall back to available local/web tools and explicitly state any coverage limitation rather than failing silently or fabricating facts.
- **No unapproved host or remote side effects**:
  - Do not copy over or mutate `~/.claude/skills/`, `~/.codex/skills/`, or other host skill directories without checking whether they are symlinks and getting explicit user authorization.
  - `skills/ljg-push/Tools/Push.sh` and `scripts/sync-push.sh` mutate external git repositories and push to remotes. Always run `--dry-run` first, verify `git remote get-url origin`, and obtain explicit user confirmation before any real push.
  - Never add calls to undocumented local services (e.g., personal localhost notification daemons) or destructive auto-recovery (`git reset --hard`) in shared scripts.
- **Verification before delivery**:
  - Run `bash scripts/verify-repo.sh` after editing `CLAUDE.md`, `scripts/`, or `skills/`.
  - Distinguish clearly between documentation edits, runtime loading (e.g., whether host symlinks point to this branch/worktree), isolated script tests, and unverified runtime/model behavior.
  - When updating a skill's logic or contract, keep its `SKILL.md`, `references/` / `Workflows/`, and `README.md` consistent.
  - Remember `.gitignore` ignores everything by default; new top-level paths require explicit `!pattern` rules.
