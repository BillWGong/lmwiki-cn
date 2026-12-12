# AGENTS.md

本文件面向在本仓库中工作的 AI 代理与人类贡献者，记录项目背景、开发原则、工程约束与当前阶段。

## 1. 项目背景

LMWiki CN 是失传媒体中文维基（Lost Media CN Wiki）的第三方开源跨平台移动客户端，使用 Flutter。
**平台策略为 Android First**：Android 是 V1.0 唯一正式开发、测试与发布目标；
macOS 仅作辅助开发调试；iOS 延期支持（保留工程与跨平台代码，不作为验收条件），见 `docs/adr/0010`。

- 现有 Wiki 是唯一权威数据源，本项目不重建 Wiki、不迁移社区。
- 本项目为独立社区项目，**尚未获得官方客户端身份或品牌授权**。任何界面文案、发布说明都不得暗示官方身份。
- 站点正文授权为 CC BY-SA 4.0（例外见 `docs/CONTENT_POLICY.md`），客户端必须保留署名、协议与原文入口。

上游站点：

| 域名 | 说明 |
| --- | --- |
| https://lostmedia.wikidot.com/ | Wikidot 主站，全部词条与讨论 |
| https://lostmediawiki.cn/ | 302 跳转到主站 |
| https://lostmedia.cn/ | 独立静态导航站，非主站数据源 |

## 2. 当前阶段

- **Phase 0 已完成**：调研与可行性验证，产物在 `research/` 与 `docs/RESEARCH.md`。
- **Phase 1 已完成**：产品规格、架构、设计、数据模型、同步/搜索/渲染规格、任务拆分。
- **Phase 2 已完成**：Dart 数据引擎（`packages/lmwiki_core`），验收见 `docs/CHECKLIST.md` 第 5 节。
- **Phase 3 已完成**：Flutter 客户端基础框架（`apps/lmwiki_app`），Android 真机通过 P3-01…P3-06 验收。
- **Phase 4 未开始**：动态、探索运营栏目与完整阅读增强仍在 `docs/TASKS.md` 中保持 `pending`。

未在 Android 真机验证的能力必须标注「未验证」；iOS 按 ADR 0010 延期，不作为 V1.0 条件。
**尚未实现的任何任务都不得在 `docs/TASKS.md` 中勾选。**

## 3. 开发原则

1. **实验优先**：关于上游能力的结论必须有可重复脚本与报告支撑，禁止用模拟数据掩盖真实接口问题。
2. **不伪造成功**：需要凭据或站务授权的项标记为「待授权验证」，不得绕过访问控制。
3. **克制抓取**：全局并发 1、间隔 ≥1.2s、日预算 120、缓存与退避；禁止全站高频抓取。
4. **不预取全站正文**：首启只同步索引（≤3 次请求），正文按需获取（ADR 0005）。
5. **本地优先**：只有实验证明必要时才引入服务端。
6. **最小实现**：不做未被需求驱动的抽象层。
7. **不执行页面脚本**：`<script>`、内联事件、非白名单 iframe 一律不执行。

## 4. 工程约束

- 解析真实来源是**渲染后的 HTML**，不是 wikitext。匿名无法取得原始源代码。
- 站点在 `#page-content` 内注入 `.tags-tool`、`.copy-box`、`.pagestyle-container`、`.comments-box`、`.anchor`、`.top-info`、`.radius-div`，解析时必须剥离。
- 标签的权威来源是 `.page-tags`；列表页 `style="/* … */"` 只做快速索引。
- **身份用 `pageId`，寻址用 `slug`**：数据库主键是本地自增 `id`，`pageId` 唯一可空、回填合并（`docs/DATA_MODEL.md` 3.1、5.1）。
- **中文搜索**：FTS5 `unicode61` + 应用层单字切分；标题另建 trigram。不得只用 trigram（2 字查询会 0 结果）。
- **搜索范围**：全站只覆盖标题/标签/已确认别名；正文仅覆盖已缓存词条，UI 必须标注。
- **内容分级在数据层强制**：repository 对受限词条返回无 blocks 的 `RestrictedArticle`，不得靠 UI 隐藏（ADR 0007）。
- 禁止硬编码 API Key、账号、密码；凭据只能来自环境变量。
- `packages/lmwiki_core` 禁止 `import 'package:flutter/*'`。

## 5. 文档入口

| 文档 | 内容 |
| --- | --- |
| `README.md` | 项目定位、目录结构、如何复现研究 |
| `docs/RESEARCH.md` | Phase 0 实验结论、能力矩阵、风险 |
| `docs/PRODUCT_SPEC.md` | 五个 Tab 的信息架构、数据来源、验收 |
| `docs/ARCHITECTURE.md` | 分层、模块、并发、错误、性能预算 |
| `docs/DESIGN_SYSTEM.md` | Tokens、组件、线框、无障碍 |
| `docs/DATA_MODEL.md` | 实体、主键、迁移、生命周期 |
| `docs/SYNC_SPEC.md` | Bootstrap / On-demand / 增量 / 预算 |
| `docs/SEARCH_SPEC.md` | 索引、查询、排序、边界 |
| `docs/RENDERER_SPEC.md` | 块映射、质量指标、黄金测试 |
| `docs/CONTENT_POLICY.md` | 授权、分级、安全边界 |
| `docs/TASKS.md` | Phase 2–6 任务与依赖 |
| `docs/CHECKLIST.md` | 阶段验收与交叉审查记录 |
| `docs/adr/` | 架构决策记录 0001–0011 |

## 6. 研究脚本

| 脚本 | 作用 |
| --- | --- |
| `01_probe_site_structure.py` | robots / sitemap / 索引 / 标签 / 统计 / XML-RPC |
| `02_probe_articles.py` | 样本词条的体积、元信息、结构普查 |
| `03_sync_signals.py` | lastmod 对齐、变更分布、重命名、删除、RSS |
| `04_parse_poc.py` | 解析 PoC + 覆盖率校验 + 生成夹具 |
| `05_search_bench.py` | 真实语料的中文搜索召回对比 |
| `05b_search_scale.py` | 500 万字规模的索引体积与延迟 |
| `06_policy.py` | 授权矩阵、内容分级、待授权清单 |
| `07_http_semantics.py` | 响应头、ETag 稳定性、404 |
| `08_probe_forum_assets.py` | 讨论串嵌套、讨论入口、附件直链 |
| `09_quality_metrics.py` | 解析质量指标（零网络，读夹具） |
| `10_page_identity.py` | pageId 存在性与稳定性取证 |

## 7. 后续开发规则

- 新增上游请求前，先确认 `docs/RESEARCH.md` 能力矩阵中该项的状态，并检查 `docs/SYNC_SPEC.md` 预算。
- 新增内容块类型前，先在真实词条中找到实例，加入 `research/fixtures/`，再更新 `docs/RENDERER_SPEC.md`。
- 修改解析器后必须运行 `probes/04_parse_poc.py` 与 `probes/09_quality_metrics.py`；
  召回 ≥0.97、精确 ≥0.96、重复 ≤0.25、结构保真度 =1.00、未支持块 =0。
- 架构变更必须新增 ADR，写清依据、备选方案与取舍。
- 修改分级规则必须同步更新 `docs/CONTENT_POLICY.md` 与测试请求计数断言。
- **平台验收**：移动端能力只能在 Android 真机上判定；macOS 构建成功不等于移动端通过。
- **SQLite 命名**：FTS5 external content 的内容表禁止使用 `<fts>_content` 命名
  （与影子表冲突，系统 SQLite 会拒绝写入），见 `docs/adr/0011`。
- 修改 schema 版本必须提供迁移与「旧库升级」回归测试，索引等派生数据在迁移后重建。
- 客户端不得在页面内自行创建数据库、调度器或仓库；一律经 `AppBootstrap` 与 Riverpod。
