# 阶段检查清单

> Phase 0 与 Phase 1 的验收记录，以及交叉审查结果。
> 用法：每个阶段结束时逐项核对；未通过的项必须写明原因，不得跳过。

## 1. Phase 0 验收（已完成）

| 编号 | 条件 | 结果 | 证据 |
| --- | --- | --- | --- |
| P0-1 | 至少一种合规数据获取方案得到真实验证 | 通过 | `reports/01_site_structure.json`、`02_articles.json` |
| P0-2 | 成功获取代表性公开词条及其标签 | 通过 | 9 篇，标签与状态条注释 9/9 一致 |
| P0-3 | 成功解析多种真实词条内容结构 | 通过 | `reports/parsed/`、`parsed_md/` |
| P0-4 | 具备可重复运行的解析测试 | 通过 | `probes/04_parse_poc.py` + `fixtures/` |
| P0-5 | 明确增量同步可行方案及限制 | 通过 | `reports/03_sync_signals.json` |
| P0-6 | 完成中文搜索方案初步实验 | 通过 | `reports/05_search_bench.json`、`05b_search_scale.json` |
| P0-7 | 明确授权、内容分级及安全边界 | 通过 | `reports/06_policy.json`、`docs/CONTENT_POLICY.md` |
| P0-8 | 得出有实验依据的架构建议 | 通过 | `docs/adr/0001`–`0003` |
| P0-9 | 未解决问题均已记录 | 通过 | `docs/RESEARCH.md` 第 8 节 |

Phase 0 遗留的 9 项未验证能力（XML-RPC、wikitext、修订历史、附件清单等）在
`docs/RESEARCH.md` 3.2–3.4 中保留，未在 Phase 1 中当作已实现能力。

## 2. Phase 1 交付物核对

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| `AGENTS.md` | 已更新 | 增加 Phase 1 文档入口与阶段状态 |
| `README.md` | 已更新 | 增加规格文档导航与当前阶段 |
| `docs/PRODUCT_SPEC.md` | 新建 | 五个 Tab 的信息架构、数据来源、验收 |
| `docs/ARCHITECTURE.md` | 新建 | 分层、模块、并发、错误、性能预算 |
| `docs/DESIGN_SYSTEM.md` | 新建 | Tokens、组件、线框、无障碍 |
| `docs/DATA_MODEL.md` | 重写 | 实体、主键、迁移、生命周期 |
| `docs/SYNC_SPEC.md` | 新建 | Bootstrap / On-demand / 增量 / 预算 |
| `docs/SEARCH_SPEC.md` | 新建 | 索引、查询、排序、边界 |
| `docs/RENDERER_SPEC.md` | 新建 | 块映射、质量指标、黄金测试 |
| `docs/CONTENT_POLICY.md` | 重写 | 数据层强制、覆盖全部展示面 |
| `docs/TASKS.md` | 新建 | 37 项任务、依赖图、验收 |
| `docs/CHECKLIST.md` | 新建 | 本文件 |
| `docs/adr/0004`–`0007` | 新建 | 分层、同步、身份、分级 |
| `research/probes/09_quality_metrics.py` | 新建 | 新指标体系（零网络） |
| `research/probes/10_page_identity.py` | 新建 | pageId 稳定性取证 |

## 3. 交叉审查

审查范围：全部 Phase 1 文档 + 与 Phase 0 结论的一致性。

| # | 检查项 | 结论 | 处理 |
| --- | --- | --- | --- |
| 1 | 是否存在未验证数据能力被当作正式功能 | 发现 1 处 | `/list:found` 仅确认链接存在、内容未验证，已在 `PRODUCT_SPEC.md` 6.1 标注 V1.0 不使用 |
| 2 | 是否存在上游请求数量失控风险 | 发现 1 处 | 首页 10 分钟刷新（144 次/天）与日预算 120 冲突 → 改为 30 分钟 + 剩余预算 <20 时跳过 |
| 3 | 是否存在首启全量正文抓取 | 无 | Bootstrap ≤3 次请求，明确不预取正文（`SYNC_SPEC.md` 2.3、ADR 0005） |
| 4 | 是否存在搜索范围描述不准确 | 无 | `SEARCH_SPEC.md` 第 1 节用表格限定「全站标题/标签」与「已缓存正文」 |
| 5 | 是否存在数据删除与收藏记录冲突 | 发现 1 处设计缺陷 | 收藏原引用 `pageId`，而索引阶段无 `pageId` → 改为本地自增 `id` 主键 + `pageId` 唯一可空，收藏无外键（`DATA_MODEL.md` 3.1、5.1） |
| 6 | 是否存在内容过滤旁路 | 发现 1 处 | 解锁后正文若写入缓存会绕过「受限不入库」→ 明确只在内存渲染（`CONTENT_POLICY.md` 3.3） |
| 7 | 是否存在缓存失效设计缺陷 | 发现 2 处 | ① `article_index` 缺 lastmod 却用于 diff → 增加 `last_modified_hint`；② stale 判定缺计数器 → 增加 `miss_count` |
| 8 | 是否存在授权边界问题 | 无 | 附件只外链、Logo 不使用、讨论区仅摘要（`CONTENT_POLICY.md` 第 2 节） |
| 9 | 是否存在任务依赖循环 | 无 | 依赖图全部由低阶段指向高阶段（`TASKS.md` 第 7 节） |
| 10 | 是否存在无法客观验收的需求 | 发现 1 处 | P4-01 未覆盖首页模块解析器，验收无法落地 → 补齐范围 |
| 11 | 是否存在过度设计 | 无（削减 1 项） | 移除「远程配置下发分级规则」，改为随包发布以防篡改 |

### 3.1 额外发现

| # | 问题 | 处理 |
| --- | --- | --- |
| A | Phase 0 的「100.38% 覆盖率」无法证明内容正确 | `RENDERER_SPEC.md` 第 2 节改为召回/精确/重复/结构/脚注/链接/未支持七项指标，并给出实测值 |
| B | 站内链接以 1315 条词条索引判断是否死链会误判 | `09_quality_metrics.py` 改用 sitemap 作基准，可解析率 0.60 → 1.00 |
| C | `pageId` 在重命名后是否不变未直接验证 | ADR 0006 标注为「高可信假设」，Phase 2 补实验 |
| D | 站点时间为 2026 年（疑似站点时区/系统时间） | 统一以 sitemap UTC 为准，设备时钟不参与「是否最新」判断（`SYNC_SPEC.md` 7.3） |

### 3.2 未发现问题的项

- 首启全量抓取：无。
- 无授权前提下扩大访问范围：无。
- 伪造数据（阅读量、热度、发现时间）：无，首页模块均有真实来源或隐藏。
- 任务重复/循环：无。

## 4. Phase 2 进入条件

| 编号 | 条件 | 当前状态 |
| --- | --- | --- |
| E1 | 规格文档评审通过（本文档第 2、3 节） | **通过（2026-12-11，条件已落实，见 4.1）** |
| E2 | 数据模型定稿（含主键与迁移方案） | 已完成 |
| E3 | 同步预算与分级规则可执行 | 已完成 |
| E4 | 黄金样本夹具与指标基线可复现 | 已完成（`09_quality_metrics.json`） |
| E5 | Dart 工程骨架方案确定 | 已在 `ARCHITECTURE.md` 第 11 节定义 |
| E6 | 站务沟通（非官方身份） | **未开始**，不阻塞 Phase 2 开发，但阻塞发布（P6-05） |

结论：E1–E5 满足，E6 不阻塞 Phase 2。

### 4.1 人工评审条件落实记录（Phase 2 开始前）

人工评审对 Phase 1 给出「有条件通过」，条件与落实情况如下：

| # | 评审条件 | 落实位置 | 状态 |
| --- | --- | --- | --- |
| 1 | Python 指标只作参考基线，不得当作 Oracle；Dart 发布目标召回 ≥99.5%、精确 ≥99%、结构 =100%、脚注与链接 100%；未知组件显式降级 | `RENDERER_SPEC.md` 2.1 | 已落实 |
| 2 | 单并发 / 1.2s / 120 次预算落实到统一调度器；明确持久化、日期边界、合并、重试计费、取消、优先级；重启与多客户端不得绕过 | `SYNC_SPEC.md` 5.1、5.2；`adr/0009` | 已落实 |
| 3 | V1.0 不实现不适宜内容解锁；数据层统一实施；覆盖旧缓存、搜索摘要、图片缓存、深链接、随机、动态、日志、标签变化；离线与过期标签保守处理；只用合成数据测试 | `CONTENT_POLICY.md` 3.2、3.3、3.5；`adr/0007` 修订 | 已落实 |
| 4 | 区分最近创建/最近编辑/明确发现/本地观测；不得把两次快照差异描述为完整历史 | `PRODUCT_SPEC.md` 6.1.1 | 已落实 |
| 5 | 事务级身份合并；禁止弱信号自动合并；覆盖收藏、历史、正文、搜索索引迁移 | `DATA_MODEL.md` 5.1.1、5.1.2 | 已落实 |
| 6 | 数据层不引入代码生成，改用可直接在 CLI 测试的持久化方案 | `adr/0008` | 已落实 |

代码层是否真正满足上述条件，由 Phase 2 验收逐项复核；上述「已落实」仅指规格已修订并消除冲突。

## 5. Phase 2 验收（2026-12-11）

环境：Dart 3.13.5（Flutter SDK 内）、macOS、SQLite 3.54.1，FTS5 `unicode61` 与 `trigram` 在 Dart 运行时实测可用。

### 5.1 评审条件复核（代码层）

| # | 条件 | 代码位置 | 复核结果 |
| --- | --- | --- | --- |
| 1 | Dart 解析质量达到发布目标，未知组件显式降级 | `parser/article_html_parser.dart`；`test/golden/` | 7/7 篇召回 ≥0.995、精确 ≥0.99、结构 =1.00、脚注/链接 100%、未支持块 0 |
| 2 | 统一调度器：单并发、1.2s、持久预算、合并、重试计费、取消、优先级 | `network/request_scheduler.dart`、`request_budget.dart` | 10 项调度测试 + 预算跨重启测试通过；重启/新实例共享同一账本 |
| 3 | 数据层强制内容分级，V1.0 无解锁通道 | `policy/content_policy.dart`、`Repository` 视图、`open` 早退 | 受限词条 0 请求、0 正文、搜索不返回、历史不记录 |
| 4 | 动态口径区分创建/编辑/发现/本地观测 | `PRODUCT_SPEC.md` 6.1.1（Phase 4 展示层落实） | 规格已冻结，数据引擎只提供原始时间字段，不生成伪历史 |
| 5 | 事务级身份合并，禁止弱信号合并 | `database/lmwiki_database.dart` `mergeArticles` / `backfillPageId` | 仅同 `pageId` 触发；收藏/历史/正文/标签/分级/搜索迁移；幂等；回滚由事务保证 |

### 5.2 验收证据

| 项 | 结果 | 证据 |
| --- | --- | --- |
| P2-01 工程骨架 | 通过 | `packages/lmwiki_core` 无 Flutter 依赖，`dart analyze` 0 issue |
| P2-02 模型与枚举 | 通过 | `test/unit/model_roundtrip_test.dart` 7 项（含全部 15 类块与 5 类行内） |
| P2-03 schema / FTS5 | 通过 | `test/unit/database_test.dart` 10 项；`doctor` 三张 FTS 表存在 |
| P2-04 解析器移植 | 通过 | `test/golden/golden_parse_test.dart` 8 项 |
| P2-05 质量指标 | 通过 | `test/golden/quality_metrics_test.dart`；`build/reports/quality_metrics_dart.json` |
| P2-06 网络与调度 | 通过 | `test/unit/scheduler_test.dart` 10 项 |
| P2-07 Bootstrap | 通过 | 夹具 2 请求；真实上游 2 请求（`/all:all` + `sitemap.xml`） |
| P2-08 增量 | 通过 | `test/unit/sync_test.dart` 增量 3 项（候选、截断中止、missing 不删收藏） |
| P2-09 分级管道 | 通过 | 受限词条请求数 0（CLI 实测预算不增加）；标签变受限后正文与正文索引删除 |
| P2-10 搜索 | 通过 | `test/unit/search_test.dart` 30 项（含 Phase 0 的 15 条查询移植、SE-1…SE-10） |
| P2-11 Repository | 通过 | 收藏/历史/离线/统计 4 项；收藏独立于正文删除 |
| P2-12 CLI | 通过 | `bin/lmwiki.dart` 五个命令均调用正式引擎 |

### 5.3 真实上游运行记录（2026-12-11）

| 命令 | 请求 | 结果 |
| --- | --- | --- |
| `sync` | 2 | `indexed=1315`，sitemap 3686 条（2476 条带 lastmod） |
| `search KANG` | 0 | 命中 `/kang-xu-ni-ji` |
| `search 爱眼` | 0 | 命中 `/duo-wei-ai-yan-ti-cao` |
| `search 部分发现 --tag 音频` | 0 | 标签 AND 组合正常 |
| `article /phigros` | 1 | 解析并落库，块结构完整 |
| `article /av22247645`（受限） | 0 | 返回受限提示，无正文、预算不变 |
| `--offline article /phigros` | 0 | 读取缓存并标注「缓存」 |
| `stats` / `doctor` | 0 | 1315 词条 / 1 正文 / budget 3/6；integrity ok |

说明：1315 是本次观测值，不是运行时断言；代码不依赖该数字。

## 6. 发布前必须复查

- [ ] 关于页、商店描述无「官方」措辞
- [ ] 词条页固定展示来源、协议、署名、原文入口
- [ ] 受限词条无正文请求（请求日志断言）
- [ ] 图片/音频只外链，无转存
- [ ] 测试夹具不含受限正文
- [ ] 调试日志不含正文片段
- [ ] 隐私说明：默认匿名可用、无遥测、无第三方统计 SDK；如提供登录，凭据仅存本机 Keystore
- [ ] 第三方许可证清单完整
- [ ] 仓库与构建产物中无 API Key、密码、会话令牌
- [ ] 未实现的社区能力对用户不可见（无灰色按钮、无「即将上线」暗示）
- [ ] 关于页与论坛页写明「发帖需在官方网页完成」

## 7. Phase 3 验收（2026-12-12，完成）

设备：Redmi `25053RT47C`，Android 17（API 37），arm64-v8a，1280×2772。
工具链：Flutter 3.47.7 / Dart 3.13.5、Android SDK 36、JDK 21。
真实截图（12 张，全部来自该设备）：`docs/screenshots/android/`。

### 7.1 代码与自动化验证

| 任务 | 结果 | 证据 |
| --- | --- | --- |
| P3-01 Tokens 与主题 | 通过 | `test/golden/goldens/gallery_light.png`、`gallery_dark.png` |
| P3-02 路由与深链 | 通过 | `test/unit/deep_link_test.dart`；`test/widget/back_navigation_test.dart` |
| P3-03 应用层状态 | 通过 | `test/unit/bootstrap_test.dart`（单实例、失败重试、重启保持）；`test/widget/search_debounce_test.dart` |
| P3-04 通用组件 | 通过 | 黄金测试两张；`test/widget/app_shell_test.dart`（五入口、Tab 保持、深色、200% 字号） |
| P3-05 本地设置 | 通过 | `test/widget/settings_flow_test.dart`（深色跨重启、存储页、关于页文案合规） |
| P3-06 性能采样 | 通过 | `lib/core/perf_trace.dart` 写 `perf.json`；真机数据见 7.3；`test/unit/perf_trace_test.dart` |

测试汇总：`lmwiki_core` 98 通过 + 1 skipped；`lmwiki_app` 53 通过；两端 `analyze` 0 issue。

### 7.2 Android 真机验证

| 能力 | 结果 | 证据 |
| --- | --- | --- |
| 首次启动 / 轻量索引同步 | 通过 | 真机首启 1,318 条，`上次同步 13:09`，预算 3/120 |
| SQLite / FTS5 / unicode61 / trigram | 通过 | `sqlite_compat_test`：SQLite 3.54.1，FTS5 命中、trigram ≥3 字、事务回滚、重开 schema v2、沙盒可写 |
| 真实搜索 | 通过 | KANG → 1 条；中文「虚拟机」→1 条；「多维」→1 条；正文命中徽标与缓存范围提示正常 |
| 原生阅读 | 通过 | 标题、段落、章节、列表、图片占位、来源与授权、查看原文；无 WebView |
| 收藏 / 重启持久化 | 通过 | 收藏 KANG 后 force-stop 重启，收藏与缓存仍在 |
| 离线重读 | 通过 | 断网重启后索引/搜索/收藏可用；已缓存词条显示「显示本地缓存」；未缓存显示「暂时无法取得」+ 原文入口 |
| 明暗主题 | 通过 | 跟随系统/浅色/深色；浅色设置跨重启保持 |
| Android 系统返回 | 通过 | 详情页返回列表；根 Tab 不拦截（桌面 `handlePopRoute` 回归） |
| 内容政策 / 缓存安全 | 通过 | 设备 DB：1,198 normal + 120 restricted；缓存正文 3 条、受限 0 条；收藏仅 normal；FTS rowid=557 对齐词条 id |

真机发现并修复的缺陷：请求失败后仓库降级为「暂时无法取得」，但全局网络状态从未置为离线，
离线条在真实使用中不会出现。修复 `ArticleController`（销毁保护 + 降级标记离线）与
`isOfflineError`（超时、5xx），并补 `offline_detection_test` / `app_errors_test`；用户复测通过。

### 7.3 真机性能基线（debug 构建，`perf.json`）

| 指标 | 次数 | 平均 | 最大 |
| --- | --- | --- | --- |
| `bootstrap` | 5 | 148.0 ms | 196.2 ms |
| `first_frame` | 5 | 864.9 ms | 1048.7 ms |
| `search` | 13 | 13.7 ms | 26.6 ms |
| `sync` | 3 | 8,862 ms | 13,235 ms（含离线等待，网络为主） |

结论：搜索远低于 50 ms 预算；debug 首帧约 0.9 s，release 需复测；数据量 1,318 条下未发现
主线程冻结证据，暂不引入独立数据 Isolate。

### 7.4 未验证与遗留

- iOS：未验证（ADR 0010 延期，不作为 V1.0 条件）。
- Release 签名、ABI 拆分、版本与更新机制：发布阶段再配置（V1.0 走 GitHub Releases）。
- 离线同步的重试会消耗请求预算（实测 12→24）：Phase 4 需评估失败退避上限或失败不计额。
- 离线修复后未重跑集成测试（仅离线标记差异），桌面 53 项回归通过；设备安装的是修复后 APK。

## 8. Phase 4.5 验收（2026-12-12，研究完成）

范围：只做公开资料研究、匿名低频只读验证与文档产出；**未登录、未使用凭据、未写入**。
请求记录：15 次匿名页面读取（wikidot.com 7 次，含 1 次条款页返回空；lostmedia.wikidot.com 8 次）+ 3 次站外搜索，无并发。

### 8.1 交付物

| 文档 | 状态 | 说明 |
| --- | --- | --- |
| `docs/COMMUNITY_RESEARCH.md` | 新建 | 方法、API 结论、五态能力矩阵、未验证清单、来源 |
| `docs/AUTH_SPEC.md` | 新建 | 凭据模型、状态机、隔离、威胁模型、前置条件 |
| `docs/EDITOR_SPEC.md` | 新建 | 源码、预览、差异、提交协议、标签、草稿 |
| `docs/FORUM_SPEC.md` | 新建 | 板块/主题/回复只读、写作不做、举报与提醒 |
| `docs/USER_PROFILE_SPEC.md` | 新建 | 用户引用、公开资料、头像缺失、隐私 |
| `docs/adr/0012`–`0015` | 新建 | 认证分层、写冲突、数据隔离、论坛只读 |
| `docs/adr/0016` | 新建（修订轮） | 官方网页能力通过 Chrome Custom Tabs 承载 |
| `docs/PRODUCT_SPEC.md` | 更新 | 定位分层、社区能力表、不做清单 |
| `docs/ARCHITECTURE.md` | 更新 | 社区层模块、分层职责、路由、不引入项 |
| `docs/DATA_MODEL.md` | 更新 | 14 个社区模型、schema v3 规划 |
| `docs/CONTENT_POLICY.md` | 更新 | 访问边界、编辑/论坛/用户资料边界、待确认项 |
| `docs/TASKS.md` | 更新 | Phase 4.5、Phase 5 重排、依赖、范围冻结 |
| `docs/CHECKLIST.md` | 更新 | 本节与第 9 节 |
| `AGENTS.md` | 更新 | 阶段状态、开发原则、文档入口 |

### 8.2 研究验收

| 编号 | 条件 | 结果 | 证据 |
| --- | --- | --- | --- |
| R-1 | 官方 API 现行方法清单与参数有出处 | 通过 | `COMMUNITY_RESEARCH` 2.2，来源 `wikidot.com/doc:api` |
| R-2 | 认证方式与门槛明确 | 通过 | HTTP Basic + API Key；Free 无 XML-RPC；站点需开启 API access |
| R-3 | 是否存在正式第三方授权 | 通过 | 无 OAuth/SSO，只有 Key |
| R-4 | 用户身份与成员身份可获取 | 通过 | `users.get_me`；`/system:members` 匿名实测 |
| R-5 | 公开用户资料字段有实测 | 通过 | `user:info/h-w` |
| R-6 | 源码获取方式明确 | 通过 | `pages.get_one.content` |
| R-7 | 编辑与冲突能力明确 | 通过 | `save_one` 无 revision 参数 → 客户端尽力检测 |
| R-8 | 标签能力明确 | 通过 | `tags.select` + `save_one.tags` 全量替换 |
| R-9 | 论坛结构与分页实测 | 通过 | 13 板块、20 主题/页、201 页、`#post-` 锚点 |
| R-10 | 论坛写入结论明确 | 通过 | 无写入方法（`posts` 只有 select/get） |
| R-11 | 通知系统结论明确 | 通过 | 第三方 Notifier 走私信，无 API |
| R-12 | 平台条款与稳定性风险记录 | 部分 | ToS 页面抓取为空，列入第 9 节待验证 |
| R-13 | 五态矩阵覆盖全部产品目标 | 通过 | `COMMUNITY_RESEARCH` 第 3 节，13 项目标逐项落状态 |
| R-14 | 任务与依赖可执行 | 通过 | `TASKS` 第 5、6、8 节 |
| R-15 | 头像与用户引用结构复核 | 通过（修订轮） | 官方 AVATAR/GRAVATAR/KARMA 条目；四处页面原始 HTML 均含 `avatar.php?userid=` |

### 8.3 交叉审查

| # | 检查项 | 结论 | 处理 |
| --- | --- | --- | --- |
| 1 | 是否把未验证能力写成已支持 | 发现风险 | 免费 Key、站点 API 开关、冲突错误形状全部标 `ACCT`/`AUTH`，不写「支持」 |
| 2 | 是否把未公开接口当 API | 发现风险 | 论坛写入、网页登录一律 `NONE`，写入 ADR 0015 |
| 3 | 是否有产品目标无法落地 | 发现 2 处（已修订 1 处） | 论坛写入无 API → 暂缓 + 网页入口；头像原判「无来源」错误 → 已改为官方头像，缺失才占位 |
| 4 | 是否违反「不建立独立账号体系」 | 无 | 只存 Key，不存用户表、不签发令牌 |
| 5 | 是否存在凭据落库风险 | 预防 | Key 只进 Keystore；SQLite 仅存 `accountRef` 与元数据 |
| 6 | 是否强制注册 | 无 | 阅读层与账号完全解耦，未登录功能不减 |
| 7 | 是否可能覆盖他人修改 | 发现平台限制 | 无服务端 CAS，改为「基线 + 提交前重读 + 提交后复核 + 人工处理」，并如实声明 |
| 8 | 是否可能重复发帖/重复编辑 | 预防 | 写请求不自动重试，超时进入 `unknownOutcome` |
| 9 | 用户资料是否形成画像 | 预防 | 内存 TTL 1 小时、不落库、不统计、不批量抓取 |
| 10 | 论坛内容是否污染搜索与缓存 | 预防 | 明确不入索引、不进正文缓存 |
| 11 | 任务编号是否冲突 | 发现 | 原 P5-01..05 迁到 P4-09..13，并在 `TASKS` 1.1 记录映射 |
| 12 | 受限内容是否可通过编辑器绕过 | 预防 | 受限词条无源码查看与编辑入口，`CONTENT_POLICY` 3.2 增行 |

结论：研究阶段通过；实现阶段被第 9 节的授权项阻塞，不阻塞 Phase 4。

### 8.4 修订轮（2026-12-12，Phase 4.5 review 后）

产品负责人对研究给出「有条件通过」，指出 3 处需修订。修订只做定向复核（4 次匿名只读原始 HTML），
未启动大规模重新研究。

| # | 原结论 | 修订后 | 证据 / 原因 |
| --- | --- | --- | --- |
| 1 | Wikidot 无头像体系 | 官方支持头像、默认头像、站点开关、Karma；本站四处页面均输出头像 | `more:explore-features` AVATAR/GRAVATAR/KARMA；词条、成员、论坛、主页原始 HTML 的 `avatar.php?userid=…` 与 `userkarma.php?u=…` |
| 2 | API Key 是唯一长期认证路线 | 改为 A/B/C/D 分层：匿名 / 官方网页入口（Custom Tabs）/ API Key 集成 / 未来平台许可方案 | API Key 受计划与站点开关双重限制，不能承担长期唯一路线；新增 ADR 0016 |
| 3 | 论坛写入永久不做 | 原生写入 `deferred`（暂缓）；V1 提供经内容政策校验的官方网页入口 | 当前无受支持接口 ≠ 永久不做；平台开放后可解冻 |

同步变更：`AUTH_SPEC` 新增 1.1/1.2；`USER_PROFILE_SPEC` 重写头像与隐私字段；
`EDITOR_SPEC` 新增 6.6 生产写入闸门并明确「无服务端条件写入保证」；
`FORUM_SPEC` 第 6 节改为「暂缓 + 网页入口」；`TASKS` 新增 P4R-10、P5-15，P5-13 改 `deferred`；
`DATA_MODEL` 更新 UserReference/UserProfile 字段。

不采集项（复核确认）：真实姓名、联系方式、地理位置、出生日期一律不读取。

## 9. 待授权验证清单（Phase 5 前置）

| 编号 | 待验证项 | 需要的条件 | 阻塞范围 | 验证方式 |
| --- | --- | --- | --- | --- |
| V1 | 免费账号能否取得 API Key | 真实 Wikidot 账号 + 平台审批 | P5-05 起全部账号能力 | 账号设置页可见性 + `get_me` |
| V2 | 本站是否开启 API access | 站务确认 Admin Panel | P5-05..P5-14 | 站务书面答复或一次 `get_me` |
| V3 | `get_one` 的字段、源码体积、`revisions` 语义 | 只读 Key | P5-07 | 3–5 个页面的返回记录 |
| V4 | `save_one` 在冲突/保护/无权限/超时下的错误形状 | 测试 Wiki + 读写 Key | P5-10 | 逐场景记录错误码与文案 |
| V5 | 只读 Key 与读写 Key 的实际差异 | 账号设置页 | P5-05、P5-07 | 两种 Key 各跑一次写请求 |
| V6 | 长主题分页路径与「选项 → 编辑」入口 | 只读请求 | P5-02 | 1 次页面解析记录 |
| V7 | `/system:members` 分页与管理员分组入口 | 只读请求 + 站务确认 | P5-03 | 分页链接与 `group="admins"` 页面 |
| V8 | 用户主页空字段与改名用户表现 | 抽样 3–5 个用户 | P5-03 | 字段对照表 |
| V9 | Wikidot ToS 对自动化访问的条款 | 平台条款页 | P5 全部 | 条款原文摘录 |
| V10 | 讨论区内容授权与再分发 | 站务答复 | P5-01、P6-08 | 书面答复 |
| V11 | 头像在词条/成员/论坛/主页的展示与站点开关；受限页是否照常 | 抽样只读（普通页已确认） | P5-03 | 四处原始 HTML 对照 |
| V12 | Chrome Custom Tabs 真机行为（返回、无浏览器回退、深链） | Android 真机 | P5-15 | 真机走查记录 |

**暂缓项**：P5-13（原生论坛写入）不在本表，它不依赖授权，只等平台提供受支持接口；
状态为 `deferred`，解冻时新增 ADR 并回到本表评审。

**写入测试规则**（V4 专用）：

1. 只能在获得许可的测试 Wiki 或沙盒中进行；
2. 每个场景单次提交，不自动重试；
3. 记录请求、返回、页面最终状态三者，缺一不算通过；
4. 测试结束后清理测试页面并保留记录；
5. 不得在 `lostmedia.wikidot.com` 上做任何写入实验。

在上述任一项完成前，`docs/TASKS.md` 中对应任务保持 `blocked`，**不得勾选完成**。

## 10. Phase 4 验收（2026-12-12，代码完成，真机待验）

### 10.1 自动化结果

| 项 | 结果 |
| --- | --- |
| `lmwiki_core` | 120 通过 + 1 skipped（真实上游测试默认跳过） |
| `lmwiki_app` | 74 通过（含渲染器、脚注双向、阅读位置、缓存淘汰、分享、网络分类） |
| `dart analyze` / `flutter analyze` | 0 issue |
| Android 构建 | 最终 APK 构建见 10.4；新增 `share_plus` 原生依赖后必须重建 |

### 10.2 任务对照（代码与测试）

| 任务 | 结果 | 证据 |
| --- | --- | --- |
| P4-01 首页 | code_done | `home_adapter_test` 10 项；`home_feed_test` 3 项；更多→动态分类、受限过滤、离线、随机 |
| P4-02 探索 | code_done | 搜索 34 项；`search_tag_filter_test` 验证同维度 OR / 跨维度 AND |
| P4-03 渲染与目录 | code_done | 黄金样本；`article_renderer_test` 全块/全行内；TOC 跳转断言 |
| P4-04 脚注/来源/原文 | code_done | `article_navigation_test`：跳转、多引用计数、返回原位置、署名 |
| P4-05 收藏/历史/已缓存 | code_done | `phase4_pages_test` 分段；受限收藏只显示标题与标记 |
| P4-06 动态 | code_done | 四段 + `forum_feed_adapter_test`；论坛分段按需请求 |
| P4-07 设置 | code_done | 行距、标签订阅、隐私、诊断入口 |
| P4-08 门禁 | code_done | 受限拦截与请求计数（Phase 2/3 断言） |
| P4-09 全文搜索 | code_done | core 搜索 SE-9；范围提示 |
| P4-10 阅读偏好 | code_done | 字体/字号/行距持久化与渲染 |
| P4-11 分享 | code_done | 标题 + 链接，不含正文（文本断言） |
| P4-12 诊断 | code_done | 真实计数、结果、变更/失败数，无占位 |
| P4-13 订阅 | code_done | 动态「仅看订阅标签」+ 纯函数筛选断言 |

### 10.3 Phase 3 遗留处理

| 项 | 处理 | 证据 |
| --- | --- | --- |
| 5xx 误判离线 | 已修正：5xx 是站点故障，不再显示离线 | `app_errors_test` |
| 超时误判离线 | 已修正：`isOfflineError` 只认 `NetworkUnavailableError` | `app_errors_test`、`network_classification_test` |
| 连接失败 | 新增 `ConnectionFailedError`，与断网区分 | 同上 |
| 重试与预算 | 保持「每次实际请求计费，重试同样计费」；新增逻辑请求计数仅用于诊断 | `scheduler_test` 12 项；ADR 0009 |
| 断网/超时退避 | 断网不重试；超时最多 1 次；5xx/429 最多 2 次 | 同上 |
| 真机回归 | **未完成**：无设备 | 待 10.4 |

### 10.4 未验证与阻塞

- **Android 真机验收与截图未完成**：`adb devices` 无设备。首页、动态、分享、TOC、脚注双向、
  阅读位置恢复、离线降级、Phase 3 离线修复回归均需设备接入后集中验收；
  在此之前所有 Phase 4 任务不标 `done`。
- 首页缓存为应用内缓存，未做跨重启持久化。
- 阅读位置只在应用会话内保存，进程重启后从顶部开始。
- 动态页复用首页同一次 `GET /` 的快照，不额外请求 `/most-recently-created`、
  `/system:recent-changes` 等专用入口；这是克制上游请求的取舍，分类与原始时间仍来自站点。
- 「状态变化历史」按 `PRODUCT_SPEC` 6.1 / DY-3 不提供，动态页已显示「不可用」说明。
- 阅读设置中的「默认展开折叠块」「图片加载策略」未实现：折叠块固定收起；
  客户端不下载任何媒体，图片策略没有可接线对象（避免放置无效开关）。
- 关于页未提供反馈入口与第三方组件清单（缺少公开仓库地址与应用协议文本）。

### 10.5 发布前独立审查（2026-12-12）

| 核查项 | 结论 |
| --- | --- |
| ContentBlock / InlineContent 全覆盖 | 15 类块 + 5 类行内全部有真实渲染；未知块走 `UnsupportedBlock` 显式降级 |
| 统一占位冒充 | 无；图片/画廊为安全占位（不下载媒体），嵌入为外链卡片，均如实说明 |
| 阅读位置保存与恢复 | 已实现（会话内）并通过 widget 测试 |
| 目录与章节跳转 | 已实现并通过滚动位置断言 |
| 自动缓存淘汰 | 抓取后按上限 LRU 淘汰 + 修改上限立即淘汰；收藏豁免 |
| 标签组合筛选 | 修正为「同维度 OR、跨维度 AND」，此前全部 AND 会让「音频+游戏」恒为空 |
| 首页与动态数据真实性 | 均来自真实首页快照；受限过滤在 repository；无伪造条目 |
| 本地观测状态变化 | 未实现，规格明确 V1.0 不提供（不得描述为完整历史） |
| 分享 | 只含标题与原文链接；受限页无分享按钮 |
| 内容政策入口一致性 | 首页/动态/随机/搜索无摘要；受限收藏显示标题与「受限内容」标记；拦截页无解锁 |
| 工程质量 | 修复首页统计条未接线、诊断页固定「成功」、缓存上限空操作、论坛 RSS 提前请求等 |

