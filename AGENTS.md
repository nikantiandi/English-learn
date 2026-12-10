---
description: English-learn 项目改动后自动判断是否需要 commit 并 push 到 GitHub，需要时直接执行
---

# English-learn Git 自动提交与推送规则

当在 `English-learn` 项目（Git 仓库位于 `d:\English-learn\app`，远程 `origin` 指向 GitHub）中完成任务时，在给出最终回复前，自动判断本次改动是否需要提交并推送到 GitHub；如满足条件则直接执行，无需等待用户再次提醒。

## 需要自动 commit 并 push 的情况

同时满足以下条件时，自动执行 `git commit` 与 `git push`：

1. **有实质性的仓库改动**：完成了功能新增、Bug 修复、UI/可访问性优化、重构、测试补充或文档更新，且改动位于 `d:\English-learn\app` 的受版本控制文件范围内。
2. **已完成验证**：相关静态检查（`analyze_files` / `flutter analyze`）无错误，受影响的单元测试/组件测试全部通过。
3. **无敏感或误入文件**：经 `git status` 检查，待提交文件不包含 `config.json`、API Key、证书、临时调试文件或未确认的无关改动。

## 不需要 commit / push 的情况

出现以下任意情况时，**跳过**提交与推送，并在回复中简要说明原因：

1. 纯问答、代码排查、只读分析，或仅同步打包产物（如仅更新 `d:\English-learn\BiliSub Studio`）而 `app/` 无代码改动。
2. 改动尚未完成、存在编译/分析错误或测试未通过。
3. 仅用于临时排障的试验性改动，或用户明确要求暂不提交/仅保留本地。

## 执行规范

1. 先运行 `git -C d:\English-learn\app status --short` 核对变更文件，只 `git add` 本次任务相关的文件。
2. 使用简洁的 Conventional Commits 信息（如 `feat(reading): ...`、`fix(ui): ...`、`refactor(...): ...`）；若包含多个独立主题，拆分为清晰的原子提交。
3. 提交到当前分支（默认 `main`）并执行 `git -C d:\English-learn\app push origin <当前分支>`。
4. 在最终回复中列出本次提交的 commit hash、提交信息及推送结果（若跳过，说明跳过原因）。
