# 技术架构

> 上游：`docs/RESEARCH.md`（Phase 0 实验结论）、`docs/COMMUNITY_RESEARCH.md`（Phase 4.5）
> 关联：`docs/DATA_MODEL.md`、`docs/SYNC_SPEC.md`、`docs/SEARCH_SPEC.md`、`docs/RENDERER_SPEC.md`、`docs/AUTH_SPEC.md`、`docs/EDITOR_SPEC.md`、`docs/FORUM_SPEC.md`
> 决策：`docs/adr/0001` `0002` `0003` `0004` `0005` `0006` `0007` `0012` `0013` `0014` `0015` `0016`

## 1. 总体形态

V1.0 是**纯客户端、本地优先**的 Flutter 应用，无自建后端。

```
┌──────────────────────────────────────────────────────────┐
│ apps/lmwiki_app  (Flutter)                               │
│  ├─ presentation   页面 / 组件 / 渲染器                    │
│  ├─ application    Riverpod controllers, 用例编排          │
│  └─ routing       GoRouter                                │
└───────────────────────────┬──────────────────────────────┘
                            │ 只依赖 core 的公开 API
┌───────────────────────────▼──────────────────────────────┐
│ packages/lmwiki_core  (纯 Dart，禁止 import flutter)       │
│  ├─ domain     模型 / 枚举 / 值对象                        │
│  ├─ parser     HTML → ArticleDocument                     │
│  ├─ data       remote (Dio) / local (Drift) / repository   │
│  ├─ sync       同步协调器（单飞、预算、断点续传）           │
│  └─ search     查询解析 / 索引维护 / 排序                   │
└───────────────────────────┬──────────────────────────────┘
                            │
              ┌─────────────┴─────────────┐
              ▼                           ▼
     lostmedia.wikidot.com          SQLite (Drift + FTS5)
```

`packages/lmwiki_core` 必须能在没有 Flutter 的环境下用 `dart test` 跑通，
这是"数据引擎独立于 UI"的硬约束（见 ADR 0004）。

### 1.1 社区层扩展（Phase 5，未实现）

社区能力仍放在同一套分层里，**不引入服务端、不引入第二套账号体系**：

```
core/data/
  ├─ remote/xmlrpc_client.dart     XML-RPC + Basic 认证 + 240 req/min 自限
  ├─ auth/credential_store.dart     Keystore 适配（平台能力经接口注入）
  ├─ auth/auth_repository.dart      身份校验、会话状态机、账号切换
  ├─ profile/user_repository.dart   公开用户资料与头像（内存缓存，不落库）
  ├─ editor/source_repository.dart  源码基线、提交、提交后复核
  ├─ editor/tag_repository.dart     标签读改写与站务标签保护
  └─ forum/forum_repository.dart    板块/主题/回复只读解析
platform/
  └─ browser_handoff.dart           Chrome Custom Tabs / 系统浏览器入口（B 层，ADR 0016）
core/editor/
  ├─ wikitext_preview.dart          本地预览（仅站点常用子集）
  ├─ source_diff.dart               行级 diff
  └─ conflict_detector.dart         基线比对（ADR 0013）
```

约束：

- `auth` 层是**唯一**接触凭据的模块；其他模块只接受「已认证的 API 客户端」接口。
- 写路径不复用 `SyncCoordinator`：新增 `WriteCoordinator`（串行、单次、不自动重试）。
- 论坛与用户资料不进 `article_index` / 搜索索引，只做内存快照。
- 所有社区能力必须可被关闭：关闭后代码路径与匿名阅读完全一致。

## 2. 分层职责

| 层 | 允许依赖 | 职责 | 禁止 |
| --- | --- | --- | --- |
| `presentation` | application, core/domain | 渲染、交互、无障碍 | 直接发 HTTP、直接写数据库 |
| `application` | core 全部 | 状态编排、缓存策略调用、错误呈现 | 解析 HTML、拼 SQL |
| `routing` | presentation | 深链、返回栈 | 业务逻辑 |
| `core/domain` | 无 | 模型、枚举、纯函数 | IO |
| `core/parser` | domain | HTML → 模型 | 网络、数据库 |
| `core/data` | domain | 远程抓取、本地持久化、映射 | UI 状态 |
| `core/data/auth` | domain, remote | 凭据存储抽象、身份校验、会话状态 | 日志、导出、UI |
| `core/data/editor` | domain, remote | 源码基线、提交、标签读改写 | 自动重试、批量写入 |
| `core/data/forum` | domain, parser | 论坛/讨论区只读解析 | 写入、索引 |
| `core/data/profile` | domain | 公开用户资料读取与内存缓存 | 落库、聚合 |
| `core/sync` | data, parser | 同步调度、预算、冲突处理 | 渲染 |
| `core/search` | data | 查询解析、排序 | 网络 |

依赖方向单向：`presentation → application → core`。core 内部 `sync → data → domain`，`parser → domain`。
凭据只能经 `core/data/auth` 读取；其他模块不得直接持有 API Key。

## 3. 关键模块

### 3.1 `core/data/remote`

- `WikiHttpClient`：Dio 封装，统一 UA、超时、重试、限速。
- `RequestScheduler`：全局**单队列 + 单飞（single-flight）**。同一 URL 在飞行中不重复发起。
- 优先级：`userInteractive` > `syncBackground` > `maintenance`。用户打开词条时可抢占后台任务。
- 取消：`CancelToken` 跟随页面生命周期；离开页面即取消未完成请求。
- 限速与预算见 `docs/SYNC_SPEC.md` 第 5 节。

### 3.2 `core/data/local`

- SQLite（`package:sqlite3` + 手写 SQL，见 ADR 0008），表结构见 `docs/DATA_MODEL.md`。
- 所有写操作走事务；同步批次以 `sync_run` 记录开始/结束，支持中断恢复。
- FTS5 表用显式 SQL 创建，不依赖 ORM 生成器。

### 3.3 `core/parser`

- `ArticleHtmlParser`：输入 `#page-content` HTML，输出 `ArticleDocument`。
- 与 `research/probes/04_parse_poc.py` 保持**同一套规则**；Python 版是参考实现与回归基线。
- 解析器不关心内容分级，分级在 repository 层执行（见 ADR 0007）。

### 3.3.1 媒体

- `MediaPolicy`：图片地址补全与域名白名单（ADR 0017）。
- `MediaLoader`（app）：按可见区域加载图片，并发 2、间隔 80ms、会话 400、仅内存缓存。
- `EmbedPolicy`（core）：iframe 地址补全、B 站 BV/av 与分 P 提取、原视频页生成（ADR 0018）。
- `MediaEmbed`（app）：海报 → 点击后才创建官方播放器 WebView；失败可重试或外链。
- 媒体请求不进入词条预算，但都有独立的并发与数量上限；受限词条不产生任何媒体请求。

### 3.4 `core/sync`

- `SyncCoordinator`：唯一入口，App 生命周期内单实例。
- 三类任务：`bootstrap`、`incremental`、`onDemand(pageId)`。
- 互斥规则：`bootstrap` 未完成时，`incremental` 排队；`onDemand` 始终可执行。
- 失败不重试到底：见 `docs/SYNC_SPEC.md` 第 6 节。

### 3.5 `core/search`

- `SearchQueryParser`：把用户输入拆成 `terms + filters`。
- `SearchIndex`：维护 FTS5 表与标题 trigram 表。
- `SearchRanker`：分层排序，见 `docs/SEARCH_SPEC.md` 第 4 节。

### 3.6 `core/data/auth`（Phase 5，未实现）

- `CredentialStore`：只定义接口（`read/write/delete`），Android 实现走 Keystore；
  `lmwiki_core` 不依赖 Flutter 插件，实现由 app 层注入。
- `AuthRepository`：`verify(key)` → `users.get_me` → 写元数据；状态机见 `docs/AUTH_SPEC.md` 第 4 节。
- **唯一**允许读取 Key 的模块；对外只暴露 `AuthedApiClient`。
- 禁止：把 Key 传给日志、异常、统计或 UI 层。

### 3.7 `core/data/editor` + `core/editor`（Phase 5，未实现）

- `SourceRepository`：`get_one` 取源码与基线；`save` 走 precheck → save → verify（ADR 0013）。
- `TagRepository`：`tags` 全量读改写、站务标签只读、新标签拦截。
- `WriteCoordinator`：串行、单次提交、**不自动重试**；超时进入 `unknownOutcome`。
- `core/editor/wikitext_preview`：本地预览子集，与站点渲染无等价承诺。

### 3.8 `core/community`（Phase 5，只读已实现）

- `CommunityService`：论坛首页 / 板块 / 主题、成员列表第一页、公开用户主页，全部只读。
- 解析器：`CommunityHtmlParser`（论坛、成员、用户主页）、`userReferenceFromElement`（`.printuser`）。
- 缓存：论坛 10 分钟、用户资料 1 小时、成员列表 1 小时，**只在内存**；
  不写入 SQLite、不进入搜索索引与正文缓存（ADR 0019）。
- 请求：走统一调度器（并发 1、间隔 ≥1.2s、计入日预算）；打开主题 1 次请求，
  不预取下一页；词条讨论区只在用户点击时请求。
- 地址边界：`CommunityUrls` 做路径级校验；`www.wikidot.com` 只允许 `/user:info/*`，
  主站只允许 `/forum/*` 与 `/system:members`。

### 3.9 `platform/browser_handoff`（Phase 5，B 层已实现）

- `official_web_entry.dart`：打开前说明「将离开应用」并展示真实域名，确认后交给系统浏览器。
- 只接收 `lostmedia.wikidot.com` / `www.wikidot.com` 的 HTTPS 地址；不接触 Cookie、不注入 JS、不代填表单。
- 与 `data/auth` 完全解耦：浏览器登录不产生 `AccountSession`。
- Chrome Custom Tabs 的专项行为（返回、无浏览器回退）仍需 Android 真机验证（V12）。

## 4. 数据流

### 4.1 首启

```
Splash
 → 读取本地 DB（可能为空）
 → 有索引：直接进首页，后台触发 bootstrap 补齐
 → 无索引：bootstrap（索引 + sitemap）→ 首页可用
```

首屏不等待任何正文请求。

### 4.2 打开词条

```
Route(pageId)
 → 读缓存（restriction 检查 → 命中则渲染）
 → 未命中：入队高优先级请求 → 解析 → 分级检查 → 落库 → 渲染
 → 请求失败：显示缓存（若有，标记 stale）或重试入口
```

### 4.3 增量同步

```
App 启动 / 回到前台（限频）
 → SyncCoordinator.maybeRunIncremental()
 → 条件不满足则退出（间隔、网络、电量）
 → 满足：GET sitemap → diff → 逐个 onDemand(low)
```

## 5. 并发模型

| 约束 | 值 | 理由 |
| --- | --- | --- |
| 同时在飞请求 | 1（全局） | 上游是共享资源，且 Wikidot 对并发不友好 |
| 解析并发 | 2（Isolate） | 单篇解析 <50ms，Isolate 主要用于长文 |
| DB 写入 | 串行（Drift 事务） | 避免 FTS 与主表不一致 |
| 同步任务 | 单实例 | 防止多页面各自触发 |

Isolate 使用：仅当正文 HTML > 200KB 或解析耗时超过 16ms 时切到后台 Isolate；否则同步解析，避免调度开销。

## 6. 错误分类

| 类型 | 例子 | 呈现 | 重试 |
| --- | --- | --- | --- |
| `NetworkUnavailable` | 无网络 | 顶部横幅 + 缓存内容 | 网络恢复后自动 |
| `Timeout` | 90s 超时 | 卡片内联提示 | 用户手动 |
| `HttpError(4xx)` | 404 | 「页面可能已被删除或重命名」 | 不重试 |
| `HttpError(5xx)` | 503 | 「站点暂时不可用」 | 退避 3 次 |
| `RateLimited` | 429 | 静默延后 | 指数退避 |
| `ParseFailure` | 结构变更 | 显示原文入口 + 上报计数 | 不重试 |
| `RestrictedContent` | 命中分级 | 拦截页 | 需用户确认 |
| `StorageFull` | 磁盘满 | 引导清理 | — |

`ParseFailure` 不是崩溃：必须留下可用的降级视图与原文链接。

## 7. 状态管理

Riverpod 约定：

- 每个页面一个 `AsyncNotifier`，不做全局可变单例。
- 同步状态用 `StreamProvider` 暴露给「我的」与页面顶部提示。
- 禁止在 widget 中直接调用 repository；必须经 provider。

## 8. 路由

GoRouter，路径即 slug，但**以 pageId 为真实参数**：

```
/article/:slug?pid=<pageId>
/search?q=
/tag/:tag
/dynamics/:type
/bookmarks
/settings/*
```

Phase 5 已实现（只读社区）：

```
/user/:name?url=<官方主页>&avatar=<官方头像>   用户资料页
/forum                                        论坛板块列表
/forum/c/:id?page=N                           板块主题列表（20 主题/页）
/forum/t/:id                                  主题正文（全部帖子，无分页）
```

未实现、无路由（授权或平台接口缺失）：`/article/:slug/source`、`/article/:slug/edit`。
编辑与发布只能经官方网页入口完成，不在客户端注册路由。

- 深链只接受白名单域名与站内路径。Phase 5 新增并**只允许**以下路径：
  - `www.wikidot.com/user:info/*`（公开用户主页）；
  - `www.wikidot.com/avatar.php`（头像，仅 `MediaLoader`）；
  - `lostmedia.wikidot.com/forum/*`、`/system:members`（论坛与成员列表）。
  `userkarma.php` 不请求（客户端不展示 Karma 图形）。
- **正文图片**是唯一的例外通道（ADR 0017）：`MediaLoader` 只允许
  `https://lostmedia.wdfiles.com/local--files/*`、`/local--resized-images/*`
  与 `https://www.wikidot.com/avatar.php`；不进入页面请求调度器，单独限流
  （并发 2、间隔 80ms、会话 400、单张 8MB），且不做离线落盘。
  头像只允许 `avatar.php` 重定向到 Wikidot 官方 CDN
  `https://d2qhngyckgiutd.cloudfront.net/*`（ADR 0024）；其他跨域（含第三方头像）拒绝。
- 官方登录入口是 `https://www.wikidot.com/default--flow/login__LoginPopupScreen?originSiteId=4979479`，
  由官方页面自行渲染与提交；`/account/settings` 只是设置页，不能当作登录入口。
  客户端不注入脚本、不代填、不读取 Cookie/密码/验证码；官方网页会话不等于 App 登录态。
  Wikidot 原生表单可在受控 WebView 中使用；指向第三方社交登录的顶层导航会被拦截。
- 若 slug 与 pageId 冲突（页面被重命名），以 pageId 为准并跳转新 slug；
  当前由 `LmWikiRepository.canonicalSlug(slug:pageId:)` 提供校正能力，
  Phase 3 的 `/article/:slug?pid=` 只做参数校验，自动跳转在 P4-03 接入。
- `/article/:slug/edit` 的守卫顺序：登录态 → 读写 Key → API 可用 → `编辑保护` → 受限内容，
  任一失败即重定向到说明页，不进入编辑器。

## 9. 性能预算（V1.0 目标，Android 真机验证）

| 指标 | 目标 |
| --- | --- |
| 冷启动到首页可交互 | < 1.5s（已有索引） |
| 首页首帧 | < 300ms |
| 打开缓存词条 | < 150ms |
| 打开未缓存词条（网络好） | < 2.5s 首屏可见 |
| 列表滚动 | 稳定 60fps |
| 全量索引写入（1315 条） | < 1.5s |
| 搜索响应（本地） | < 50ms |
| 数据库体积（索引 + 全文，无正文） | < 40MB |

超出预算时优先降级：关闭正文全文索引 → 只索引标题与标签。

Phase 3 已实现本地采样（`apps/lmwiki_app/lib/core/perf_trace.dart`），记录
`first_frame`、`bootstrap`、`sync`、`search` 四项耗时，写入应用私有目录的 `perf.json`。
该文件只在本地保留，不上报、不在普通界面展示；Android 真机基线待设备接入后补测。

## 10. 可观测性

- 本地诊断日志（仅开发/测试构建）：请求次数、解析失败、未支持块类型。
- 性能样本 `perf.json`：启动、首帧、同步、搜索耗时，仅本地。
- 不采集用户行为，不上报个人信息。
- 用户可在「我的 → 同步状态」查看：上次同步、变更数、失败数、缓存体积。

## 11. 构建与仓库布局

```
apps/lmwiki_app/            Flutter 应用
packages/lmwiki_core/       纯 Dart 数据引擎
packages/lmwiki_core/test/  单元测试 + 黄金样本回归
research/                   Python 研究工具（不参与构建）
docs/                       规格与决策
```

- `lmwiki_core` 通过 path 依赖被 app 引用。
- 黄金样本放在 `packages/lmwiki_core/test/fixtures/`，由 `research/fixtures/` 同步而来（脚本拷贝，人工确认）。
- CI（后续）：`dart analyze`、`dart test`、`flutter test`、解析回归。

### 11.1 平台支持矩阵（ADR 0010）

| 平台 | 定位 | 当前验证状态 |
| --- | --- | --- |
| Android | **唯一正式开发 / 测试 / 发布目标** | Phase 3 真机验收 |
| macOS | 辅助开发调试（`flutter run -d macos`） | 可构建运行，不计入移动端验收 |
| iOS | 延期，保留工程与跨平台代码 | 未验证（不装 Runtime、不配签名） |

- 业务与数据层不得出现 Android 专属分支；平台差异用 Flutter 标准能力判断。
- 移动端 SQLite 运行时策略见 ADR 0011：Android 打包预编译 libsqlite3（含 FTS5），
  macOS 调试用系统 SQLite。

## 12. 不引入的东西

| 不引入 | 原因 |
| --- | --- |
| 后端服务 | 1315 篇不需要；合规成本高（ADR 0001） |
| **自建**账号体系 | 身份必须来自 Wikidot；登录只用 API Key（ADR 0012、0014） |
| 网页登录 / cookie 复用 | 未公开机制，需明文密码或等效凭据（ADR 0012） |
| 论坛写入适配层 | 无受支持接口；原生写入 `deferred`，只做只读与官网页入口（ADR 0015） |
| 用户画像与成员数据库 | 个人信息最小化（ADR 0014） |
| 远程配置 | 增加攻击面；分级规则随包发布 |
| WebView 渲染正文 | 安全与搜索需求冲突（ADR 0002） |
| 自研分词模型 | 实验证明单字切分已足够（ADR 0003） |

**唯一例外**：官方站外播放器（`player.bilibili.com/player.html`，移动 UA 下会自动
跳转到 `www.bilibili.com/blackboard/webplayer/mbplayer.html`）在一个隔离、受控的
WebView 中加载，仅用于媒体播放，不承载正文、不注入 Bridge、不共享账号（ADR 0018）。


