# LMWiki CN 项目规则（TRAE 持久化）

> 本文件与根目录 `AGENTS.md` 同步维护，适用于后续所有开发阶段、新会话及其他 Coding Agent。
> 生效日期：2026-12-20。项目背景、架构、设计与工程约束以 `AGENTS.md` 与 `docs/` 为准。

## Git 与协作工作流

1. **完成即提交推送**：每完成一个独立功能、Bug 修复或具有实际意义的改进，在通过相关测试后，立即创建 Git Commit 并推送至 GitHub，不再等待整个 Phase 完成后集中提交。
2. **Commit Message 规范**：所有 Commit Message 必须使用英文并遵循 Conventional Commits，例如 `feat(reader): restore reading progress`、`fix(search): improve Chinese keyword matching`、`refactor(settings): simplify preference navigation`、`docs: update project roadmap`、`test(reader): add regression coverage`。
3. **GitHub 英文**：GitHub PR、Issue、Release 的标题及正文统一使用英文；应用内中文界面、面向中文用户的公告不受此限制。
4. **原子提交**：保持提交原子性，不将多个无关功能混入同一个 Commit，也不为每次微小文件修改创建无意义提交。
5. **推送前验证与安全检查**：推送前执行相关测试，检查工作区及敏感信息；禁止提交密钥、凭据、用户数据、临时文件及无关构建产物。
6. **远程状态与历史保护**：推送前检查远程分支状态；不得擅自强制推送、覆盖远程提交或改写历史。
7. **授权边界**：Git Commit 与 Push 不再需要逐次征求维护者同意；构建正式发行包、发布 Release、创建版本 Tag、部署生产服务器仍需明确授权。
8. **规范同步**：上述规则同时维护在 `AGENTS.md` 与 TRAE 项目记忆中，后续所有阶段、新会话及其他 Coding Agent 均须遵循。
