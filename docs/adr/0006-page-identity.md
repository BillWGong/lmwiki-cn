# ADR 0006：使用 pageId 作为稳定主键

- 状态：已接受
- 日期：2026-12-11
- 修订条件：若发现在重命名后 pageId 变化，需要重新评估

## 背景

Wikidot 的 slug 会因为重命名而变化，实测旧 slug 直接返回 404（无 301）。
如果以 slug 作主键，收藏、历史、缓存都会在重命名后断裂。

## 依据

`research/probes/10_page_identity.py`：

- 9/9 样本页面都暴露 `WIKIREQUEST.info.pageId`，且 `siteId` 均为 `4979479`；
- 归档页 `/deleted:yinyangshiyanshengyouxi` 同样暴露 `pageId=1470168828`；
- `pageId` 是数字，与 slug 解耦。

## 决策

- `pageId` 是**外部稳定身份**，作为唯一键；
- 数据库使用本地自增 `id` 作为物理主键，因为索引阶段还没有 `pageId`（`/all:all` 不提供）；
- `slug` 唯一但可变；
- 收藏、历史、正文、分级引用本地 `id`；`pageId` 用于跨重命名识别与合并；
- 首次从索引拿到条目时 `pageId` 为空，打开详情后回填；冲突时执行合并（`docs/DATA_MODEL.md` 5.1）。

## 限制（必须写进文档与代码注释）

- **未直接观测**重命名后 pageId 是否保持不变（本次没有触发重命名）。
  依据 Wikidot 数据模型推断其不变，属于「高可信假设」而非已验证事实。
- 回填失败时回退到 `slug` 键，并记录 `identitySource=slug`。

## 影响

- 需要一次「slug → pageId」的合并逻辑（可能产生重复行）。
- 深链参数同时携带 slug 与 pid，以 pid 为准。
- Phase 2 的第一个实验应是：找一个可安全重命名的测试页（或请站务协助），验证 pageId 不变。
