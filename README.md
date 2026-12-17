# LMWiki CN

失传媒体中文维基（Lost Media CN Wiki）的非官方 Android 客户端，使用 Flutter 与纯 Dart 数据引擎实现。

> **非官方项目**：本项目由社区独立开发，未获得失传媒体中文维基站务的官方客户端身份或品牌授权，不代表站点立场。
> 词条内容版权归原作者；正文文本采用 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/deed.zh) 授权，详见 [内容策略](docs/CONTENT_POLICY.md)。
> 开发者：BillWGong（独立社区项目维护者）。

- 官网：<https://lmwiki.lz-s.cn>
- Android 下载：<https://lmwiki.lz-s.cn/downloads/lmwiki-5.5.1-arm64.apk>
- 反馈：[GitHub Issues](https://github.com/BillWGong/lmwiki-cn/issues)
- 代码许可：[GPL-3.0](LICENSE)

## 当前状态

| 阶段 | 内容 | 状态 |
| --- | --- | --- |
| Phase 0–1 | 技术调研、产品规格与技术架构 | 已完成 |
| Phase 2 | Dart 数据引擎 `packages/lmwiki_core` | 已完成 |
| Phase 3 | Flutter 客户端基础框架 | 已完成，Android 真机验收 |
| Phase 4 | 核心页面与阅读增强 | 已完成 |
| Phase 4.5 | 社区能力专项研究 | 研究完成，账号写入待站务授权 |
| Phase 5 | 社区只读、官方网页入口与客户端完善（5.1–5.4） | 已实现，持续真机验证 |
| Phase 5.5 | 自有后台（Banner/公告/远程配置/使用统计）与管理端 | 已部署运行 |
| Phase 6 | 测试与发布审查 | 未开始 |

当前稳定版本为 `0.1.0` 公开测试版（`main` 分支）。平台策略为 **Android First**：Android 是唯一正式开发、测试与发布目标（最低 Android 7.0，ARM64）；macOS 仅用于开发调试；iOS 保留工程代码但延期支持，暂不提供安装包。

## 下载与安装

| 项 | 值 |
| --- | --- |
| 版本 | 0.1.0（公开测试版；调试证书签名） |
| 安装包 | `lmwiki-5.5.1-arm64.apk`，约 22.2 MB |
| 架构 | ARM64（`arm64-v8a`） |
| 系统要求 | Android 7.0 及以上 |
| SHA-256 | `d63c8aeaedeffc045bc97e7352a0c08f3bd10f2e08ed64b8c1a0d980bbef1bcb` |

官网提供直链下载：<https://lmwiki.lz-s.cn>。下载后在通知栏或文件管理器中打开；首次安装可能需要在系统设置中允许浏览器或文件管理器「安装未知应用」。

暂未上架任何应用商店；iOS 与 macOS 版本暂未提供。

## 已实现功能

### 阅读与离线

- 词条原生渲染：标题、目录、脚注、图库、图片查看器、视频海报与长图折叠；
- 明暗主题、黑体/宋体、字号与行距可调，阅读进度、返回顶部与原文链接复制；
- 已读词条与索引保存在本机；缓存先展示、再按 TTL / sitemap 水位 / 最近编辑静默验证；
- 断网可继续阅读已缓存词条；每日请求上限可关闭，但仍保留串行请求、请求间隔、失败退避与 429 处理。

### 搜索与探索

- 首启只同步轻量索引，不预取全站正文；正文按需获取；
- 中文全文搜索：标题、标签与已缓存正文统一检索，两字关键词也可命中；
- 本地探索入口：随机、最近搜索、订阅标签与类型/状态/年代筛选。

### 社区只读与官方网页

- 论坛、板块、主题与讨论区原生只读；词条讨论入口与全站通告原生页；
- 用户公开资料只读展示（公开用户名、官方头像、注册/加入时间、公开简介、公开网站等），仅在内存缓存；
- 登录、编辑、发帖、回复等操作通过官方网页完成，可选择内置浏览器、Custom Tabs 或外部浏览器；
- B 站官方播放器在受控容器中加载，不承载正文、不注入 Bridge、不共享凭据，导航逐跳校验。

### 账号与登录机制

- 本项目**不建立独立账号体系**；阅读、搜索、收藏与离线缓存无需登录；
- 应用内登录使用 Wikidot 官方登录页；登录状态只依据页面可见的登录区域判断，无法确认时保持未确认，不伪造登录态；
- 仅在本机设置缓存上次确认的公开身份（用户名、主页 URL、头像 URL、确认时间），用于冷启动展示后静默复验；
- 不读取或导出浏览器 Cookie / 表单 / 密码 / 验证码，不保存 API Key，不将账号资料写入 SQLite。

### 隐私与使用统计（需用户同意）

- 首次启动展示「隐私与统计」说明，用户必须选择「同意并继续」或「仅阅读，不参与统计」；未同意时不发送任何事件；
- 同意后只上报四类白名单事件：`app_open`、`app_foreground`（每日每安装至多一条）、`article_open`（词条 slug，逐次）、`session_signed_in`（应用内登录后的 Wikidot 公开用户名，每日每用户至多一条），以及随机安装标识、应用版本与平台；
- **不上报**正文、标题、搜索词、阅读位置、收藏、Cookie、登录凭据或硬件标识；统计数据库不保存 IP；
- 原始事件在服务端保留 90 天并自动删除；后台只提供设备活跃量、登录用户与词条打开排行，设备活跃量不等于真实用户人数；
- 可在应用内「设置 → 隐私与统计」随时关闭统计、查看或重置匿名标识；关闭后立即停止上报并清空内存队列。

详见 [隐私与数据边界](docs/PRIVACY.md) 与 [ADR 0031](docs/adr/0031-privacy-analytics.md)。

### 尚未实现 / 范围外

- 论坛、讨论区与词条的原生发帖、回复、编辑与标签写入（目前通过官方网页入口完成，`deferred`）；
- Wikidot API Key 的采集、保存与写入路径（待站务授权后另行评估）；
- 正文内搜索、词条历史版本、主动离线下载、分享卡片、搜索简繁/越南语归一化；
- iOS / macOS 安装包与桌面正式支持；
- 后台的版本管理、反馈提交与客户端对远程 Banner / 公告配置的读取（客户端目前只接入使用统计接口）。

## 从源码构建

环境：Flutter（Dart SDK `^3.13.5`，见 `apps/lmwiki_app/pubspec.yaml`）、Android SDK、JDK 17；研究脚本使用 Python 3.9+；后台使用 Python 3.9+；管理端使用 Node 20+。

### Android 客户端

```bash
cd apps/lmwiki_app
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

产物位于 `apps/lmwiki_app/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`。
当前公开测试版使用调试证书签名；仓库不包含任何签名文件，正式发布请自行配置 `key.properties`（已被 `.gitignore` 忽略）。

### 数据引擎

```bash
cd packages/lmwiki_core
dart pub get
dart analyze
dart test
dart run bin/lmwiki.dart --db /tmp/lmwiki.db sync
dart run bin/lmwiki.dart --db /tmp/lmwiki.db search KANG
```

### 后台服务与管理端

```bash
cd services/lmwiki_server
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/python -m pytest -q

cd ../../apps/lmwiki_admin
npm ci
npm run build
```

部署模板与说明见 [deploy/baota/README.md](deploy/baota/README.md)；`LMWIKI_ADMIN_TOKEN` 只放在部署环境变量中，不要写入仓库。官网 `apps/lmwiki_web` 为无外部依赖的静态站点。

## 目录结构

```text
apps/
  lmwiki_app/        Flutter Android 客户端（含测试与设计系统）
  lmwiki_admin/      React + Vite 后台管理端
  lmwiki_web/        官网静态单页
packages/
  lmwiki_core/       纯 Dart 数据引擎（解析、SQLite/FTS5、同步、社区只读）
services/
  lmwiki_server/     FastAPI + SQLite 后台服务
research/
  probes/            可重复运行的研究脚本
  fixtures/          公开页面夹具与 manifest（含来源、版本、SHA-256）
  reports/           实验输出（JSON / Markdown）
docs/                产品、架构、设计、数据与授权文档，ADR 0001–0031
deploy/baota/        宝塔部署模板
prototypes/          设计原型 HTML
.trae/skills/        项目级设计审查技能（各自保留 LICENSE）
```

## 文档导航

- 状态与反馈：[项目状态](docs/PROJECT_STATE.md)、[真机反馈记录](docs/USER_FEEDBACK.md)
- 产品与设计：[产品规格](docs/PRODUCT_SPEC.md)、[设计系统](docs/DESIGN_SYSTEM.md)、[动效系统](docs/MOTION_SYSTEM.md)、[性能](docs/PERFORMANCE.md)
- 架构与数据：[技术架构](docs/ARCHITECTURE.md)、[数据模型](docs/DATA_MODEL.md)、[同步规格](docs/SYNC_SPEC.md)、[搜索规格](docs/SEARCH_SPEC.md)、[渲染规格](docs/RENDERER_SPEC.md)
- 网络与后台：[网络与端点](docs/NETWORK.md)、[后台平台](docs/ADMIN_SYSTEM.md)、[部署说明](deploy/baota/README.md)
- 社区与隐私：[内容授权与安全策略](docs/CONTENT_POLICY.md)、[隐私与数据边界](docs/PRIVACY.md)、[认证规格](docs/AUTH_SPEC.md)、[社区能力研究](docs/COMMUNITY_RESEARCH.md)、[论坛规格](docs/FORUM_SPEC.md)、[用户资料规格](docs/USER_PROFILE_SPEC.md)、[编辑规格](docs/EDITOR_SPEC.md)
- 过程记录：[任务拆分](docs/TASKS.md)、[检查清单](docs/CHECKLIST.md)、[架构决策 ADR 0001–0031](docs/adr/)

## 研究复现

环境：Python 3.9+，依赖 `beautifulsoup4`、`lxml`，可选 `jieba`。

```bash
python3 -m venv .venv
./.venv/bin/pip install beautifulsoup4 lxml jieba
./.venv/bin/python research/probes/01_probe_site_structure.py
./.venv/bin/python research/probes/04_parse_poc.py
./.venv/bin/python research/probes/09_quality_metrics.py
```

- 首次运行会真实抓取，间隔 ≥1.2s，单脚本预算 ≤40 次请求；缓存落在 `research/.cache/`（已忽略）。
- 受限词条（含「成人内容」「血腥内容」标签）不落盘正文快照，只保留结构性统计。

## 许可证与第三方资源

- **项目代码**：GNU General Public License v3.0，见 [LICENSE](LICENSE)。
- **词条文本**：CC BY-SA 4.0；`research/fixtures/` 与 `research/reports/` 中的公开词条样本保留来源 URL、版本、抓取时间与 SHA-256，见 [manifest.json](research/fixtures/manifest.json)。
- **媒体资源**：词条内图片、音频与站外视频仅作外链，不随仓库分发；其授权可能不同于正文，以原站页面为准。
- **字体**：随包内置的 Noto Sans / Noto Serif 越南语子集采用 SIL Open Font License 1.1（见 `apps/lmwiki_app/assets/fonts/OFL.txt`），字体文件单独适用 OFL，不受 GPL 约束。
- **社区夹具与研究报告**：`research/fixtures/community/` 与 `research/reports/` 包含少量公开页面快照或片段（可能含公开用户名、公开用户资料结构、论坛帖子摘要）仅用于离线解析回归；个人字段已替换为测试占位。如相关权利人或当事人提出异议，我们会移除或替换为合成夹具。
- **第三方依赖**：Flutter、Dart、Python、Node 依赖遵循各自许可证；`.trae/skills/` 下的第三方设计技能保留原始 LICENSE 与 NOTICE。
- **品牌**：未获得原站 Logo 书面许可前不使用或打包原站 Logo；应用使用自绘占位标识 ArchiveMark，且不暗示官方身份。

## 参与与反馈

- Bug、兼容性与功能建议请通过 [GitHub Issues](https://github.com/BillWGong/lmwiki-cn/issues) 反馈，并附复现步骤、应用版本、Android 版本与设备型号（无需提供账号凭据或 Cookie）。
- 安全或隐私问题请先通过 GitHub 私下联系维护者，不要公开提交漏洞细节或任何凭据。
- 欢迎提交 Pull Request；请先阅读 [AGENTS.md](AGENTS.md) 中的工程约束，运行相关测试，并确保不与 GPL-3.0 许可冲突。
