# ADR 0008：数据层使用 `package:sqlite3` + 手写 SQL，不引入 ORM 代码生成

- 状态：已接受
- 日期：2026-12-11

## 背景

`docs/ARCHITECTURE.md` 原写「Drift 数据库」，`docs/DATA_MODEL.md` 5.2 写「Drift schemaVersion」。
Phase 2 需要在纯 Dart 环境（无 Flutter、无 build_runner 常驻）下实现数据引擎，并满足：

- 可在命令行与 `dart test` 中直接运行；
- FTS5 表、trigram 分词、external content、单字切分写入需要精确控制 SQL；
- 迁移可审计，测试可断言每一步；
- 依赖尽量少，避免代码生成产物与规格脱节。

当前环境未安装 `drift` / `drift_dev`，且不联网安装新依赖；`sqlite3` 已可用。

## 备选

| 方案 | 问题 |
| --- | --- |
| A. Drift + drift_dev | 需要 build_runner 代码生成与联网拉依赖；FTS5/trigram 仍要写 `customStatement`；生成代码与 DATA_MODEL 容易出现第二套真相 |
| B. `package:sqlite3` + 手写 DAO | 无代码生成，SQL 与规格一一对应；类型安全靠 DAO 层保证；迁移与 FTS 完全可控 |
| C. 纯文件 JSON 存储 | 无法承担 1315 条索引 + 全文检索 + 事务合并 |

## 决策

采用 **B**：

1. `packages/lmwiki_core` 直接使用 `package:sqlite3`（同步 API）。
2. 手写 `SchemaMigrator`，`user_version` 单调递增，迁移在事务内执行。
3. FTS5 表用 `customStatement` 等价的显式 SQL 创建；写入前做单字切分。
4. DAO 层返回领域模型，不向上暴露 `Row`/SQL。
5. Flutter 侧后续通过 `sqlite3_flutter_libs` 提供动态库，接口不变；
   `LmWikiDatabase.open` 支持注入 `open.overrideFor` 以便测试。

## 取舍

- 代价：失去 Drift 的编译期查询检查；需要用集成测试覆盖 SQL。
- 收益：无代码生成、可在 CLI 与测试中直接跑、FTS5 行为可控、规格与 SQL 一一对应。

## 影响

- `ARCHITECTURE.md` 3.2 与 `DATA_MODEL.md` 5.2 的「Drift」表述由本 ADR 取代；
  表结构、主键、生命周期仍以 `DATA_MODEL.md` 为准。
- 迁移测试必须覆盖：空库建表、v1→v2 样例迁移、关闭重开、事务回滚。
