# AGENTS.md

本文件面向在本仓库中工作的 AI 代理与人类贡献者，记录项目背景、开发原则、工程约束与当前阶段。

## 0. 强制阅读（最高优先级）

在以下时机，必须先重新读取本文件与 `docs/PROJECT_STATE.md`、`docs/USER_FEEDBACK.md`：

1. 每次开始新会话。
2. 每次上下文压缩或恢复后。
3. 每次接收新任务。
4. 每次进入新开发阶段。
5. 每次准备修改架构、设计系统或数据模型。
6. 当当前上下文与历史需求冲突时。

这是本项目实际生效的项目级规则入口；不得只创建文档而不执行阅读。
当前分支、HEAD、阶段与阻塞以 `docs/PROJECT_STATE.md` 和实际 `git log` 为准，
不得使用过时的阶段基线。

## 1. 项目背景

LMWiki CN 是失传媒体中文维基（Lost Media CN Wiki）的第三方开源跨平台移动客户端，使用 Flutter。
**平台策略为 Android First**：Android 是 V1.0 唯一正式开发、测试与发布目标；
macOS 仅作辅助开发调试；iOS 延期支持（保留工程与跨平台代码，不作为验收条件），见 `docs/adr/0010`。

产品范围分两层：**阅读层**（V1.0，当前重点）与**社区层**（V1.x，规格已冻结、实现待授权）。
社区层包含 Wikidot 账号身份、公开用户资料、源码编辑、标签与论坛只读；
可行性结论见 `docs/COMMUNITY_RESEARCH.md`，认证与写入边界见 ADR 0012–0015。

- 现有 Wiki 是唯一权威数据源，本项目不重建 Wiki、不迁移社区。
- **不建立独立于 Wikidot 的账号或社区数据体系**；账号身份只能来自 Wikidot（ADR 0012）。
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
- **Phase 4 已完成**：核心页面与阅读增强（P4-01…P4-13）经四轮人工复验，
  2026-12-12 阶段验收通过，稳定基线 `b7ddcb9`；未验证细项与非阻塞遗留见 Phase 6 backlog。
- **Phase 4.5 研究已完成**：社区能力研究，产物见 `docs/COMMUNITY_RESEARCH.md` 与四份社区规格；账号与写入实验待授权。
- **Phase 5 进行中（当前优先）**：只读社区与 B 层网页入口已实现；Phase 5.1 已完成
  已确认缺陷修复、官方网页协作容器 PoC、本地编辑器、C+ 原型与正式展示层迁移（P5.1-07）。
  依赖凭据/授权的 P5-05..P5-12、P5-14 为 `blocked`；P5-13 为 `deferred`。
- **Phase 5.1 设计基线**：负责人已批准 Direction C+，正式客户端采用五入口
  （首页、探索、社区、收藏、我的）与自定义设计系统；设置/词条/主题/用户/板块/官方容器
  隐藏一级导航。2026-12-12 真机退回后完成官方页面生命周期、首页预算降级与设计还原修复，
  见 ADR 0022、0023。
- **Phase 5.2 开发完成**：引入项目级设计 Skills，修复官方登录入口与头像 CDN，
  统一排查正文图片，重点精修首页/词条/社区三页；开发分支
  `phase5.2/skill-driven-refinement` @ `fa3587b`。Skills 安装与影响见 `docs/SKILLS.md`。
- **Phase 5.3 开发完成**：官方会话状态、浏览器选择、缓存先读后验、每日预算开关、
  站内链接分类、通告原生页、嵌套回复、用户资料、多语言字体与 APK 拆分；
  开发分支 `phase5.3/product-quality` @ `ab1227e`。真机验收由负责人完成。
- **Phase 5.4 开发完成（真机持续验证）**：持久化上下文、账号身份、用户主页、网络诊断、
  动效与性能、设置分级、存储专项、搜索分享、实验性横屏；
  开发分支 `phase5.4/client-polish`（已与 `main` 同步），基线 `ab1227e`。
- **Phase 5.5 进行中**：后台已部署 `https://lmwikiapp.lz-s.cn`（HTTPS、systemd、
  certbot），官网 `https://lmwiki.lz-s.cn` 与 APK 直链已上线，使用统计已接入；
  客户端远程 Banner/公告读取、安全审计与服务器侧访问控制细化仍待做。
- **Phase 6 未开始**：测试与发布审查；Phase 4 非阻塞遗留进入 `docs/TASKS.md` 第 7.1 节 backlog。

未在 Android 真机验证的能力必须标注「未验证」；iOS 按 ADR 0010 延期，不作为 V1.0 条件。
**尚未实现的任何任务都不得在 `docs/TASKS.md` 中勾选。**
涉及账号、凭据与实际写入的实验必须单独列出并等待授权，实际写入只能在许可的测试 Wiki 中进行。

## 3. 开发原则

1. **实验优先**：关于上游能力的结论必须有可重复脚本与报告支撑，禁止用模拟数据掩盖真实接口问题。
2. **不伪造成功**：需要凭据或站务授权的项标记为「待授权验证」，不得绕过访问控制。
3. **克制抓取**：全局并发 1、间隔 ≥1.2s、日预算 120、缓存与退避；禁止全站高频抓取。
4. **不预取全站正文**：首启只同步索引（≤3 次请求），正文按需获取（ADR 0005）。
5. **本地优先**：只有实验证明必要时才引入服务端。
6. **最小实现**：不做未被需求驱动的抽象层。
7. **不执行页面脚本**：`<script>`、内联事件、非白名单 iframe 一律不执行。
8. **凭据最小化**：只用 Wikidot API Key，且只存 Android Keystore；不收集密码、
   不落 SQLite、不进日志/性能报告/Git；Key 泄露等同账号失守（ADR 0012、0014）。
9. **写入可退**：写操作必须用当前用户真实身份、必须用户确认、冲突不覆盖、
   超时不自动重试；无授权时保持不可见，不伪造成功（ADR 0013）。
10. **原生读取优先，写入分层**：论坛与讨论区原生只读；发帖/回复/编辑帖子暂缓（`deferred`），
    V1 经官方网页入口（Chrome Custom Tabs）完成；未公开接口不当 API（ADR 0015、0016）。
11. **个人信息最小化**：公开用户资料只做内存展示，不落库、不聚合、不建画像；
    头像用官方 `avatar.php`，不采集真实姓名、联系方式、位置、生日（ADR 0014）。
12. **网页入口不接管会话**：浏览器中的登录态不等于 App 登录；不读取 Cookie/令牌、不注入脚本、不代提交。
13. **媒体播放**：只有官方站外播放器（`player.bilibili.com/player.html` 与移动端
    `www.bilibili.com/blackboard/*`）可在受控 WebView 中加载；WebView 不承载正文、
    不注入 Bridge、不共享凭据，导航逐跳校验，且不在导航回调里打开浏览器（ADR 0018）。
14. **会话证据优先**：官方网页登录状态只能来自页面可见的登录区域；
    不以 URL 断言认证，不读 Cookie/表单/密码/验证码；无法确认时保持「无法确认」，
    不得把网络故障或脚本失败当作未登录（ADR 0025）。
15. **缓存不等于最新**：已缓存词条先展示、再按 TTL / sitemap 水位 / 首页最近编辑
    验证；失败保留旧缓存，404 或受限才失效正文；并发验证必须合并（ADR 0026）。
16. **字体不假设全覆盖**：随包字体只补实际缺字（当前为拉丁/越南语子集）；
    不得为减小体积删除必要字形，也不得声称覆盖全部 Unicode（ADR 0028）。
17. **链接先分类**：站内路径不得无条件当词条；通告、特殊页、用户主页与论坛
    分别路由，未索引页面交给官方网页（ADR 0030）。
18. **统计需同意**：使用统计必须首次启动明确同意，关闭后立即停止；只上报事件、
    版本、平台、词条 slug 与登录时的公开用户名，原始事件 90 天删除（ADR 0031）。

### 3.1 永久产品原则

1. 完整保留原站词条标题，包括括号内描述、年份与媒体类型，不拆分、不缩写、不重写。
2. 不伪造用户、图片、统计、回复、登录状态及其他真实业务数据。
3. 普通用户界面不堆积 API、Cookie、TLS、429、WebView 内核等开发者术语。
4. 界面上的说明必须有实际用户价值。
5. 图标必须传递有效信息，不使用大量重复的纯装饰性图标。
6. 所有页面遵循统一设计系统。
7. 保留明暗主题、字体缩放及无障碍能力。
8. 禁止擅自降低内容政策、网络安全或认证保护。
9. 保持现有应用数据兼容。
10. 不通过清除用户数据解决程序缺陷。
11. Android 真机人工验收由负责人完成。
12. 自动化测试通过不代表实际产品体验通过。
13. 持续使用 Git 管理开发历史并推送至指定 GitHub 仓库。
14. 不擅自强推或重写历史；合并 main、公开仓库与发布以维护者明确指令为准，不进入 Phase 6。
15. 统一开发者署名 BillWGong。

## 4. 工程约束

- 解析真实来源是**渲染后的 HTML**，不是 wikitext。匿名无法取得原始源代码。
- 站点在 `#page-content` 内注入 `.tags-tool`、`.copy-box`、`.pagestyle-container`、`.comments-box`、`.anchor`、`.top-info`、`.radius-div`，解析时必须剥离。
- 标签的权威来源是 `.page-tags`；列表页 `style="/* … */"` 只做快速索引。
- **身份用 `pageId`，寻址用 `slug`**：数据库主键是本地自增 `id`，`pageId` 唯一可空、回填合并（`docs/DATA_MODEL.md` 3.1、5.1）。
- **中文搜索**：FTS5 `unicode61` + 应用层单字切分；标题另建 trigram。不得只用 trigram（2 字查询会 0 结果）。
- **搜索范围**：全站只覆盖标题/标签/已确认别名；正文仅覆盖已缓存词条，UI 必须标注。
- **内容分级在数据层强制**：repository 对受限词条返回无 blocks 的 `RestrictedArticle`，不得靠 UI 隐藏（ADR 0007）。
- 禁止硬编码 API Key、账号、密码。研究脚本的凭据只能来自环境变量；
  客户端凭据只能来自用户输入并存入 Keystore，不经环境变量或配置文件。
- **项目级 Skills**：位于 `.trae/skills/`，只作设计与审查参考，不替代项目约束；
  不得向技能上传凭据、Cookie、数据库或私有数据；新增/升级必须更新 `docs/SKILLS.md`。
- **正文字重**：默认阅读字体为黑体、常规 `w400`；宋体为可选且不得合成粗体；
  只有原文 `bold` 标记可使用 `w600`，禁止把整段正文加粗来表达层级。
- **探索页**：无查询时只展示本地索引入口（随机、最近搜索、订阅标签、类型/状态/年代）；
  不因探索页新增上游请求，受限内容在 SQL 层排除。
- **截图目录**：Phase 5.3 当前版本在 `docs/screenshots/phase5_3/current/`；
  Phase 5.2 在 `phase5_2/before|current|compare`；`ux/` 是历史截图，不得当作当前版本。
  Phase 5.4 截图另建 `phase5_4/`，旧目录不覆盖。
- `packages/lmwiki_core` 禁止 `import 'package:flutter/*'`。
- **凭据边界**：API Key 只经 `core/data/auth` 读取并只写入 Keystore；SQLite 只存
  `accountRef`/`userName`/`userId`/`keyScope`/`verifiedAt`；禁止任何模块自行持有 Key。
- **写路径**：写请求不进入 `SyncCoordinator` 的重试/预算队列；每次提交前重读基线、
  提交后复核，超时进入 `unknownOutcome`（ADR 0013）。
- **论坛只读**：不实现原生发帖/回复/编辑；需要写入时打开官方网页（Custom Tabs），
  不得调用 `ajax-module-connector.php` 一类未公开入口。
- **用户资料不落库**：`UserProfile` 仅内存 TTL 1 小时；头像用官方地址，缺失才占位；
  不采集真实姓名、联系方式、位置、生日。
- **网页入口**：不读取浏览器 Cookie/LocalStorage，不注入 JS，不把浏览器登录态显示为 App 登录态。
- **官方登录入口**：必须使用 `https://www.wikidot.com/default--flow/login__LoginPopupScreen?originSiteId=4979479`；
  `/account/settings` 只是账号设置页，不得作为登录按钮目标（ADR 0024）。
- **头像重定向**：只允许 `avatar.php` → `https://d2qhngyckgiutd.cloudfront.net/*` 的 HTTPS 跳转；
  第三方头像源（如 Facebook）按策略降级，不放开任意域名。
- **社区脉搏**：动态页读取一次 `/forum/start`（内存缓存 5 分钟）展示「正在讨论」，
  不预取板块与主题正文；离线或失败时整块隐藏。
- **域名白名单**：Phase 5 只新增 `www.wikidot.com/user:info/*`、`/avatar.php`
  与站内 `/forum/*`、`/system:members`；`userkarma.php` 不请求。新增前必须更新
  `ARCHITECTURE.md` 第 8 节、ADR 0019 与安全测试。
- **论坛只读形态**：主题页没有分页控件时不得伪造「加载更多」；帖子按上游真实层级展示，
  上游平铺时不推断父子关系。论坛内容不进入数据库、搜索索引与正文缓存。
- **用户资料边界**：只读用户名、官方头像、注册时间、加入本站时间、白名单简介；
  Real name / Website / 联系方式一律不读取；贡献记录在 C 层可用前隐藏，不用本地缓存拼凑。
- **写入闸门**：生产站点原生写入默认关闭；只有测试 Wiki 验证 + 站务授权后才可开启（`EDITOR_SPEC` 6.6）。
- **内容分级优先于账号**：受限词条即使已登录且持有读写 Key，也无源码查看与编辑入口。
- **会话状态**：`unverified/signedOut/signedIn/expired/unavailable` 五态；
  外部浏览器模式无法读取会话时不得改写为已登录（ADR 0025）。
- **缓存写入**：验证成功才覆盖正文；失败、空正文、解析错误与 404 一律不得写入；
  404/受限必须删除旧正文（ADR 0026）。
- **每日预算**：总量限制可由用户关闭，但全局间隔、并发、合并、退避与 429 必须保留；
  关闭后仍记录真实请求次数（ADR 0029）。
- **字体**：新增随包字体必须附 OFL 等许可证，并更新 `DESIGN_SYSTEM.md`；
  越南语等扩展拉丁不得再依赖设备字体（ADR 0028）。
- **Logo**：原站 Logo 未取得书面许可前不得打包或替换占位品牌（`CONTENT_POLICY` 11.1）。
- **统计边界**：客户端只在隐私同意后上报；设置关闭必须立即清空队列并停止；
  服务端 `events` 原始记录保留 90 天，不存 IP；用户名只随登录事件写入（ADR 0031）。

## 5. 文档入口

| 文档 | 内容 |
| --- | --- |
| `README.md` | 项目定位、目录结构、如何复现研究 |
| `CHANGELOG.md` | 版本与阶段变更记录 |
| `docs/PROJECT_STATE.md` | **当前分支、基线、完成情况、阻塞与下一步（必读）** |
| `docs/USER_FEEDBACK.md` | **历次真机反馈、根因、修复、验收状态（必读）** |
| `docs/PRODUCT.md` | 产品定位、用户、永久原则、文档地图 |
| `docs/RESEARCH.md` | Phase 0 实验结论、能力矩阵、风险 |
| `docs/PRODUCT_SPEC.md` | 五个 Tab 的信息架构、数据来源、验收 |
| `docs/ARCHITECTURE.md` | 分层、模块、并发、错误、性能预算 |
| `docs/DESIGN_SYSTEM.md` | Tokens、组件、线框、无障碍 |
| `docs/MOTION_SYSTEM.md` | 动效 Token、场景、性能模式与减少动态 |
| `docs/PERFORMANCE.md` | 性能分级、帧预算、自定义开关与测量 |
| `docs/NETWORK.md` | 网络分层、端点注册表、诊断与镜像预留 |
| `docs/PRIVACY.md` | 数据、日志、遥测、用户权利 |
| `docs/ADMIN_SYSTEM.md` | Phase 5.5 后台平台、API、安全与部署 |
| `docs/DATA_MODEL.md` | 实体、主键、迁移、生命周期 |
| `docs/SYNC_SPEC.md` | Bootstrap / On-demand / 增量 / 预算 |
| `docs/SEARCH_SPEC.md` | 索引、查询、排序、边界 |
| `docs/RENDERER_SPEC.md` | 块映射、质量指标、黄金测试 |
| `docs/CONTENT_POLICY.md` | 授权、分级、安全边界、写入与凭据边界 |
| `docs/TASKS.md` | Phase 2–6 任务与依赖、范围冻结 |
| `docs/CHECKLIST.md` | 阶段验收、交叉审查、待授权验证清单 |
| `docs/UAT_PHASE4.md` | Phase 4 人工验收结果（83/97）、问题编号与修复、待复验清单 |
| `docs/UX_AUDIT.md` | UI/UX 审查与两轮修复记录（含截图索引与待真机项） |
| `docs/MEDIA_COMPATIBILITY.md` | 图片/视频/音频/嵌入组件的真实支持矩阵与边界 |
| `docs/UAT_PHASE5.md` | Phase 5 人工验收（54/75）与 5.1 修复记录 |
| `docs/PRODUCT_REDESIGN.md` | Phase 5.1 设计原则、标题规范与信息架构 |
| `docs/UI_TECH_EVALUATION.md` | Flutter / Web-first / Hybrid 路线比较与推荐 |
| `docs/DESIGN_PROTOTYPES.md` | 三套原型入口、截图与预览方式 |
| `docs/COMMUNITY_RESEARCH.md` | Phase 4.5：Wikidot 社区能力研究与五态矩阵 |
| `docs/AUTH_SPEC.md` | 账号认证、凭据、会话与私有分区 |
| `docs/EDITOR_SPEC.md` | 源码编辑、预览、差异、冲突、标签、草稿 |
| `docs/FORUM_SPEC.md` | 论坛与讨论区只读、举报与提醒适配 |
| `docs/USER_PROFILE_SPEC.md` | 用户引用、公开资料、隐私边界 |
| `docs/SKILLS.md` | Phase 5.2 设计 Skills 的来源、版本、规则与实际影响 |
| `docs/adr/` | 架构决策记录 0001–0030 |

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
- **新增社区能力前**：先核对 `docs/COMMUNITY_RESEARCH.md` 第 3 节状态；`NONE` 的能力不得实现，
  `ACCT`/`AUTH` 的能力必须有对应验证记录或书面授权，并在 `docs/TASKS.md` 中同步状态。
- **写入相关改动**：必须同时更新 `docs/CHECKLIST.md` 第 9 节待授权清单与请求计数断言；
  不得为「让测试通过」而放宽冲突检测、跳过用户确认或加入自动重试。
- **凭据相关改动**：任何触及 Key 的代码都必须附「不落库、不打日志」的测试断言。
- **用户资料与论坛**：不得新增用户资料落库、论坛内容索引或帖子写入路径，除非新增 ADR 并更新规格。
- **社区只读页面**：新增解析器前先放真实夹具到 `research/fixtures/community/`；
  修改论坛/用户解析后必须跑 `community_parser_test` 与 `community_service_test`。

## 8. Git 与协作工作流（长期规范）

以下规则自 2026-12-20 起长期生效，适用于所有开发阶段、新会话及其他 Coding Agent；
与本文件其他位置旧流程冲突时以本节为准（构建正式发行包、发布 Release、创建版本 Tag、
部署生产服务器仍需维护者明确授权）。

1. **完成即提交推送**：每完成一个独立功能、Bug 修复或具有实际意义的改进，在通过相关测试后，
   立即创建 Git Commit 并推送至 GitHub，不再等待整个 Phase 完成后集中提交。
2. **Commit Message 规范**：所有 Commit Message 必须使用英文并遵循 Conventional Commits，
   例如 `feat(reader): restore reading progress`、`fix(search): improve Chinese keyword matching`、
   `refactor(settings): simplify preference navigation`、`docs: update project roadmap`、
   `test(reader): add regression coverage`。
3. **GitHub 英文**：GitHub PR、Issue、Release 的标题及正文统一使用英文；
   应用内中文界面、面向中文用户的公告不受此限制。
4. **原子提交**：保持提交原子性，不将多个无关功能混入同一个 Commit，
   也不为每次微小文件修改创建无意义提交。
5. **推送前验证与安全检查**：推送前执行相关测试，检查工作区及敏感信息；
   禁止提交密钥、凭据、用户数据、临时文件及无关构建产物。
6. **远程状态与历史保护**：推送前检查远程分支状态；
   不得擅自强制推送、覆盖远程提交或改写历史。
7. **授权边界**：Git Commit 与 Push 不再需要逐次征求维护者同意；
   构建正式发行包、发布 Release、创建版本 Tag、部署生产服务器仍需明确授权。
8. **规范持久化**：本规范同步写入 TRAE 持久化项目规则
   （`.trae/rules/project_rules.md` 与 TRAE 项目记忆），
   后续所有开发阶段、新会话及其他 Coding Agent 均须遵循。
