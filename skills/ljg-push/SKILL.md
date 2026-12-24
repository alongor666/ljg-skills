---
name: ljg-push
description: 把 ~/.claude/skills/ljg-* 里所有更新过的 skills 同步到 github repo (ljg-skills)，先推 master 分支（org-mode 输出风格），再切 md 分支（markdown 输出风格）做基础 markdown 化后推。Use when user says '/ljg-push', 'push skills', '推送 skills', '同步 skills', 'sync ljg', or whenever ljg-* skills get updated and need shipping. NOT FOR pushing non-ljg skills or arbitrary git repos.
user_invocable: true
---

# ljg-push: 推送 ljg-* skills

把本地 `~/.claude/skills/ljg-*` 里改过的 skills，一键同步到 github repo，覆盖 master 和 md 两个分支。

## 仓库路径与远端边界

可通过环境变量覆盖，默认路径：

```bash
SKILLS_REPO="${SKILLS_REPO:-$HOME/code/ljg-skills}"  # 本地目标仓库
SKILLS_LOCAL="${SKILLS_LOCAL:-$HOME/.claude/skills}" # 本地 skill 源
REPO_URL="${REPO_URL:-}"                             # 仅当 $SKILLS_REPO 不存在时显式提供
```

安全边界：
- `$SKILLS_REPO` 不存在且未显式设置 `REPO_URL` 时，脚本报错退出（不会默认 clone 或推向上游仓库）。
- `$SKILLS_REPO` 存在但 `origin` 不是 `ljg-skills` 仓库时，脚本报错退出（不破坏现有目录）。
- 执行任何真实推送前，必须先跑 `--dry-run` 核对 `origin` 远端 URL 与变更技能清单，并获得用户明确确认。

## 两条分支的差异

| 分支 | 输出格式 | 文件扩展 | 加粗 | 文件头 |
|------|---------|---------|------|--------|
| `master`（默认） | org-mode | `.org` | `*bold*` | `#+title:` 等 |
| `md` | markdown | `.md` | `**bold**` | YAML frontmatter |

`~/.claude/skills/` 里的 skill 是 *master 风格*（源版本）。md 分支的差异由脚本自动转换 + 必要时手工补。

## 工作流

按 `Workflows/Push.md` 步骤执行 → 调用 `Tools/Push.sh`。

## README 一致性（硬 gate）

每次 push 前，脚本强制做一件事：*把 README 跟 local skills 对一遍*。

- 列出 `~/.claude/skills/ljg-*` 全部 skill 名
- grep `$SKILLS_REPO/README.md` 里出现的 `ljg-xxx`
- 找出 local 有但 README 没有的——*几乎肯定意味着 README 漏更新*
- 命中 → push 中止，报告差异

每次 push 都是检视 README 的机会。问自己：

1. *新增 skill 了吗*？README 的 skill 清单 / 安装命令需要加一行
2. *删了 skill 吗*？README 对应行要删
3. *某个 skill 的描述大改了吗*？README 的简介可能要同步

确认 README 已审、确实不需要更新时，绕过 gate：

```bash
/ljg-push --skip-readme-check
```

## 自动转换的范围

md 分支同步时自动替换的字符串：

- 文件扩展引用：`__qa.org` → `__qa.md`、`__paper.org` → `__paper.md` 等（denote 命名约定）
- 模板引用：`template.org` → `template.md`
- 关键词：`org-mode` → `markdown`、`Org-mode` → `Markdown`

*不会自动转换* 的内容（脚本不动，需要手工维护）：

- `*bold*` → `**bold**`：在 markdown 文件里 `*bold*` 是斜体，自动替换会破坏文档自身格式
- org 头 `#+title:` `#+date:` → YAML frontmatter：太复杂，留人工
- 文件本体重命名：如 `references/template.org` 文件 → `references/template.md`

碰到这些差异，脚本推完 md 分支后会列出 *仍有差异* 的文件清单，给一个 review checklist。

## Examples

*Example 1: 一键推送*

```
User: /ljg-push
→ 检测 ~/.claude/skills/ljg-* 中跟 repo 有差异的 skills
→ master: rsync + bump version + commit + push
→ md: rsync + mdize + bump version + commit + push
→ 报告：哪些 skills 推了，新版本号，剩余手工差异
```

*Example 2: 看会推什么但不真推*

```
User: /ljg-push --dry-run
→ 列出会被同步的 skills
→ 列出会做的 markdown 化转换
→ 不执行 rsync / commit / push
```

## Gotchas

- *README 漂移是最容易被忽略的*——加完新 skill 直接推，README 还停在老清单。脚本现在有硬 gate 拦这一刀；拦下来时不要无脑加 `--skip-readme-check`，先去看一下 README
- *脚本前提是 git credentials 已配好*（ssh key 或 PAT）—— ljg-push 不处理认证，认证失败时直接报错
- *master 必须先推*——md 分支的 markdown 化基于 master 的 org 版本做转换。反过来推会破坏顺序
- *untracked 杂物（如 `assets/measure.js`）会被 rsync 同步到 repo*——如果不想推，先在本地删掉，或加进 `.gitignore`
- *自动 markdown 化只动字符串*——`*bold*` 和 org 头不动。md 分支的复杂差异（如 ljg-paper 的 `template.org` → `template.md`）需要继刚手工维护
- *脚本会自动 bump patch version 在 plugin.json + marketplace.json*——如果你想 bump minor / major，先手动改完再跑脚本，脚本只追加 patch
- *如果远端比本地新且 `pull --rebase` 冲突*，脚本会自动 `git rebase --abort` 并报错退出，不会执行 `git reset --hard` 丢弃本地提交；需人工解决后再重跑
- *路径覆盖*：多仓库/fork 环境下用 `SKILLS_REPO=/path/to/repo bash Tools/Push.sh --dry-run` 显式指向目标检出，禁止盲目推向默认远端
