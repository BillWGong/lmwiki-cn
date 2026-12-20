# 任务拆分

> 状态说明：`pending` 未开始 / `in_progress` 进行中 / `code_done` 代码与自动化测试完成、**待真机验收** / `done` 已完成（含真机验收）/ `blocked` 阻塞（缺条件）/ `deferred` 暂缓（当前不做，非永久放弃）。
> **Phase 0–4 已完成（Phase 4 阶段验收通过）；Phase 4.5 研究已完成；Phase 5 进行中：只读能力可实施，写入与账号能力待授权。**
> 关联：`docs/ARCHITECTURE.md`、`docs/SYNC_SPEC.md`、`docs/SEARCH_SPEC.md`、`docs/RENDERER_SPEC.md`、`docs/COMMUNITY_RESEARCH.md`

## 1. 阶段总览

| 阶段 | 目标 | 任务数 | 出口条件 |
| --- | --- | --- | --- |
| Phase 2 | Dart 数据引擎 | 12 | 能离线跑通索引 + 解析 + 搜索，指标达标 |
| Phase 3 | Flutter 基础框架 | 6 | 主题、路由、通用组件、状态层可用 |
| Phase 4 | 核心页面与阅读增强 | 13 | 五个 Tab + 详情 + 阅读增强可用，门禁生效 |
| Phase 4.5 | 社区能力专项研究 | 9 | 能力矩阵与五份规格定稿，授权项清单明确 |
| Phase 5 | 社区能力（账号/编辑/论坛只读） | 15 | 只读能力可用；写入仅在授权后启用 |
| Phase 6 | 测试与发布审查 | 9 | 验收清单全绿，合规审查通过 |

**阶段顺序说明**：Phase 4 是当前优先项，社区能力不得中断核心阅读器开发。
Phase 4.5 的研究结论已产出，但其 9 项任务中 4 项需要账号或站务授权，因此不阻塞 Phase 4。

### 1.1 编号迁移（原 Phase 5 → Phase 4）

原「Phase 5：扩展功能」中的 5 项属阅读增强，已并入 Phase 4，编号迁移如下，
**旧编号 P5-01…P5-05 不再使用**：

| 旧编号 | 任务 | 新编号 |
| --- | --- | --- |
| P5-01 | 已缓存正文全文搜索 | P4-09 |
| P5-02 | 阅读偏好 | P4-10 |
| P5-03 | 分享 | P4-11 |
| P5-04 | 同步诊断页 | P4-12 |
| P5-05 | 标签订阅 | P4-13 |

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
| P3-06 | 本地性能基线采集（启动、首帧、搜索耗时） | P1 | P3-01 | tool | 仅本地记录，不遥测 | 可导出耗时报告 | — | done |

## 4. Phase 4：核心页面与阅读增强

| ID | 任务 | 优先级 | 依赖 | 影响模块 | 范围 | 验收标准 | 测试要求 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P4-01 | 首页（统计、最新发现、最近更新、最近创建、随机、精品/公告）；含首页模块轻量解析器（仅文本/链接） | P0 | P2-07, P3-04 | presentation/home, parser | 按 `PRODUCT_SPEC.md` 第 3 节 | HO-1..HO-5 | widget + 集成测试 | done |
| P4-02 | 探索与搜索结果页（搜索、筛选、范围提示） | P0 | P2-10, P3-04 | presentation/search | 按第 4 节 | EX-1..EX-5 | 查询用例 + UI 测试 | done |
| P4-03 | 词条详情与渲染器（全部块类型、降级、TOC） | P0 | P2-04, P3-04 | presentation/article | 按 `RENDERER_SPEC.md` | RE-1..RE-8 | 黄金样本渲染测试 | done |
| P4-04 | 脚注、来源与授权块、原文入口 | P0 | P4-03 | presentation/article | 第 5.1 节 | 双向跳转、署名完整 | 单/多引用与回跳测试 | done |
| P4-05 | 收藏、历史、已缓存 | P0 | P2-11, P3-03 | presentation/library | 第 7 节 | BM-1..BM-4 | 生命周期测试 | done |
| P4-06 | 动态（创建/编辑/发现/论坛） | P0 | P2-08, P3-04 | presentation/dynamics | 第 6 节 | DY-1..DY-5 | — | done |
| P4-07 | 我的与设置（外观、阅读、缓存、同步、隐私、授权、关于） | P0 | P3-05 | presentation/settings | 第 8 节 | ME-1..ME-5 | — | done |
| P4-08 | 内容门禁 UI（拦截页、解锁流程、列表遮蔽） | P0 | P2-09, P3-04 | presentation | `CONTENT_POLICY.md` 第 3 节 | CP-1..CP-6 | 请求计数断言 | done |
| P4-09 | 已缓存正文全文搜索（含范围提示） | P1 | P4-02 | search, presentation | 仅已缓存词条 | SE-9 通过；UI 明确范围 | — | done |
| P4-10 | 阅读偏好（衬线/黑体、字号、行距、段距） | P1 | P4-03 | presentation | 仅正文 | 200% 字号不截断 | golden 测试 | done |
| P4-11 | 分享（标题 + 链接，不含正文） | P1 | P4-03 | presentation | 系统分享 | 分享内容不含正文 | — | done |
| P4-12 | 同步诊断页（最近结果、失败项、缓存体积） | P2 | P4-07 | presentation | 只读 | 数字真实，非占位 | — | done |
| P4-13 | 标签订阅（仅影响动态筛选，不推送） | P2 | P4-06 | presentation | 本地 | 订阅后动态可选「仅看订阅标签」 | — | done |

### 4.1 Phase 4 完成记录（2026-12-12）

代码与自动化测试全部完成，项目负责人完成四轮人工复验并确认无剩余阻塞性问题；
**Phase 4 于 2026-12-12 阶段验收通过**（结论见 `docs/UAT_PHASE4.md` 第 13 节），任务统一记为 `done`。
未在真机验证的细项（WebView 播放边界、附件 CDN 网络差异）保留「未验证」标注，不因阶段结论改记为通过。

| 任务 | 交付 | 自动化证据 |
| --- | --- | --- |
| P4-01 | 首页五模块、更多→对应动态分类、随机看看、刷新节流与预算下限、离线降级 | core 首页 10 项；app 首页 3 项；`phase4_policy_test` |
| P4-02 | 探索页（搜索、快捷筛选、更多筛选、范围提示）；同维度 OR / 跨维度 AND | core 搜索 34 项；app 搜索 widget 测试 |
| P4-03 | 全部块类型与行内类型渲染 + 目录（TOC）锚点跳转 + 真实图片/长图/图库（ADR 0017）+ 官方视频嵌入（ADR 0018） | 黄金样本 8 项；`article_renderer_test`；`article_media_test`；`video_embed_test`；`article_navigation_test` |
| P4-04 | 脚注弹层预览 + 文末定位/返回引用、来源与授权、创建/编辑署名、原文入口 | `article_navigation_test` 4 项 |
| P4-05 | 收藏 / 历史 / 已缓存三段；受限收藏只显示标题与「受限内容」标记 | app 页面测试；core 生命周期测试 |
| P4-06 | 动态四段（创建/编辑/发现/论坛）；论坛分段按需请求；状态变化历史不可用说明 | core RSS 2 项；app 页面测试 |
| P4-07 | 设置：外观、字号、行距、标签订阅、隐私、诊断、关于 | app 设置测试 |
| P4-08 | 受限拦截页、列表遮蔽、无解锁通道（按内容政策） | 请求计数与受限断言 |
| P4-09 | 已缓存正文参与搜索 + 范围提示 | core 搜索 SE-9 |
| P4-10 | 字体、字号、行距（1.5/1.75/2.05）、正文与标题同步缩放 | 设置读写与渲染参数；`reading_typography_test` |
| P4-11 | 系统分享（标题 + 原文链接，不含正文） | `phase4_policy_test` 分享文本断言；真机待验 |
| P4-12 | 同步诊断页（真实计数、结果、变更/失败数、额度、体积） | app 页面测试 |
| P4-13 | 标签订阅 + 动态「仅看订阅标签」 | `phase4_policy_test` 订阅筛选断言 |

- Phase 3 遗留：预算按实际请求计费（重试同样计费，ADR 0009 保持）；断网不重试、超时 1 次、
  5xx/429 最多 2 次。
- **网络分类**：设备离线（`NetworkUnavailableError`）才显示离线条；
  超时（`timeout`）、连接失败（`connection_failed`）、站点故障（`http_5xx`）、
  预算耗尽（`budget_exhausted`）分别提示，互不冒充。
- **缓存淘汰**：正文落库后按设置上限 LRU 淘汰，收藏词豁免；修改上限立即淘汰；
  清理后 VACUUM 并展示释放体积。
- **阅读位置**：应用会话内保存滚动偏移，返回词条时恢复；进程重启不恢复（避免跨会话误读进度）。
- **未完成**：Android 真机验收与截图（当前无设备）。
- 新增依赖：`share_plus`（原生插件，最终 APK 构建已验证）。

## 5. Phase 4.5：社区能力专项研究

> 只做公开资料研究、匿名低频只读验证与合成数据测试；不登录、不写入。
> 结论见 `docs/COMMUNITY_RESEARCH.md`，规格见 `docs/AUTH_SPEC.md`、`docs/EDITOR_SPEC.md`、`docs/FORUM_SPEC.md`、`docs/USER_PROFILE_SPEC.md`。

| ID | 任务 | 优先级 | 依赖 | 范围 | 验收标准 | 状态 |
| --- | --- | --- | --- | --- | --- | --- |
| P4R-01 | 官方 XML-RPC 现行方法清单、认证方式、限额、已删除方法 | P0 | — | `wikidot.com/doc:api`、`developer.wikidot.com/doc:api` | 方法与参数逐项记录，标注「无冲突参数」「无论坛写入」 | done |
| P4R-02 | 计划与 API 可用性（Free / Pro / Community、站点开关） | P0 | P4R-01 | `wikidot.com/plans`、developer「I want API access」 | 明确两个独立门槛，写入能力矩阵 | done |
| P4R-03 | 公开用户资料与成员名单实测 | P0 | — | `doc:users`、members module、`/system:members`、用户主页 | 字段清单 + 头像缺失结论 | done |
| P4R-04 | 论坛结构、分页、排序、置顶、RSS 实测 | P0 | — | `/forum:start`、板块页、主题页 | 板块 13 个、20 主题/页、201 页、`#post-` 锚点 | done |
| P4R-05 | 站规、标签权限、编辑保护、创建流程、提醒机制 | P0 | — | `guide:article`、`guide:tags`、`guide:site-rules`、`guide:getting-start`、`guide:notification` | 站务标签只读、编辑保护、起草中上限、Notifier 走私信 | done |
| P4R-06 | 五态能力矩阵与五份规格定稿 | P0 | P4R-01..05 | 全部社区能力 | 每项能落到 `API`/`PUB`/`ACCT`/`AUTH`/`NONE` 之一 | done |
| P4R-07 | 账号级验证：免费 Key、只读/读写 Key、`get_one` 字段与体积 | P0 | P4R-01 | 真实 Wikidot 账号 | 记录可复现命令与返回；不写入 | blocked（需账号授权） |
| P4R-08 | 站务授权确认：API access、写入许可、讨论区授权、用户资料展示 | P0 | P4R-02 | 站务沟通 | 书面答复或明确「未答复按最保守执行」 | blocked（需站务授权） |
| P4R-09 | 沙盒写入行为：冲突、编辑保护、无权限、超时的错误形状 | P0 | P4R-07, P4R-08 | 许可的测试 Wiki | 每种错误有可复现记录与映射表 | blocked（需测试 Wiki） |
| P4R-10 | 头像与用户引用结构复核（官方头像体系、四处页面 DOM、成员分页） | P0 | P4R-03 | `more:explore-features`、`doc-wiki-syntax:users`、词条/成员/论坛/主页原始 HTML | 确认头像 URL 模式、Karma 图形、默认头像与站点开关；纠正首版错误结论 | done |

出口条件：P4R-01..06 完成即视为研究阶段结束；P4R-07..09 不阻塞 Phase 4，但阻塞 Phase 5 的写能力。

## 6. Phase 5：社区能力

> 只读能力（P5-01..04）不依赖凭据，可先做；账号与写能力（P5-05..14）必须等 Phase 4.5 的授权项。
> 能力分层见 `docs/COMMUNITY_RESEARCH.md` 3.8：A 匿名阅读 / B 官方网页入口（P5-15）/ C API Key 集成 / D 未来认证。
> Phase 4 完成后优先做 P5-01、P5-02、P5-03（用户主页、真实头像、原生论坛阅读），再做 B 层入口。
> 任何任务开始前先核对 `docs/COMMUNITY_RESEARCH.md` 第 3 节状态，`NONE` 的能力不得实现。

| ID | 任务 | 优先级 | 依赖 | 影响模块 | 范围 | 验收标准 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| P5-01 | 词条讨论区只读（入口、嵌套回复、分页） | P1 | P4-03 | data/forum, presentation | `FORUM_SPEC` 第 4.3 节 | FR-1、FR-4、FR-7 | code_done |
| P5-02 | 站点论坛只读（板块、主题列表、分页、置顶；排序切换未验证，暂不提供） | P1 | P5-01 | data/forum, presentation | `FORUM_SPEC` 第 2、4 节 | FR-1..FR-3、FR-9 | code_done |
| P5-03 | 用户资料只读 + 用户名可点击 + 头像占位 | P1 | P4-03 | data/profile, presentation | `USER_PROFILE_SPEC` 第 4 节 | UP-1..UP-4、UP-6..UP-7 | code_done |
| P5-04 | 举报入口与提醒机制适配（外链、文案） | P2 | P5-02 | presentation | `FORUM_SPEC` 第 7 节 | 无伪造按钮；文案与站规一致 | code_done |
| P5-05 | XML-RPC 客户端与凭据存储（Keystore） | P0 | P4R-07 | data/auth, remote | `AUTH_SPEC` 第 2、3 节 | AU-2、AU-9、AU-10 | blocked |
| P5-06 | 账号会话：登录/登出/切换/失效/私有分区 | P0 | P5-05 | data/auth | `AUTH_SPEC` 第 4、5 节 | AU-3..AU-7 | blocked |
| P5-07 | 源码只读查看（`get_one.content`） | P1 | P5-06, P4-03 | data/editor, presentation | `EDITOR_SPEC` 第 3 节 | ED-1、ED-2 | blocked |
| P5-08 | 源码编辑器与本地草稿 | P1 | P5-07 | data/editor, presentation | `EDITOR_SPEC` 第 4、9 节 | ED-11 | blocked |
| P5-09 | 本地预览与行级差异 | P1 | P5-08 | core/editor | `EDITOR_SPEC` 4.2、4.3 | ED-10 | blocked（依赖 P5-08） |
| P5-10 | 冲突检测、提交协议与超时不确定态 | P0 | P5-08, P4R-09 | data/editor | `EDITOR_SPEC` 第 6 节 | ED-3..ED-5 | blocked |
| P5-11 | 创建词条（`save_mode=create`） | P1 | P5-10 | data/editor, presentation | `EDITOR_SPEC` 第 8 节 | ED-9 | blocked |
| P5-12 | 标签工具（读改写、站务标签只读、新标签拦截） | P1 | P5-07 | data/editor | `EDITOR_SPEC` 第 7 节 | ED-6..ED-8 | blocked |
| P5-13 | 原生论坛写入（发帖/回复/编辑帖子） | — | — | — | ADR 0015 | **暂缓**：等平台受支持接口或明确授权；解冻时新增 ADR | deferred |
| P5-14 | 写入审计与本地诊断（不含正文与凭据） | P2 | P5-10 | data/editor | `AUTH_SPEC` 第 7 节 | 审计记录可导出且无敏感字段 | blocked |
| P5-15 | 官方网页操作入口（Chrome Custom Tabs：登录/编辑/标签/发帖/举报） | P1 | P4-03 | presentation, platform | `AUTH_SPEC` 1.2、`FORUM_SPEC` 6.1、ADR 0016 | AU-11..AU-13、FR-6、FR-11..FR-13 | code_done |

### 6.1 Phase 5 完成记录（2026-12-12，只读与 B 层）

| 任务 | 交付 | 自动化证据 | 状态 |
| --- | --- | --- | --- |
| P5-01 | 词条页讨论入口（`#discuss-button`）+ 原生主题只读；点击才请求 | `community_parser_test` 讨论入口；`community_pages_test` 词条→主题 | code_done |
| P5-02 | 论坛首页 / 板块（20 主题/页、分页、置顶标识）/ 主题全部帖子；刷新与 10 分钟缓存 | `community_parser_test` 16 项；`community_service_test` 7 项；`community_pages_test` 4 项 | code_done |
| P5-03 | `UserReference`/`UserProfile`、真实头像与首字母占位、公开资料页、可复用 `UserMention`；词条署名 / 正文提及 / 帖子作者 / 动态编辑者均可点击 | 同上；`user_profile` UI 断言不泄露真实姓名/网站 | code_done |
| P5-04 | 主题菜单「站规」「联系站务」；无伪造举报按钮；入口文案与站规一致 | `community_pages_test` 菜单断言 | code_done |
| P5-15 | 设置页官方登录入口；词条「编辑这个词条」；主题「在浏览器中回复」；板块「发新主题」；打开前域名确认 | `community_pages_test` 对话框与路由断言 | code_done（Custom Tabs 真机待验） |

- 实测修订：主题页无分页、帖子平铺；`/sort/start` 与分页的组合未验证，排序切换不提供半可用开关；成员列表第一页 108 人；用户主页贡献为站点内部 AJAX，
  不调用未公开接口，贡献区块在 C 层可用前隐藏（`FORUM_SPEC` 第 11 节、`USER_PROFILE_SPEC` 第 9 节）。
- 新增文件：`packages/lmwiki_core/lib/src/community/*`、`models/community.dart`、
  `parser/community_html_parser.dart`、`parser/user_reference_dom.dart`；
  `apps/lmwiki_app/lib/features/community/*`。
- 域名：`www.wikidot.com` 仅 `/user:info/*` 与 `/avatar.php`；主站仅 `/forum/*` 与 `/system:members`（ADR 0019）。
- 未验证：Android 真机上的论坛滚动与长主题、Custom Tabs 返回、头像加载与离线快照。
- 阻塞：P5-05..P5-08、P5-10..P5-12、P5-14 需账号/站点授权；P5-09 依赖 P5-08；P5-13 保持 `deferred`。

## 7. Phase 6：测试与发布审查

| ID | 任务 | 优先级 | 依赖 | 影响模块 | 范围 | 验收标准 | 测试要求 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P6-01 | 单元与集成测试补齐（解析、同步、搜索、分级、认证、编辑、论坛） | P0 | P2、P4、P5 | test | 全量 | 关键路径覆盖率 ≥80% | — | pending |
| P6-02 | 真机性能测量（启动、首屏、滚动、搜索、同步、编辑器） | P0 | P4 | 全端 | Android 为主（iOS 按 ADR 0010 延期） | 达到 `ARCHITECTURE.md` 第 9 节预算 | — | pending |
| P6-03 | 无障碍审查（对比度、焦点、读屏、200% 字号） | P0 | P4 | presentation | 全站 | `DESIGN_SYSTEM.md` 第 6 节全过 | 手工 + 自动化 | pending |
| P6-04 | 内容合规审查（分级、授权、署名、日志、夹具） | P0 | P4 | 全站 | 全量 | `CONTENT_POLICY.md` 第 10 节全过 | 清单核对 | pending |
| P6-05 | 发布材料（非官方声明、隐私说明、第三方许可清单） | P0 | P6-04 | 文档 | 商店与关于页 | 无「官方」措辞 | 人工复核 | pending |
| P6-06 | 发布审查（崩溃率、体积、权限、深链） | P0 | P6-01..P6-05 | 发布 | — | 无阻塞问题 | — | pending |
| P6-07 | 凭据与写入安全审查（密钥落点、日志、备份、重试策略） | P0 | P5-06、P5-10 | 全站 | 凭据与写路径 | `AUTH_SPEC` AU-1..AU-10、`CONTENT_POLICY` CP-8..CP-10 全过 | 代码检索 + 请求计数断言 | pending |
| P6-08 | 社区功能合规审查（用户资料、讨论内容、论坛只读口径） | P0 | P5-03、P5-02 | 全站 | 社区只读面 | 无用户资料落库、无论坛写入、文案如实 | 清单核对 | pending |
| P6-09 | 授权前的能力开关验证（未授权时功能完全不可见） | P0 | P5-05 | 全站 | 社区能力 | 关闭开关后与匿名阅读路径一致 | 开关矩阵测试 | pending |

### 7.1 Phase 6 backlog（Phase 4 非阻塞遗留）

> 来源：`docs/CHECKLIST.md` 10.4 与 `docs/UAT_PHASE4.md`。这些项不影响 Phase 4 阶段结论，
> 也不阻塞 Phase 5；在 Phase 6 统一评估，不提前扩大范围。

| ID | 项 | 现状 | 处理阶段 |
| --- | --- | --- | --- |
| B-01 | Android 外部 `intent-filter` 深链唤起 | 未配置；`sanitizeDeepLink` 已有单元测试 | Phase 6 |
| B-02 | 分享面板真机目标应用核验 | 分享文本已断言，未在真机逐目标验证 | Phase 6 |
| B-03 | 关于页反馈入口与第三方组件许可清单 | 缺少公开仓库地址与协议文本 | Phase 6（P6-05） |
| B-04 | 图片离线保存 | 受附件授权阻塞（ADR 0017），只做在线展示 | Phase 6 评估 |
| B-05 | 阅读位置跨进程恢复 | 只在应用会话内保存，避免跨会话误读进度 | Phase 6 评估 |
| B-06 | 首页缓存跨重启持久化 | 当前为应用内缓存 | Phase 6 评估 |
| B-07 | 折叠块默认展开、图片加载策略开关 | 规格未要求，未放置无效开关 | Phase 6 评估 |
| B-08 | WebView 播放的真机边界（全屏旋转、后台暂停、TalkBack） | 未验证 | Phase 6（P6-02/P6-03） |
| B-09 | 附件 CDN 在开发网络的连接重置 | 开发机网络限制，非代码结论 | Phase 6（真机网络） |

## 8. 依赖关系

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
P4-02 → P4-09
P4-03 → P4-10 / P4-11
P4-07 → P4-12
P4-06 → P4-13

P4R-01 → P4R-02 → P4R-08
P4R-01..05 → P4R-06
P4R-01 → P4R-07 → P4R-09
P4R-08 → P4R-09

P4-03 → P5-01 → P5-02 → P5-04
P4-03 → P5-03
P4-03 → P5-15 → P5-04
P4R-07 → P5-05 → P5-06 → P5-07 → P5-08 → P5-10 → P5-11
P5-08 → P5-09
P5-07 → P5-12
P5-10 → P5-14
P5-06 → P6-07；P5-10 → P6-07
```

无循环依赖：Phase 4 只依赖 Phase 2/3；Phase 5 只依赖 Phase 4 与 Phase 4.5；P5-13 为 `deferred`，不进入依赖图。

## 9. 阻塞与待授权

| 项 | 影响任务 | 处理 |
| --- | --- | --- |
| 站务对非官方客户端的确认 | P6-05 | 未答复按最保守文案执行，不阻塞开发 |
| 附件逐项授权 | 无（只外链） | 不阻塞 |
| 重命名后 pageId 不变的验证 | P2-02 的假设 | Phase 2 已实现静态提取与回填；重命名不变性仍未直接观测，合并只允许同 pageId |
| 讨论区内容授权 | P5-01、P6-08 | 只读展示 + 原文入口；未答复时不做缓存与索引 |
| 全站离线包 | 无（不做） | 不阻塞 |
| **免费账号能否取得 API Key** | P4R-07、P5-05 | 需真实账号；未验证前账号功能不可见 |
| **本站是否开启 API access** | P4R-08、P5-05..P5-14 | 需站务确认；未开启则所有写能力保持 `blocked` |
| **是否允许客户端提交编辑与标签** | P5-10..P5-12 | 需站务授权；未授权前只做源码只读与草稿 |
| **写入错误形状（冲突/保护/无权限/超时）** | P4R-09、P5-10 | 需许可的测试 Wiki |
| **论坛原生写入** | P5-13 | 无受支持接口，标记 `deferred`（暂缓，非永久放弃）；V1 用 B 层官方网页入口覆盖；平台开放接口后解冻 |
| **浏览器入口真机验证** | P5-15 | 不需要授权，但未在 Android 真机验证前不得宣称「网页入口可用」 |

## 10. 范围冻结

### 10.1 V1.0（阅读层）

- **必须完成**：P2 全部 P0、P3 全部 P0、P4-01..P4-08、P4-09/P4-10/P4-11、P6-01..P6-06。
- **可选**：P2-12、P3-06、P4-12、P4-13。
- **明确不做**：见 `docs/PRODUCT_SPEC.md` 9.2。

### 10.2 社区层（V1.x）

- **前置**：无。第一批不依赖任何凭据或授权。
- **第一批（不依赖认证，Phase 4 完成后立即开始）**：P5-01、P5-02、P5-03
  （原生论坛与讨论区阅读、用户主页、真实头像与用户名引用）。
- **第二批（B 层官方网页入口）**：P5-15、P5-04（登录/编辑/标签/发帖/举报都在官方页面完成）。
- **第三批（C 层，需账号与站点授权）**：P5-05..P5-07、P5-09（凭据、会话、源码只读、本地预览）。
- **第四批（写入，需测试 Wiki 与站务授权）**：P5-08、P5-10..P5-12、P5-14。
- **暂缓**：P5-13（原生论坛写入），解冻条件为平台提供受支持接口或明确授权。
- **不做**：私信、通知、附件上传、页面删除/归档、抓包复刻。
- **发布门槛**：P6-07、P6-08、P6-09 全过。

## 11. Phase 5.1：产品重设计与协作能力（2026-12-12）

> 任务书：`docs/PHASE5_1_BRIEF.md`；验收：`docs/UAT_PHASE5.md`。
> 本轮先设计、再做可实施功能；正式 UI 迁移等待负责人选择原型方向。

| ID | 任务 | 优先级 | 依赖 | 验收 | 状态 |
| --- | --- | --- | --- | --- | --- |
| P5.1-01 | 整理 Phase 5 人工验收（54/75）与负责人反馈 | P0 | — | `UAT_PHASE5.md` 记录，不把未勾选全判 Bug | done |
| P5.1-02 | 修复已确认问题：通告点击、脚注编号、作者置顶、操作入口、冗余文案 | P0 | P5.1-01 | 行为测试 + Widget 测试 | code_done |
| P5.1-03 | 官方网页协作容器 PoC（应用内登录/会话/回复/编辑/发新主题） | P0 | P5.1-01 | 受控 WebView、域名白名单、无 Bridge/Cookie 导出；真机待验 | code_done |
| P5.1-04 | 本地编辑器（手动源码、草稿、恢复、差异、安全预览） | P1 | — | 本地测试；无发布按钮；服务端能力仍 blocked | code_done |
| P5.1-05 | 展示层技术路线评估（Flutter / Web-first / Hybrid） | P0 | P5.1-06 | `UI_TECH_EVALUATION.md` + 推荐 | done |
| P5.1-06 | 三套可运行高保真原型（7 屏、明暗、长标题、状态） | P0 | P5.1-05 | 负责人选定 C+，见 `DESIGN_PROTOTYPES.md` | done |
| P5.1-07 | Direction C+ 正式展示层迁移（全部页面、明暗、组件库） | P0 | P5.1-06 | `flutter analyze` 0 issue；app/core 全量测试；412×915 正式截图；Phase 4/5 回归；真机退回修复（P0 官方容器生命周期、P1 预算降级与设计还原） | 修复完成，待真机复验（P5.1-08） |
| P5.1-08 | 真机验证官方容器、账号会话与修复项 | P0 | P5.1-03/04/07 | Android 人工验收 | pending |

## 12. Phase 5.2：Skill-driven 产品精修（2026-12-13）

> 任务书：负责人 Phase 5.2 长指令；开发分支 `phase5.2/skill-driven-refinement`；
> 稳定基线 `main` = `9893daa`。不进入 Phase 6。

| ID | 任务 | 优先级 | 依赖 | 验收 | 状态 |
| --- | --- | --- | --- | --- | --- |
| P5.2-01 | 安装并审查 Impeccable / Flutter Custom Design System / UI-UX Pro Max / Mobile App UX Auditor | P0 | — | 来源、提交、许可、路径、读取规则与影响记录在 `docs/SKILLS.md` | done |
| P5.2-02 | 登录入口改为官方 `login__LoginPopupScreen?originSiteId=4979479`；`/account/settings` 只作设置入口 | P0 | — | URL/表单字段取证；`official_web_test`；真机真实登录仍待验 | code_done |
| P5.2-03 | 头像 CDN 重定向白名单（仅 `avatar.php` → Wikidot CloudFront） | P0 | — | `media_policy_test`；官方头像 302→200 PNG 取证 | code_done |
| P5.2-04 | 正文图片统一排查：URL、DNS/TLS、错误分类、浏览器降级 | P0 | — | 确认 wdfiles 在当前网络被重置；不放宽白名单；错误分类与重试/外链 | code_done（真实图片受网络限制未验证） |
| P5.2-05 | 首页设计改造：统计条、单焦点发现、媒体类型圆标、错误态 | P1 | P5.2-01 | 实际 Flutter 截图明暗 + 新旧并排 | code_done |
| P5.2-06 | 词条详情改造：作者面板、整宽操作栏、首段层级、长标题/无图回归 | P1 | P5.2-01 | `19_article_dark`、`21_article_long_title` 等截图 | code_done |
| P5.2-07 | 社区动态改造：「正在讨论」真实脉搏、事件图标、右对齐日期列 | P1 | P5.2-01 | `08_activity`、`20_activity_dark` 截图 | code_done |
| P5.2-08 | 无障碍与语义：搜索语义、正文/查看器图片语义 | P2 | P5.2-01 | Mobile Auditor triage + 代码 | done |
| P5.2-09 | 全量回归、analyze、截图、APK | P0 | P5.2-02..08 | core/app 测试全过；APK 构建 | done（真机验收未做） |
| P5.2-10 | 私有 GitHub 仓库、全历史安全审计与首次推送 | P0 | P5.2-09 | 仓库 Private、分支/标签同步、审计记录 | in_progress |
| P5.2-11 | Android 真机复验：登录、头像、正文图片、三页视觉与新图标 | P0 | P5.2-09 | 负责人人工验收 | pending |

### 12.1 Phase 5.2 第二轮反馈修复（2026-12-13）

| ID | 任务 | 优先级 | 验收 | 状态 |
| --- | --- | --- | --- | --- |
| P5.2-12 | 正文字重根因与默认黑体；宋体保留常规字重；标题/章节/引用层级 | P0 | 字体 face 取证；`reading_typography_test` | done |
| P5.2-13 | 最新发现按日期倒序，跨年与缺失日期不推断 | P0 | `home_adapter_test` 跨年用例；首页焦点 | done |
| P5.2-14 | 探索页本地浏览：随机、最近搜索、订阅标签、类型/状态/年代 | P0 | `browse_controller` + `search_reading_test`；无上游请求 | done |
| P5.2-15 | 设计一致性：收藏图标、媒体图标去重、搜索/筛选、作者/操作栏、破坏性确认 | P1 | 截图与 Widget 测试 | done |
| P5.2-16 | 媒体诊断分类（头像/正文、重定向、网络、超时、策略、解码） | P1 | `media_loader_test` + 诊断页 | done |
| P5.2-17 | 截图目录 before/current/compare 与夹具声明 | P1 | `phase5_2/README.md`；历史 `ux/` 不再作为当前 | done |
| P5.2-18 | 签名/applicationId 兼容检查、回归、APK、提交推送 | P0 | 证书一致；测试全过；远程分支更新 | done |
| P5.2-19 | Android 真机复验登录、头像、正文图片、探索与三页视觉 | P0 | 负责人人工验收 | pending |

## 13. Phase 5.3：功能完善、缓存一致性与产品质量（2026-12-13）

分支 `phase5.3/product-quality`，基线 `fa3587b`。

| ID | 任务 | 优先级 | 验收 | 状态 |
| --- | --- | --- | --- | --- |
| P5.3-01 | 官方网页会话状态机、登录返回、重启复验与退出流程 | P0 | `official_session_test`、`official_web_page_test`；真机待验 | done |
| P5.3-02 | 网页打开方式（内置 / Custom Tabs / 外部）与浏览器选择 | P1 | 设置持久化、包名校验、MethodChannel；真机待验 | done |
| P5.3-03 | 词条缓存先读后验、修订检测、编辑后返回与失效 | P0 | `sync_test` 缓存验证组、迁移测试 | done |
| P5.3-04 | 每日请求限制可关闭，保留频率与 429 保护 | P1 | `sync_test` 预算开关、诊断页 | done |
| P5.3-05 | 站内链接分类与全站通告原生页 | P1 | `site_link_test`、真实 notice:56/55 | done |
| P5.3-06 | 论坛嵌套回复解析、父子关系与阅读结构 | P0 | 21 帖夹具、`community_parser_test` | done |
| P5.3-07 | 用户主页公开资料补全与布局 | P1 | 解析/Widget 测试；贡献数据如实隐藏 | done |
| P5.3-08 | 多语言字体回退（拉丁/越南语子集） | P0 | 字体覆盖与渲染测试 | done |
| P5.3-09 | APK 体积分析与 ABI 拆分 | P1 | Universal 67.2 MB；ARM64 23.0 MB | done |
| P5.3-10 | 首页/探索/社区/我的局部 UI 精修 | P1 | `phase5_3/current` 截图 | done |
| P5.3-11 | 原站 Logo 调查与授权确认 | P1 | 矢量已定位；无书面许可，暂不替换 | blocked |
| P5.3-12 | 真机验收：登录、浏览器、缓存更新、嵌套回复、字体、图片 | P0 | 负责人人工验收 | pending |

## 14. Phase 5.4：客户端完善与后台准备（2026-12-13）

分支 `phase5.4/client-polish`，基线 `ab1227e`。

### 14.1 Phase 5.4.0 持久化上下文

| ID | 任务 | 状态 |
| --- | --- | --- |
| P5.4-00 | AGENTS.md 强制阅读、PROJECT_STATE、USER_FEEDBACK、PRODUCT、MOTION/PERFORMANCE/NETWORK/PRIVACY/ADMIN、CHANGELOG | done |
| P5.4-01 | 项目状态审计与旧反馈归档 | done |

### 14.2 Phase 5.4.1 账号、主页、网络与路由

| ID | 任务 | 优先级 | 验收 | 实现 |
| --- | --- | --- | --- | --- |
| P5.4-02 | AUTH-05 当前账号用户名/头像识别与诊断 | P0 | 真实登录后显示身份；无法识别时明确降级 | done（真机待验） |
| P5.4-03 | AUTH-06 个人中心文案与真实头像 | P1 | 删除技术说明，迁诊断/帮助 | done（真机待验） |
| P5.4-04 | PROFILE-01 用户主页重组、Karma 本地化、隐私说明迁移 | P1 | 去重、隐藏缺失、截图 | done（真机待验） |
| P5.4-05 | NETDIAG-01 EndpointRegistry 与网络诊断页 | P1 | 真实 DNS/TCP/TLS/HTTP/TTFB | done（真机待验） |
| P5.4-06 | NAV-02 首页更多入口分类路由 | P1 | 标题/筛选正确，返回保留位置 | done（原站列表；原生适配器待做） |
| P5.4-07 | EXIT-01 一级页退出确认与 WebView 历史 | P1 | 返回手势/按键 | done（真机待验） |
| P5.4-08 | STATE-01 全局状态保持 | P1 | 切页/旋转/主题不重复请求 | done（真机待验） |
| P5.4-09 | FEED-01/02 社区图标语义化、RSS 去重聚合 | P1 | 真实头像/媒体图标、真实帖子 ID | done（真机待验） |
| P5.4-10 | BRAND-02 开发者署名 BillWGong | P2 | 关于/README/元数据 | done（真机待验） |

### 14.3 Phase 5.4.2 动效与性能

| ID | 任务 | 优先级 | 验收 | 实现 |
| --- | --- | --- | --- | --- |
| P5.4-11 | MotionConfig/MotionTokens 与主要转场 | P1 | 搜索共享元素、列表/详情、图片、头像 | 部分完成（图片共享元素已做；搜索/标题/头像待后续） |
| P5.4-12 | PerformanceProfile 与六种模式 | P1 | 自动识别、手动开关、减少动态 | done（真机待验） |
| P5.4-13 | 动效/性能测试与降级 | P1 | 无掉帧回归、无重复请求 | 部分完成（自动化已加；真机帧采样待验） |

### 14.4 Phase 5.4.3 阅读、搜索、分享、离线、设置

| ID | 任务 | 优先级 | 验收 | 实现 |
| --- | --- | --- | --- | --- |
| P5.4-14 | READER-01/02 标题字重、工具栏、进度、返回顶部、正文搜索、修订信息 | P1 | 阅读截图与交互 | 部分完成（字重/顶栏/进度/返回顶部；正文搜索与版本历史待后续） |
| P5.4-15 | MEDIA-01 图库原文比例、共享元素、视频状态 | P0 | 证据不裁剪 | done（图库原比例；真机待验） |
| P5.4-16 | SEARCH-02（原 SEARCH-01 重编号）建议、高亮、简繁/越南语归一化 | P1 | 搜索测试 | 部分完成（命中高亮与越南语去变音符已由 P0 SEARCH-01 补齐；建议与简繁归一化待后续） |
| P5.4-17 | SHARE-01 分享卡片、接收 Wikidot URL | P2 | Deep Link 校验 | 部分完成（分享/复制链接、深链接回流；分享卡片待后续） |
| P5.4-18 | OFFLINE-01 主动离线与分类管理 | P1 | 不被普通清理删除 | — |
| P5.4-19 | APK-01/STORAGE-01 体积与 100MB 数据排查 | P0 | 分类占用、可回收空间 | 部分完成（存储分类与临时清理；体积分析待做） |
| P5.4-20 | SETTINGS-01 设置分级 | P1 | 外观/阅读/性能/网页/网络/存储/通知/实验/高级/关于 | done（真机待验） |

### 14.5 Phase 5.4.4 横屏与回归

| ID | 任务 | 优先级 | 验收 | 实现 |
| --- | --- | --- | --- | --- |
| P5.4-21 | LANDSCAPE-01 实验横屏与响应式 | P2 | 双栏、状态保持、安全区 | done（宽屏侧栏；逐页双栏待后续） |
| P5.4-22 | 全量回归、截图、APK、推送 | P0 | 真机待负责人 | 进行中 |

### 14.6 Phase 5.5 后台

| ID | 任务 | 状态 |
| --- | --- | --- |
| P5.5-01 | FastAPI/SQLite 服务骨架、管理端登录 | done（令牌登录） |
| P5.5-02 | Banner/公告/配置 API 与客户端只读对接 | 部分完成（API、管理端与部署已做；客户端读取远程配置待做） |
| P5.5-03 | 版本管理、反馈、统计与访问控制 | 部分完成（设备/登录/词条统计已做；版本管理、反馈与细粒度访问控制待做） |
| P5.5-04 | 本地端到端测试、安全审计 | 部分完成（pytest 8 项、管理端构建；安全审计待做） |
| P5.5-05 | 宝塔部署与 HTTPS | done（`lmwikiapp.lz-s.cn`，systemd + certbot 自动续期） |
| P5.5-06 | 隐私政策同意、统计开关与匿名标识重置 | done（首次启动选择、`/settings/privacy`；ADR 0031） |
| P5.5-07 | 客户端事件上报（启动、前台、词条打开、登录） | done（HTTPS 批量、失败冷却、内存队列） |
| P5.5-08 | 后台登录用户、DAU/WAU/MAU、词条打开趋势与排行 | done（`GET /api/v1/admin/stats` 与管理端仪表盘） |

### 14.7 Phase 5.4 真机复验热修复（快速修复，不扩展阶段）

| ID | 任务 | 优先级 | 状态 |
| --- | --- | --- | --- |
| P5.4-23 | AUTH-07 冷启动身份恢复、静默复验与超时 | P0 | done（真机待验） |
| P5.4-24 | FORUM-02 讨论区时间显示到时分 | P1 | done（真机待验） |
| P5.4-25 | FORUM-03 零评论讨论区空状态与发起讨论 | P1 | done（真机待验） |
| P5.4-26 | PROFILE-06 Karma 统一组件 | P2 | done（中性图标；原版动态图标受规则阻塞） |
| P5.4-27 | BRAND-03 品牌图标替换 | P1 | blocked（品牌书面授权未确认；SVG 已定位，未打包） |

回归证据（2026-12-13）：`official_session_test`、`session_probe_test`、`session_restore_test`、
`time_labels_test`、`karma_badge_test`、`community_parser_test`（含真实零评论夹具）、
`community_pages_test`；`flutter analyze` 与 `dart analyze` 均为 0 issue。
真机验收仍由负责人完成，上述状态不等同于验收通过。

### 14.8 SEARCH-01 P0 搜索缺陷专项（2026-12-19）

> 关联：`docs/USER_FEEDBACK.md` 第 5 节、`docs/adr/0032-search-unicode-policy-and-freshness.md`、
> `research/reports/11_search_audit.json`。提交 `b45c586`（修复实现与测试）。

| ID | 任务 | 优先级 | 验收 | 状态 |
| --- | --- | --- | --- | --- |
| P5.4-28 | SEARCH-01 根因排查：上游 `/all:all`、本地 DB、FTS5 候选、内容分级与归档命名空间取证 | P0 | `11_search_audit.json`；真实 1315 条语料复现 | done |
| P5.4-29 | 受限词条按 `CONTENT_POLICY` 3.2 对齐搜索边界（标题/标签命中、受限标记、无摘要/正文命中，正文 FTS 强制 normal） | P0 | `search_test.dart`、`search_reading_test.dart`（受限搜索展示与拦截页） | done |
| P5.4-30 | 标题 LIKE 子串回退（转义 + 参数绑定）、去符号压紧、slug 匹配、空格分段 AND；标题层优先于正文 | P0 | `search_search01_test.dart`（6 条回归 + 抽样 + 注入/通配符） | done |
| P5.4-31 | Unicode 分词与 `unicode61 remove_diacritics 2`（越南语）；schema v4 自动重建搜索索引并保留用户数据 | P0 | `search_migration_test.dart`（v1/v3→v4）、`database_test.dart` | done |
| P5.4-32 | 索引过期（>24h）后台全量刷新、搜索零结果自动重搜与「更新词条目录」主动刷新；零结果文案限定本地索引 | P1 | `search_reading_test.dart`（主动更新目录并重搜）、`search_search01_test.dart` | done |
| P5.4-33 | 真实语料性能与回归报告、ARM64 Release APK、文档更新 | P0 | 性能中位 1.3ms；`research/reports/11_search_audit.json`；正式发行 `v0.1.1` `lmwiki-0.1.1-arm64.apk`（versionCode 2004） | done（真机待验收） |
| P5.4-34 | SEARCH-01 真机人工验收（搜索「鲤鱼」、受限提示、拦截页、索引更新入口） | P0 | 负责人 Android 真机验收；`adb install -r` 保留用户数据 | pending |

归档记录展示策略本轮只做研究：`deleted:` / `deleted-info:` 不进入索引与搜索，
站内链接交官方网页；归档独立索引/展示列表需另立任务与 ADR，未实现。

## 15. Phase 5.6 应用内更新（正式发行 v0.2.0）

> 关联：`docs/adr/0033-in-app-update-and-signed-release-manifest.md`、
> `docs/adr/0034-release-version-numbering.md`、`docs/ADMIN_SYSTEM.md` §4.5。
> 内部 Phase 5.6 仅用于任务台账，不对外作为发行版本号。

| ID | 任务 | 优先级 | 验收 | 状态 |
| --- | --- | --- | --- | --- |
| P5.6-01 | 后台版本发布管理：`releases` 表、草稿/发布/撤回、APK 上传自动解析元数据与 SHA-256、可信 HTTPS 地址配置 | P0 | `services/lmwiki_server/tests/test_releases.py`、管理端「版本发布」构建通过 | done |
| P5.6-02 | 公开版本检查 API：无登录、无安装标识、不依赖统计；按渠道/ABI/versionCode 返回且拒绝降级 | P0 | `test_releases.py`（公开接口、渠道、撤回、无统计写入） | done |
| P5.6-03 | 版本清单独立 Ed25519 签名与客户端内置公钥验签；私钥只存服务器、不进 Git | P0 | `test_releases.py`、`update_service_test.dart`（篡改/错误公钥拒绝） | done |
| P5.6-04 | 客户端更新检查：启动非阻塞、24h 节流、设置页「检查更新」、versionCode 比较、异步设置竞争防护 | P0 | `update_controller_test.dart`、`update_ui_test.dart`、`settings_flow_test.dart` | done |
| P5.6-05 | 更新弹窗与页面：C+ 设计体系、稍后/跳过/恢复、下载进度/取消/重试、更新日志纯文本渲染 | P0 | `update_ui_test.dart` | done |
| P5.6-06 | 下载与安装校验：HTTPS 重定向校验、大小/SHA-256/ABI/包名/versionCode/签名兼容性、FileProvider 系统安装器、安装权限与取消处理、清理旧包并保留数据 | P0 | `update_service_test.dart`、`update_controller_test.dart`、本地 HTTPS 与伪造 APK 测试 | done（真机安装交互待负责人验收） |
| P5.6-07 | 生产部署与发布：后台部署、签名私钥配置、v0.1.1 清单登记、v0.2.0 ARM64 APK、官网/README/Tags/Releases | P0 | 线上 `/api/v1/releases/latest` 与客户端验签；`lmwiki-0.2.0-arm64.apk` | done（真机待验收） |
| P5.6-08 | v0.2.0 真机人工验收（更新弹窗、下载、权限、系统安装、取消、覆盖安装数据保留） | P0 | 负责人 Android 真机验收；`adb install -r` 保留用户数据 | pending |

## 16. Phase 5.7：分范围授权与个人中心/设置重构（C+ 冻结，待发布 v0.2.1）

> 关联：`LICENSING.md`、`THIRD_PARTY_NOTICES.md`、`docs/SKILLS.md`、
> `docs/PRIVACY_POLICY.md`、`docs/PROJECT_STATE.md`、`CHANGELOG.md`。
> Phase 5.7.1 收尾后冻结 C+ 设计体系与五入口信息架构，不再进行大范围 UI 重构。
> 已提交并推送至 `origin/main`（`8b28bc1`）；未构建最终 APK、未发布；真机验收尚未进行。

| ID | 任务 | 优先级 | 验收 | 状态 |
| --- | --- | --- | --- | --- |
| P5.7-01 | BPL-1.0 分范围授权迁移：`LICENSE`、`LICENSING.md`、`THIRD_PARTY_NOTICES.md`、目录 `NOTICE.md`、`LICENSES/GPL-3.0.txt`、应用内 `assets/legal/` 同步 | P0 | `licensing_assets_test.dart`；历史 GPL 保留、许可证正文未改 | done |
| P5.7-02 | 安装并升级项目级设计 Skills（`mobile-design`、`ui-ux-pro-max`），记录来源、版本、脚本安全边界与影响 | P1 | `.trae/skills/`、`docs/SKILLS.md`、`.trae/skills/NOTICE.md` | done |
| P5.7-03 | C+ 设置组件与法律阅读页：分组、导航行、开关、单选/分段、确认、状态提示、空状态与法律文档阅读 | P0 | `settings_components.dart`、`legal_page.dart`、`legal_pages_test.dart` | done |
| P5.7-04 | 信息架构重构：「我的」仅保留账号/阅读档案/本地草稿/设置/帮助与反馈/关于应用；设置六分类；关于页与 `/settings/about-info` 二级声明页；许可证入口统一「软件许可证」 | P0 | `settings_flow_test.dart`、`community_pages_test.dart`、`phase4_pages_test.dart`、截图 | done |
| P5.7-05 | Phase 5.7.1 收尾：账号异常标题降权与「重试」、隐私页/政策与实际遥测一致（非完全匿名、收集范围、授权条件、保留期限）、未生成统计标识隐藏重置按钮、0.2.2 仅测试 fixture、窄屏大字体可读性、路径核对 | P0 | `session_restore_test.dart`、`settings_flow_test.dart`、`legal_pages_test.dart`、`phase5_7_1` 截图 | done |
| P5.7-06 | 自动化回归与截图：`flutter analyze` 0 issue；`flutter test` 249 通过 + 144 skipped；phase5_7_1 golden 50 项通过；重生成 after 与 compare | P0 | `docs/PROJECT_STATE.md`、`docs/screenshots/phase5_6/`、`phase5_7/`、`phase5_7_1/` | done |
| P5.7-07 | Phase 5.7 / v0.2.1 真机人工验收（「我的」、设置、关于、隐私、更新、诊断、账号异常状态、窄屏大字体、明暗主题） | P0 | 负责人 Android 真机验收；`adb install -r` 保留用户数据 | pending（尚未进行；本轮未构建验收包） |
| P5.7-08 | 最终验收包构建与发布（ARM64 APK、推送、GitHub Release、签名 OTA 清单、历史 GPL 合规说明） | P0 | 负责人指令后进行；本轮按指令不构建、不推送、不发布 | pending |
