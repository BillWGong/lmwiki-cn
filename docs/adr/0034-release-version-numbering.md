# ADR 0034：正式发行版本号与内部 Phase 编号分离

- 日期：2026-12-19
- 状态：已采纳
- 关联：`CHANGELOG.md`、`docs/PROJECT_STATE.md`、`docs/TASKS.md`、ADR 0033

## 背景

项目内部使用 Phase 5.4 / 5.5 / 5.5.1 等阶段编号推进开发，但对外必须使用统一的
语义化正式版本号。此前把内部 Phase 5.5.1 写作发布名/APK 文件名，造成版本标识混用；
同时远程仓库只有内部阶段标签，缺少与正式发行对应的 `v0.1.x` 标签与 Release。

## 决策

1. **正式发行版本号只使用 `vMAJOR.MINOR.PATCH`**
   - `v0.1.0`：2026-12-17 正式版（`versionName 0.1.0` / `versionCode 2002`）。
   - `v0.1.1`：2026-12-19 热修复（`versionName 0.1.1` / `versionCode 2004`），
     包含内部 Phase 5.5.1 的统计冷启动修复与 SEARCH-01 搜索修复。
   - `v0.2.0`：应用内更新功能（`versionName 0.2.0` / `versionCode 2005`）。
2. **内部 Phase 编号只保留在开发文档、任务台账与内部构建记录中**，不得作为
   release 名称、官网版本文案或正式 APK 文件名。
3. **版本字段单一事实来源**：
   - `apps/lmwiki_app/pubspec.yaml` 的 `version: X.Y.Z+N`；
   - `AppInfo.version` 与 `versionName` 一致；`AppInfo.versionCode` 与 ARM64 分包
     `versionCode = 2000 + N` 一致（由 `app_version_test.dart` 强制校验）；
   - 统计上报 `app_version`、关于页与设置页均读取 `AppInfo.version`；
   - 官网、README、CHANGELOG、GitHub Tags/Releases 与 APK 文件名统一使用 `vX.Y.Z`。
4. **versionCode 必须严格递增**以保证 Android 覆盖安装兼容；发布前核对历史已分发
   APK 的 versionCode，禁止复用或回退。
5. **不删除已有远程标签或 Release**：`phase5.1-baseline`、`phase5.1-cplus` 为内部阶段
   标签保留；另新增正式发行标签 `v0.1.0`、`v0.1.1`（及后续 `v0.2.0`）与 Release。
   错误发布必须先报告事实，不得擅自删除。

## 备选方案与拒绝理由

- **继续用 Phase 编号作为发行版本**：与语义化版本和用户认知不一致；已拒绝。
- **重命名/删除内部阶段标签**：会破坏历史引用且未经授权；已拒绝，改为保留并补充
  正式版本标签。
