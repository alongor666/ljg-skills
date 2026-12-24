# Push Workflow

同步 ljg-* skills 到目标 github repo（master + md 双分支）。

## Step 0: Pre-push README check（硬 gate）

每次 push 都要先问自己一句：

> README 还跟实际的 skill 集合对得上吗？

具体三件事：

1. *新增 skill 了吗*？ → README 的 skill 清单 / 安装命令需要加一行
2. *删了 skill 吗*？ → README 对应行要删
3. *某个 skill 的描述大改了吗*？ → README 的简介可能要同步

脚本会自动 grep README 里所有 `ljg-xxx` 名字，跟 `~/.claude/skills/ljg-*` 对比。如果有 skill 在 local 但不在 README，*push 直接中止*。

绕过办法（仅当你确认 README 已经审过、不需要更新）：

```bash
bash Push.sh --skip-readme-check
```

## Step 1: 解析参数

| 用户说 | 标志 | 效果 |
|--------|------|------|
| 默认 | （无标志）| 先确认 `--dry-run` 输出的远端与变更清单，获用户明确授权后再执行 README check + 双分支推送 |
| "dry-run", "看一下" | `--dry-run` | 只列出会做什么，不拉取、不提交、不真推（README check 降级为告警）|
| "force", "全量同步" | `--force` | 跳过 detect，全量 rsync 所有 `ljg-*`（非 `git push --force`）|
| "README 已审" | `--skip-readme-check` | 跳过 README 一致性 gate（其他 check 仍跑）|

## Step 2: 预演与执行脚本

先执行预演，核对 `origin` 远端 URL 与受影响技能列表：

```bash
bash skills/ljg-push/Tools/Push.sh --dry-run
```

确认目标远端（避免误推上游）并获用户明确同意后，再执行真实推送：

```bash
bash skills/ljg-push/Tools/Push.sh [--force|--skip-readme-check]
```

（若已安装到 `~/.claude/skills/ljg-push`，脚本位于该安装目录；多仓/fork 环境下可通过 `SKILLS_REPO` / `SKILLS_LOCAL` 显式指定路径。）

脚本逻辑：

1. *Setup*：检查 `$SKILLS_REPO`（默认 `$HOME/code/ljg-skills`）是否存在且 `origin` 为目标 `ljg-skills` 仓库；不存在时要求显式设置 `REPO_URL`，不默认 clone 上游
2. *Detect*：对比 `$SKILLS_LOCAL/ljg-*` vs `$SKILLS_REPO/skills/ljg-*`，列出有差异的
3. *Master 推送*：
   - 确认工作区干净 → `git checkout master` + `git pull --rebase`（冲突即中止，不丢弃本地提交）
   - 对每个有差异的 skill：`rsync -a --delete --exclude='.git'`
   - bump patch version (plugin.json + marketplace.json)
   - `git add` + `git commit` + `git push origin master`
4. *Md 推送*：
   - `git checkout md` + `git pull --rebase`（冲突即中止）
   - 对每个有差异的 skill：rsync + 应用 markdown 化（`mdize_skill` 函数）
   - bump patch version
   - `git add` + `git commit` + `git push origin md`
5. *Report*：列出推送结果 + 仍需手工 review 的差异清单

## Step 3: 报告

输出格式：

```
═══ ljg-push 报告 ═══════════════
更新的 skills:
  - ljg-qa
  - ljg-card

master @ v1.17.13 → pushed
md     @ v1.0.8   → pushed

仍需手工 review（自动转换不覆盖的差异）:
  - ljg-qa/Workflows/Extract.md  (org 头 → YAML frontmatter)
  - ljg-paper/SKILL.md           (`*bold*` → `**bold**`)

══════════════════════════════════
```

## Step 4: 异常处理

| 异常 | 处理 |
|------|------|
| repo 路径不存在且未设置 `REPO_URL` | 报错退出，提示显式指定目标仓库路径或 `REPO_URL` |
| 路径存在但不是 ljg-skills repo | 报错，不破坏现有目录 |
| 目标仓库工作区有未提交改动 | 报错退出，避免覆盖或混入无关改动 |
| `git pull --rebase` 冲突 | 自动 `rebase --abort` 并报错退出，不执行 `reset --hard`，由用户手工解决 |
| `~/.claude/skills/ljg-*` 没有任何变更 | 输出无变更提示并正常退出 |

## 验收

- 两个分支都有新 commit（除非检测到无变更）
- 远端 origin/master 和 origin/md 都更新
- 报告里列出版本号和推送的 skills
- 任何 markdown 化未覆盖的差异都列在 review checklist 里
