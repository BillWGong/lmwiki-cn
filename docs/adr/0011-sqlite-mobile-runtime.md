# ADR 0011：移动端 SQLite 运行时与 FTS5 影子表命名

- 状态：已接受
- 日期：2026-12-12
- 关联：`docs/adr/0003`（搜索方案）、`docs/adr/0008`（不用 ORM）、`docs/DATA_MODEL.md` 5.1

## 背景

Phase 2 的数据引擎在桌面 `dart test` 下全部通过，但 Phase 3 要求验证
**移动端**运行时能力：原生库加载、FTS5、`unicode61`、`trigram`、事务与迁移。

搭建 Flutter 工程时遇到两个真实问题：

1. `package:sqlite3` 3.x 通过 build hooks 提供原生库。默认行为是
   **下载预编译产物**（GitHub Releases）。本机与部分网络环境无法访问
   GitHub，macOS 构建直接失败。
2. 引擎把 FTS5 的 external content 表命名为 `search_title_content` /
   `search_body_content`，与 FTS5 的**影子表命名**冲突。在系统 SQLite
   （实测 macOS 3.54.1）上写入被拒绝：
   `table search_title_content may not be modified`。
   桌面 Phase 2 使用的预编译 SQLite 版本较旧，未触发该限制，所以问题在
   换运行库后才暴露。

## 决策

### 1. 原生库来源按平台区分

`apps/lmwiki_app/pubspec.yaml` 通过 hooks user_defines 配置：

```yaml
hooks:
  user_defines:
    sqlite3:
      source:
        macos: system      # 开发机访问不到 GitHub Releases
        default: sqlite3   # Android / iOS 使用官方预编译产物（含 FTS5）
```

- **Android**：使用 `package:sqlite3` 的预编译 `libsqlite3`，随 APK 打包，
  不依赖系统 SQLite（Android 各版本 FTS5/trigram 支持不一致）。
- **macOS**：使用系统 SQLite（3.54.x），仅用于本地开发调试。
- 恢复 iOS 时沿用默认预编译路径，并需要重新真机验证。

### 2. 内容表改名，避开影子表命名

schema v2：

| v1 | v2 |
| --- | --- |
| `search_title_content` | `search_title_source` |
| `search_body_content` | `search_body_source` |

FTS5 表名不变（`search_title`、`search_title_trigram`、`search_body`）。
迁移 v1→v2 会 DROP 并重建搜索表，然后从 `article_index` / `article_document`
重建派生索引；收藏、历史、正文缓存不受影响。回归测试见
`packages/lmwiki_core/test/unit/search_migration_test.dart`。

### 3. 验证方式

- 桌面单元测试：`apps/lmwiki_app/test/unit/sqlite_runtime_test.dart`
  读取 `sqlite_version()`，并实测 `unicode61`（单字切分后二字可命中）、
  `trigram`（≥3 字可命中）与事务回滚。
- Android 真机：同一探针通过 `integration_test` 在设备上运行，
  结果写入 Phase 3 报告；未在设备上跑通的能力一律标注「未验证」。

## 备选与取舍

| 方案 | 问题 |
| --- | --- |
| 全部平台用系统 SQLite | Android 碎片化，旧设备可能没有 FTS5/trigram |
| 自己编译 SQLite amalgamation | 本机访问不到 sqlite.org；会引入 9MB 源码与自维护构建 |
| 换掉 `package:sqlite3`（如 `sqflite`） | 需要重写 Phase 2 全部 SQL 与 FTS 逻辑，违背「不无故更换数据库架构」 |
| **预编译（Android）+ 系统（macOS 调试）** | 移动端与桌面 SQLite 版本不同，需用探针持续核对行为 |

## 影响

- Android 产物体积增加约 1–2MB（预编译 SQLite）。
- 桌面开发使用系统 SQLite，不能据此推断 Android 行为；以真机探针为准。
- schema 版本升到 2；`docs/DATA_MODEL.md` 需同步表名。
- 搜索索引仍是可再生的派生数据，重建成本可接受（1315 条约 0.4s）。
