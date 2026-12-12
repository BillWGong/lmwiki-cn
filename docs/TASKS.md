# 任务拆分

> 状态说明：`pending` 未开始 / `in_progress` 进行中 / `done` 已完成 / `blocked` 阻塞。
> **Phase 0、Phase 1、Phase 2 已完成；Phase 3 进行中（P3-01…P3-05 完成，P3-06 等真机基线）；Phase 4 及以后为 `pending`。**
> 关联：`docs/ARCHITECTURE.md`、`docs/SYNC_SPEC.md`、`docs/SEARCH_SPEC.md`、`docs/RENDERER_SPEC.md`

## 1. 阶段总览

| 阶段 | 目标 | 任务数 | 出口条件 |
| --- | --- | --- | --- |
| Phase 2 | Dart 数据引擎 | 12 | 能离线跑通索引 + 解析 + 搜索，指标达标 |
| Phase 3 | Flutter 基础框架 | 6 | 主题、路由、通用组件、状态层可用 |
| Phase 4 | 核心页面 | 8 | 五个 Tab + 详情可用，门禁生效 |
| Phase 5 | 扩展功能 | 5 | 全文搜索、分享、诊断等 |
| Phase 6 | 测试与发布审查 | 6 | 验收清单全绿，合规审查通过 |

## 2. Phase 2：Dart 数据引擎（`packages/lmwiki_core`）

| ID | 任务 | 优先级 | 依赖 | 影响模块 | 范围 | 验收标准 | 测试要求 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P2-01 | 工程骨架：monorepo、`lmwiki_core` 包、analyzer 规则、禁止 import flutter | P0 | — | 全仓库 | 只建骨架，不写业务 | `dart analyze` 通过；core 的 pubspec 无 flutter 依赖 | CI 脚本可跑 | done |
| P2-02 | 领域模型与枚举：`ArticleIndex` `ArticleDocument` `ContentBlock` `InlineContent` `Tag` `ContentRestriction` 等 | P0 | P2-01 | domain | 按 `DATA_MODEL.md` 第 2–4 节 | 未知枚举值可反序列化为 `unknown` 且保留 raw | 序列化往返测试 | done |
| P2-03 | 数据库 schema、迁移框架、FTS 表 | P0 | P2-02 | data/local | 按 `DATA_MODEL.md` 第 5 节 | 迁移 v1 可建库；FTS5 可用 | 迁移测试 + 空库建表测试 | done |
| P2-04 | HTML 解析器移植（Dart），对齐 Python 参考实现 | P0 | P2-02 | parser | `#page-content` → ArticleDocument | 7 篇黄金样本结构与 Python 输出一致 | 黄金样本回归（P2-05） | done |
| P2-05 | 黄金样本回归与质量指标计算 | P0 | P2-03, P2-04 | test | 复用 `research/fixtures/` | 召回 ≥0.995、精确 ≥0.99、重复 ≤0.25、结构 =1.00、脚注 100%、未支持 0 | 指标脚本纳入 CI | done |
| P2-06 | 网络客户端与请求调度器（限速、预算、single-flight、取消、重试） | P0 | P2-01 | data/remote | 按 `SYNC_SPEC.md` 第 5 节 | 并发=1、间隔≥1.2s、同 URL 不重复、可取消 | 用 mock server 验证调度行为 | done |
| P2-07 | Bootstrap 同步（`/all:all` + sitemap） | P0 | P2-03, P2-06 | sync | 3 次请求内完成 | 索引全量入库；B1 后即可查询 | 用离线样本跑通 | done |
| P2-08 | 增量同步（lastmod diff、cursor、断点续传、上限 40） | P0 | P2-07 | sync | 按 `SYNC_SPEC.md` 第 4、6 节 | 变更 32 篇时请求 ≤33；中断可续 | 故障注入测试 | done |
| P2-09 | 分级管道：tier 计算、受限不抓正文、变化时清理 | P0 | P2-02, P2-03 | sync, data | 按 `CONTENT_POLICY.md` 第 3 节 | 受限词条正文请求数=0；tier 变化后 1 次同步内删除 | 单元测试 + 请求计数断言 | done |
| P2-10 | 搜索索引与查询：单字切分、标题 trigram、排序分层 | P0 | P2-03, P2-02 | search | 按 `SEARCH_SPEC.md` | SE-1..SE-10 全过 | 查询用例集 | done |
| P2-11 | Repository 与缓存策略（LRU、收藏豁免、失效判断） | P0 | P2-03, P2-09 | data | 按 `DATA_MODEL.md` 第 5.4、6 节 | 清缓存不影响收藏；过期判定正确 | 生命周期测试 | done |
| P2-12 | 离线验证 CLI：用真实缓存跑索引→解析→搜索，产出报告 | P1 | P2-07..P2-11 | tool | 只读，不发请求或严格限流 | 报告可复现，指标与 Python 版一致 | — | done |

### 2.1 Phase 2 完成记录（2026-12-11）

- 交付物：`packages/lmwiki_core`（模型 / 解析器 / 数据库 / 搜索 / 调度器 / 适配器 / 同步 / 仓库 / CLI）。
- 测试：`dart test` 95 项通过、1 项真实上游测试默认跳过（`LMWIKI_LIVE_TEST=1` 才运行）。
- 质量指标：7 篇黄金样本全部达到发布目标（明细见 `docs/CHECKLIST.md` 5.2）。
- 真实上游：`sync` 2 请求写入 1315 条索引；按需抓取 1 篇正文；受限词条 0 请求。
- P2-11：缓存淘汰按 `fetched_at` 升序并豁免收藏词，已由 `evictDocuments` / `evictCache` 实现；
  自动触发时机（设置页容量管理）属于 Phase 3 范围，本阶段只提供 API 与测试。
- 重命名后 `pageId` 是否保持不变仍未直接验证，`extractPageId` 只做静态文本提取，
  合并逻辑按「同 pageId 才合并」的保守规则实现。

## 3. Phase 3：Flutter 基础框架（`apps/lmwiki_app`）

| ID | 任务 | 优先级 | 依赖 | 影响模块 | 范围 | 验收标准 | 测试要求 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P3-01 | App 骨架与 Design Tokens（颜色、字体、间距、圆角、动效、明暗主题） | P0 | P2-01 | presentation | 按 `DESIGN_SYSTEM.md` 第 2 节 | 所有值来自 token，无魔法数字 | 主题切换快照测试 | done |
| P3-02 | 路由与深链（GoRouter，`/article/:slug?pid=`） | P0 | P3-01 | routing | 白名单域名与站内路径 | 深链可打开正确词条；非法链接被拒 | 路由测试 | done |
| P3-03 | 应用层状态（Riverpod）：同步状态、设置、门禁开关 | P0 | P2-11, P3-01 | application | 每页一个 AsyncNotifier | 无全局可变单例 | provider 测试 | done |
| P3-04 | 通用组件：列表行、区块标题、徽标、空态、错误态、离线条、骨架 | P0 | P3-01 | presentation | 按设计系统第 4 节 | 状态三重表达（文字+图标+色） | golden 测试 | done |
| P3-05 | 本地设置存储（外观、阅读、图片策略、门禁） | P0 | P3-03 | data/settings | 只存本地 | 重启后保持；门禁不持久化 | 读写测试 | done |
| P3-06 | 本地性能基线采集（启动、首帧、搜索耗时） | P1 | P3-01 | tool | 仅本地记录，不遥测 | 可导出耗时报告 | — | in_progress |

## 4. Phase 4：核心页面

| ID | 任务 | 优先级 | 依赖 | 影响模块 | 范围 | 验收标准 | 测试要求 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P4-01 | 首页（统计、最新发现、最近更新、最近创建、随机、精品/公告）；含首页模块轻量解析器（仅文本/链接） | P0 | P2-07, P3-04 | presentation/home, parser | 按 `PRODUCT_SPEC.md` 第 3 节 | HO-1..HO-5 | widget + 集成测试 | pending |
| P4-02 | 探索与搜索结果页（搜索、筛选、范围提示） | P0 | P2-10, P3-04 | presentation/search | 按第 4 节 | EX-1..EX-5 | 查询用例 + UI 测试 | pending |
| P4-03 | 词条详情与渲染器（全部块类型、降级、TOC） | P0 | P2-04, P3-04 | presentation/article | 按 `RENDERER_SPEC.md` | RE-1..RE-8 | 黄金样本渲染测试 | pending |
| P4-04 | 脚注、来源与授权块、原文入口 | P0 | P4-03 | presentation/article | 第 5.1 节 | 双向跳转、署名完整 | — | pending |
| P4-05 | 收藏、历史、已缓存 | P0 | P2-11, P3-03 | presentation/library | 第 7 节 | BM-1..BM-4 | 生命周期测试 | pending |
| P4-06 | 动态（创建/编辑/发现/论坛） | P0 | P2-08, P3-04 | presentation/dynamics | 第 6 节 | DY-1..DY-5 | — | pending |
| P4-07 | 我的与设置（外观、阅读、缓存、同步、隐私、授权、关于） | P0 | P3-05 | presentation/settings | 第 8 节 | ME-1..ME-5 | — | pending |
| P4-08 | 内容门禁 UI（拦截页、解锁流程、列表遮蔽） | P0 | P2-09, P3-04 | presentation | `CONTENT_POLICY.md` 第 3 节 | CP-1..CP-6 | 请求计数断言 | pending |

## 5. Phase 5：扩展功能

| ID | 任务 | 优先级 | 依赖 | 影响模块 | 范围 | 验收标准 | 测试要求 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P5-01 | 已缓存正文全文搜索（含范围提示） | P1 | P4-02 | search, presentation | 仅已缓存词条 | SE-9 通过；UI 明确范围 | — | pending |
| P5-02 | 阅读偏好（衬线/黑体、字号、行距、段距） | P1 | P4-03 | presentation | 仅正文 | 200% 字号不截断 | golden 测试 | pending |
| P5-03 | 分享（标题 + 链接，不含正文） | P1 | P4-03 | presentation | 系统分享 | 分享内容不含正文 | — | pending |
| P5-04 | 同步诊断页（最近结果、失败项、缓存体积） | P2 | P4-07 | presentation | 只读 | 数字真实，非占位 | — | pending |
| P5-05 | 标签订阅（仅影响动态筛选，不推送） | P2 | P4-06 | presentation | 本地 | 订阅后动态可选「仅看订阅标签」 | — | pending |

## 6. Phase 6：测试与发布审查

| ID | 任务 | 优先级 | 依赖 | 影响模块 | 范围 | 验收标准 | 测试要求 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P6-01 | 单元与集成测试补齐（解析、同步、搜索、分级） | P0 | P2、P4 | test | 全量 | 关键路径覆盖率 ≥80% | — | pending |
| P6-02 | 真机性能测量（启动、首屏、滚动、搜索、同步耗时） | P0 | P4 | 全端 | Android + iOS 各 2 台 | 达到 `ARCHITECTURE.md` 第 9 节预算 | — | pending |
| P6-03 | 无障碍审查（对比度、焦点、读屏、200% 字号） | P0 | P4 | presentation | 全站 | `DESIGN_SYSTEM.md` 第 6 节全过 | 手工 + 自动化 | pending |
| P6-04 | 内容合规审查（分级、授权、署名、日志、夹具） | P0 | P4 | 全站 | 全量 | `CONTENT_POLICY.md` 第 10 节全过 | 清单核对 | pending |
| P6-05 | 发布材料（非官方声明、隐私说明、第三方许可清单） | P0 | P6-04 | 文档 | 商店与关于页 | 无「官方」措辞 | 人工复核 | pending |
| P6-06 | 发布审查（崩溃率、体积、权限、深链） | P0 | P6-01..P6-05 | 发布 | — | 无阻塞问题 | — | pending |

## 7. 依赖关系

```
P2-01 → P2-02 → P2-03 ─┬→ P2-04 → P2-05
                       ├→ P2-06 → P2-07 → P2-08
                       ├→ P2-09
                       └→ P2-10
P2-03/09 → P2-11 → P3-03
P3-01 → P3-02 / P3-04 / P3-05
P2-07 + P3-04 → P4-01
P2-10 + P3-04 → P4-02
P2-04 + P3-04 → P4-03 → P4-04
P2-11 + P3-03 → P4-05
P2-08 + P3-04 → P4-06
P3-05 → P4-07
P2-09 + P3-04 → P4-08
```

无循环依赖：所有边从低编号阶段指向高编号阶段。

## 8. 阻塞与待授权

| 项 | 影响任务 | 处理 |
| --- | --- | --- |
| 站务对非官方客户端的确认 | P6-05 | 未答复按最保守文案执行，不阻塞开发 |
| 附件逐项授权 | 无（V1.0 只外链） | 不阻塞 |
| 重命名后 pageId 不变的验证 | P2-02 的假设 | Phase 2 已实现静态提取与回填；重命名不变性仍未直接观测，合并只允许同 pageId |
| 讨论区内容授权 | P4-06 的论坛摘要 | V1.0 只展示标题/作者/摘要 |
| 全站离线包 | 无（V1.0 不做） | 不阻塞 |

## 9. V1.0 范围冻结

- **必须完成**：P2 全部 P0、P3 全部 P0、P4 全部、P5-01/02/03、P6 全部。
- **可选**：P2-12、P3-06、P5-04、P5-05。
- **明确不做**：见 `docs/PRODUCT_SPEC.md` 9.2。
