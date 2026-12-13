# LMWiki CN

失传媒体中文维基（Lost Media CN Wiki）的第三方开源跨平台移动客户端，Flutter 实现。
**平台策略 Android First**：Android 是 V1.0 唯一正式开发、测试与发布目标；
macOS 仅作辅助开发调试；iOS 延期支持（见 [ADR 0010](docs/adr/0010-android-first.md)）。

> **非官方项目**：本项目由社区独立开发，尚未获得站务的官方客户端身份或品牌授权。
> 所有词条内容版权归原作者，正文以 CC BY-SA 4.0 授权，详见 [内容策略](docs/CONTENT_POLICY.md)。
>
> 开发者：BillWGong（独立社区项目维护者）。

## 当前状态

| 阶段 | 内容 | 状态 |
| --- | --- | --- |
| Phase 0 | 技术调研与可行性验证 | 已完成 |
| Phase 1 | 产品规格与技术架构 | 已完成（评审通过） |
| Phase 2 | Dart 数据引擎 | 已完成（98 项测试通过，1 项真实上游测试默认跳过） |
| Phase 3 | Flutter 客户端基础框架 | 已完成（Android 真机验收，见 `docs/CHECKLIST.md` 第 7 节） |
| Phase 4 | 核心页面与阅读增强 | 已完成（阶段验收通过，基线 `b7ddcb9`） |
| Phase 4.5 | 社区能力专项研究 | 研究已完成（账号与写入待授权，见第 8 节） |
| Phase 5 | 社区能力 | 进行中：论坛/用户资料只读与官方网页入口已实现；账号与写入待授权 |
| Phase 5.1–5.4 | 客户端完善 | 开发完成，真机待负责人验收（分支 `phase5.4/client-polish`） |
| Phase 5.5 | 后台管理平台 | 本地 FastAPI + React 管理端完成；生产部署待服务器信息 |

当前可交付物：研究脚本、真实样本、实验报告、规格文档、纯 Dart 数据引擎
`packages/lmwiki_core`，以及 Flutter 客户端 `apps/lmwiki_app`。

社区能力分两层：**只读面已实现**（论坛、词条讨论区、公开用户资料、官方头像），
**账号与写入未实现**——官方 API 需要用户持 API Key 且站点开启 API access，两项均未确认；
发帖、回复与编辑只能经官方网页入口完成。

### 运行客户端（Android）

```bash
export PATH="$HOME/development/flutter-sdk/bin:$PATH"
cd apps/lmwiki_app
flutter pub get
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell am start -n community.lmwiki.lmwiki_app/.MainActivity
```

- SQLite 由 `package:sqlite3` 的 build hooks 打包（含 FTS5），不依赖系统库。
- macOS 仅用于开发调试：该平台通过 `hooks.user_defines` 使用系统 SQLite，
  见 [ADR 0011](docs/adr/0011-sqlite-mobile-runtime.md)。
- 客户端不预取全站正文：首启只同步轻量索引，正文按需获取。

## 文档导航

**研究**

- [Phase 0 研究报告](docs/RESEARCH.md)：上游结构、能力矩阵、解析与搜索实验、风险
- [研究脚本](research/probes/)：可重复运行，自带缓存与请求预算
- [测试夹具](research/fixtures/manifest.json)：7 篇可追溯的公开词条正文

**规格**

| 文档 | 解决的问题 |
| --- | --- |
| [产品规格](docs/PRODUCT_SPEC.md) | 五个 Tab 的信息架构、数据来源、验收条件 |
| [技术架构](docs/ARCHITECTURE.md) | 分层、模块、并发、错误分类、性能预算 |
| [设计系统](docs/DESIGN_SYSTEM.md) | Tokens、组件、页面线框、无障碍 |
| [数据模型](docs/DATA_MODEL.md) | 实体、主键、枚举、迁移、生命周期 |
| [同步规格](docs/SYNC_SPEC.md) | Bootstrap、按需获取、增量、请求预算 |
| [搜索规格](docs/SEARCH_SPEC.md) | 索引结构、查询解析、排序分层、边界 |
| [渲染规格](docs/RENDERER_SPEC.md) | 块映射、质量指标、降级策略、黄金测试 |
| [内容策略](docs/CONTENT_POLICY.md) | 授权边界、分级强制、安全边界、写入与凭据边界 |
| [社区能力研究](docs/COMMUNITY_RESEARCH.md) | Wikidot API 能力、五态矩阵、待授权清单 |
| [认证规格](docs/AUTH_SPEC.md) | API Key、会话状态、Keystore、私有分区 |
| [编辑规格](docs/EDITOR_SPEC.md) | 源码、预览、差异、冲突、标签、草稿 |
| [论坛规格](docs/FORUM_SPEC.md) | 板块/主题/回复只读、举报与提醒 |
| [用户资料规格](docs/USER_PROFILE_SPEC.md) | 用户名引用、公开资料、隐私边界 |
| [设计 Skills 记录](docs/SKILLS.md) | Phase 5.2 四个设计技能来源、版本与对具体决策的影响 |
| [任务拆分](docs/TASKS.md) | Phase 2–6 的任务、依赖与范围冻结 |
| [后台平台](docs/ADMIN_SYSTEM.md) | Phase 5.5 API、管理端、安全边界与部署状态 |
| [检查清单](docs/CHECKLIST.md) | 阶段验收、交叉审查、待授权验证清单 |
| [架构决策](docs/adr/) | ADR 0001–0024 |

## 关键结论

| 项 | 结果 |
| --- | --- |
| 数据源 | 匿名解析公开 HTML；XML-RPC 需要 API Key（401） |
| 词条量 | 1315 篇，`/all:all` 单请求可得全部标题与标签 |
| 页面身份 | 每页暴露稳定 `pageId`（含归档页），slug 只作寻址 |
| 增量同步 | sitemap `lastmod` 与页面编辑时间一致；近 7 天 32 篇变更 |
| 解析质量 | 3-gram 召回 98.8%、精确 96.3%、结构保真 100%、未支持块 0 |
| 中文搜索 | FTS5 `unicode61` + 单字切分，500 万字索引 25.2MB，召回 14/15 |
| 架构 | 纯客户端 + 本地优先，首启只同步索引，正文按需获取 |
| 社区能力 | 官方 XML-RPC 需用户 API Key + 站点开启 API access；论坛写入无受支持接口（暂缓）；头像有官方体系（`avatar.php`） |

## 目录结构

```
AGENTS.md                  项目背景、开发原则、工程约束
README.md                  本文件
docs/
  RESEARCH.md              Phase 0 研究报告
  PRODUCT_SPEC.md          产品规格
  ARCHITECTURE.md          技术架构
  DESIGN_SYSTEM.md         设计系统
  DATA_MODEL.md            数据模型
  SYNC_SPEC.md             同步规格
  SEARCH_SPEC.md           搜索规格
  RENDERER_SPEC.md         渲染规格
  CONTENT_POLICY.md        授权与内容策略
  COMMUNITY_RESEARCH.md    Phase 4.5 社区能力研究
  AUTH_SPEC.md             认证与凭据规格
  EDITOR_SPEC.md           编辑与标签规格
  FORUM_SPEC.md            论坛与讨论区规格
  USER_PROFILE_SPEC.md     用户资料规格
  TASKS.md                 任务拆分
  CHECKLIST.md             阶段检查清单
  adr/                     0001–0015
research/
  probes/                  可重复运行的研究脚本
  fixtures/                可追溯的正文样本 + manifest
  reports/                 实验输出（JSON / Markdown）
```

Phase 2 已新增，Phase 3 将新增：

```
apps/lmwiki_app/           Flutter 应用（Phase 3）
packages/lmwiki_core/      纯 Dart 数据引擎（已完成）
```

## 数据引擎

```bash
cd packages/lmwiki_core
dart pub get
dart analyze
dart test                  # 默认全部离线；真实上游测试需 LMWIKI_LIVE_TEST=1

dart run bin/lmwiki.dart --db /tmp/lmwiki.db sync
dart run bin/lmwiki.dart --db /tmp/lmwiki.db search KANG
dart run bin/lmwiki.dart --db /tmp/lmwiki.db article /phigros --offline
dart run bin/lmwiki.dart --db /tmp/lmwiki.db stats
dart run bin/lmwiki.dart --db /tmp/lmwiki.db doctor
```

约束：不依赖 Flutter、不依赖 Python 运行时、不依赖独立后端；
全局单并发、请求间隔 ≥1.2s、日预算 120 次并持久化；受限正文不获取、不缓存、不索引。

## 复现研究

环境：Python 3.9+，依赖 `beautifulsoup4`、`lxml`，可选 `jieba`。

```bash
python3 -m venv .venv
./.venv/bin/pip install beautifulsoup4 lxml jieba

./.venv/bin/python research/probes/01_probe_site_structure.py
./.venv/bin/python research/probes/02_probe_articles.py
./.venv/bin/python research/probes/03_sync_signals.py
./.venv/bin/python research/probes/04_parse_poc.py
./.venv/bin/python research/probes/05_search_bench.py
./.venv/bin/python research/probes/05b_search_scale.py
./.venv/bin/python research/probes/06_policy.py
./.venv/bin/python research/probes/07_http_semantics.py
./.venv/bin/python research/probes/08_probe_forum_assets.py
./.venv/bin/python research/probes/09_quality_metrics.py
./.venv/bin/python research/probes/10_page_identity.py
```

- 首次运行会真实抓取，间隔 ≥1.2s，单脚本预算 ≤40 次请求；缓存落在 `research/.cache/`（已 gitignore）。
- 重复运行直接读缓存。
- `09_quality_metrics.py` 与 `10_page_identity.py` 零网络或仅 1 次请求。
- 含 `成人内容` / `血腥内容` 的样本只输出结构统计，不落盘正文。

## 数据与授权

- 词条文本：CC BY-SA 4.0（`/system:cc`）。
- 词条内图片 / 音频：**未必**遵循该协议，客户端只做外链。
- 视频：B 站外链，版权不归站点。
- `research/fixtures/` 保留来源 URL、版本号、抓取时间与 SHA-256，见 `manifest.json`。

## 参与

Phase 2、Phase 3、Phase 4 已完成并通过验收（见 [检查清单](docs/CHECKLIST.md) 第 5、7、10 节）。
Phase 5 的只读社区能力已实现（见第 12 节）；账号、源码编辑与写入需先完成第 9 节的授权项。
如发现新的内容结构或数据源，请附可重复运行的脚本与样本。
