# LMWiki CN

**失传媒体中文维基的 Android 客户端。** 用手机查词条、读正文、搜内容、逛论坛，没有网络也能看已经读过的内容。

> **非官方项目**：本项目由社区独立开发，未获得失传媒体中文维基站务的官方客户端身份或品牌授权，不代表站点立场。
> 词条内容来自失传媒体中文维基，版权归原作者；正文文本采用 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/deed.zh) 授权。

<p align="center">
  <a href="https://lmwiki.lz-s.cn/downloads/lmwiki-0.2.0-arm64.apk"><img src="https://img.shields.io/badge/下载-Android%20APK-0F766E?style=for-the-badge&logo=android&logoColor=white" alt="下载 Android APK"></a>
  <a href="https://lmwiki.lz-s.cn"><img src="https://img.shields.io/badge/官网-lmwiki.lz--s.cn-101010?style=for-the-badge" alt="官网"></a>
  <a href="https://github.com/BillWGong/lmwiki-cn/issues"><img src="https://img.shields.io/badge/反馈-GitHub%20Issues-101010?style=for-the-badge&logo=github&logoColor=white" alt="问题反馈"></a>
  <a href="LICENSING.md"><img src="https://img.shields.io/badge/代码许可-BPL--1.0（源码可用）-0F766E?style=for-the-badge" alt="BPL-1.0"></a>
</p>

<p align="center">
  <img src="docs/readme/banner.png" alt="LMWiki CN 界面示意：首页、词条阅读与社区动态" width="100%">
</p>

## 界面预览

<p align="center">
  <img src="docs/readme/demo-reading.gif" alt="界面动效示意：首页 → 探索 → 词条 → 目录 → 深色阅读" width="300">
  &nbsp;&nbsp;
  <img src="docs/readme/demo-more.gif" alt="界面动效示意：社区 → 收藏 → 设置" width="300">
</p>
<p align="center"><sub>界面动效示意：首页 → 探索 → 词条 → 目录 → 深色阅读；社区 → 收藏 → 设置（截图使用测试数据）</sub></p>

<p align="center">
  <img src="docs/readme/home.png" alt="首页" width="180">
  <img src="docs/readme/explore.png" alt="探索" width="180">
  <img src="docs/readme/article.png" alt="词条阅读" width="180">
  <img src="docs/readme/community.png" alt="社区动态" width="180">
</p>
<p align="center"><sub>首页 · 探索 · 词条阅读 · 社区动态</sub></p>

<p align="center">
  <img src="docs/readme/toc.png" alt="词条目录" width="180">
  <img src="docs/readme/article-dark.png" alt="深色阅读" width="180">
  <img src="docs/readme/bookmarks.png" alt="收藏与历史" width="180">
  <img src="docs/readme/settings.png" alt="设置" width="180">
</p>
<p align="center"><sub>词条目录 · 深色阅读 · 收藏与历史 · 设置</sub></p>

## 它能做什么

- **读词条**：原生排版，不是把网页套壳；目录、脚注、图库、图片查看器、视频海报与长图折叠都支持。黑体 / 宋体、字号、行距和明暗主题可按习惯调整。
- **离线看**：读过的词条和索引留在手机里，没网也能继续看；回到网络后自动检查更新。
- **搜内容**：标题、标签和已缓存正文都能搜，两个字的关键词也能搜到；探索页可按标签、类型、状态与年代筛选。
- **逛社区**：论坛、讨论区、通告和用户公开主页可只读浏览；登录、发帖、回复、编辑通过官方网页完成，不接管你的账号会话。
- **看公告与活动**：首页展示后台发布的公告条与活动 Banner，重要公告首次启动时弹窗提醒；Banner 可直达词条、论坛、通告或站外页面。
- **克制不打扰**：没有广告、没有推送轰炸；请求有间隔和每日上限（可在设置中关闭上限，但保留访问间隔与失败退避）。
- **隐私可控**：不登录也能阅读、搜索、收藏；使用统计需要你首次明确同意，随时可以关闭或重置匿名标识。

## 下载与安装

| 项目 | 说明 |
| --- | --- |
| 当前版本 | 0.2.0 正式版（新增应用内更新，调试证书签名，兼容旧版覆盖升级） |
| 安装包 | `lmwiki-0.2.0-arm64.apk`，约 22.7 MB |
| 系统要求 | Android 7.0 及以上，ARM64 设备 |
| 下载地址 | <https://lmwiki.lz-s.cn/downloads/lmwiki-0.2.0-arm64.apk> |
| 官网 | <https://lmwiki.lz-s.cn> |
| SHA-256 | `67895fdb236f548c15dca66966de418b74d220f290acd0a41a828734bf25448c` |

安装步骤：

1. 点击上方下载按钮，或在手机浏览器打开官网 <https://lmwiki.lz-s.cn> 下载 APK；
2. 下载完成后在通知栏或文件管理器里打开安装包；首次安装可能需要在系统设置中允许浏览器或文件管理器「安装未知应用」；
3. 打开应用即可使用。首次启动会询问是否参与使用统计，可按你的意愿选择。

暂未上架任何应用商店；iOS 与 macOS 版本暂未提供。

## 账号与隐私

**需要登录吗？** 不需要。阅读词条、搜索、收藏、历史记录和离线缓存都可以直接使用。

**想登录 Wikidot 账号？** 在「我的」点击「登录 Wikidot」，会在应用内打开 Wikidot 官方登录页。应用只依据页面可见区域判断登录状态，仅在本机记住公开的用户名、主页地址、头像地址与确认时间，用于下次启动恢复展示；**不读取或保存密码、验证码、Cookie、API Key**。发帖、回复、编辑词条仍在官方网页中完成，客户端不代为提交。

**使用统计收集什么？** 首次启动会显示「隐私与统计」说明，你可以选择「同意并继续」或「仅阅读，不参与统计」；未同意时不会发送任何事件。同意后只上报：

- 启动、回到前台（每天每台设备至多一条）；
- 打开的词条标识（slug，逐次计数）；
- 应用内登录后的 Wikidot **公开用户名**（每天每用户至多一条）；
- 应用版本、系统平台与随机生成的安装标识。

不会上传正文、标题、搜索词、阅读记录、收藏、Cookie、登录凭据或硬件标识；统计数据库不保存 IP。服务端原始事件保留 90 天后自动删除。你可以在「设置 → 隐私与统计」随时关闭统计、查看或重置匿名标识，关闭后立即停止上报。

应用启动或下拉刷新时会从自有后台读取公告、首页 Banner 与开关配置；这类请求不携带设备标识、账号或阅读数据。

完整说明见 [隐私与数据边界](docs/PRIVACY.md) 与 [ADR 0031](docs/adr/0031-privacy-analytics.md)。

## 常见问题

**这是官方客户端吗？** 不是。LMWiki CN 是社区志愿者开发的第三方客户端，与站点运营方没有隶属关系，也没有使用官方身份或品牌授权。

**为什么只有 Android？** 项目采用 Android 优先策略，目前只在 Android 真机上开发与验收；iOS 保留工程代码但延期支持，桌面端暂未提供安装包。

**怎么更新？** 0.2.0 起可在「设置 → 检查更新」或启动提示中查看更新日志、下载并校验安装包，再交由 Android 系统安装器覆盖升级；也可手动下载新的 APK 覆盖安装。收藏、历史、登录会话与设置会保留。当前仍使用调试证书签名，可以直接覆盖升级旧版本。

**会收费或有广告吗？** 不会。应用免费、无广告、无内购。

**发现问题或有建议？** 欢迎到 [GitHub Issues](https://github.com/BillWGong/lmwiki-cn/issues) 反馈，请附应用版本、Android 版本与设备型号；不要附带账号密码、Cookie 或 API Key。安全或隐私问题请先通过 GitHub 私下联系维护者。

**有没有还没做的功能？** 原生发帖 / 回复 / 编辑与标签写入、API Key 写入、正文内搜索、词条历史版本、主动离线下载、iOS / macOS 安装包等尚未实现；应用内不会把这些显示为已支持。

## 授权（分范围授权）

自 v0.2.1 起，仓库采用**分范围授权（Mixed Licensing）**，完整说明见 [LICENSING.md](LICENSING.md) 与 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

- **原创程序代码**：客户端、数据引擎、服务端、管理端、官网与研究脚本中的原创代码，采用 **BillW Public License 1.0**（SPDX：`LicenseRef-BillW-1.0`，见 [LICENSE](LICENSE)）。BPL 属于 **source-available（源码可用）许可证，不是 OSI 认可的开源许可证**；仅覆盖项目有权重新授权的原创代码。
- **历史 GPL 版本**：v0.1.0、v0.1.1、v0.2.0 及对应标签仍按 **GPL-3.0** 提供，既有接收者的权利不受影响；GPL 全文保留在 [LICENSES/GPL-3.0.txt](LICENSES/GPL-3.0.txt)。
- **Wiki 内容**：词条文本、真实夹具与衍生数据按 **CC BY-SA 4.0** 保留，不重新授权为 BPL；`research/fixtures/` 与 `research/reports/` 中的公开词条样本保留来源 URL、版本、抓取时间与 SHA-256，见 [manifest.json](research/fixtures/manifest.json)。受限词条（成人 / 血腥）未保存正文快照，只保留结构统计。
- **媒体资源**：词条内的图片、音频与站外视频仅作外链，不随仓库分发；其授权可能不同于正文，请以原站页面为准。
- **字体**：内置的 Noto Sans / Noto Serif 越南语子集采用 SIL Open Font License 1.1（见 `apps/lmwiki_app/assets/fonts/OFL.txt`），字体文件单独适用 OFL，不纳入 BPL。
- **第三方依赖**：Flutter、Dart、AndroidX、Python、Node 等依赖遵循各自许可证；`.trae/skills/` 下的第三方设计技能保留原始 LICENSE 与 NOTICE，不纳入 BPL。
- **截图、图片与品牌**：`docs/screenshots/`、官网图形素材等不默认纳入 BPL，权利由各自权利人保留；未获得原站 Logo 书面许可前不使用或打包原站 Logo，应用使用自绘占位标识 ArchiveMark，且不暗示官方身份。

## 从源码构建（开发者）

<details>
<summary>展开查看环境要求、构建命令与测试</summary>

环境：Flutter（Dart SDK `^3.13.5`，见 `apps/lmwiki_app/pubspec.yaml`）、Android SDK、JDK 17；Python 3.9+；Node 20+。

**Android 客户端**

```bash
cd apps/lmwiki_app
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 --split-per-abi
```

产物位于 `apps/lmwiki_app/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`。仓库不包含任何签名文件；正式发布请自行配置 `key.properties`（已被 `.gitignore` 忽略）。

**数据引擎（纯 Dart）**

```bash
cd packages/lmwiki_core
dart pub get
dart analyze
dart test
dart run bin/lmwiki.dart --db /tmp/lmwiki.db sync
dart run bin/lmwiki.dart --db /tmp/lmwiki.db search KANG
```

**后台服务与管理端**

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

</details>

## 更多文档

| 文档 | 内容 |
| --- | --- |
| [项目状态](docs/PROJECT_STATE.md) | 当前分支、阶段、已完成能力与阻塞 |
| [真机反馈记录](docs/USER_FEEDBACK.md) | 历次真机反馈、根因与验收状态 |
| [产品规格](docs/PRODUCT_SPEC.md) / [设计系统](docs/DESIGN_SYSTEM.md) | 产品信息架构、设计 Token 与组件 |
| [技术架构](docs/ARCHITECTURE.md) / [数据模型](docs/DATA_MODEL.md) | 分层、模块、并发、数据库与迁移 |
| [同步规格](docs/SYNC_SPEC.md) / [搜索规格](docs/SEARCH_SPEC.md) / [渲染规格](docs/RENDERER_SPEC.md) | 索引同步、中文搜索与原生渲染 |
| [内容策略](docs/CONTENT_POLICY.md) / [隐私与数据边界](docs/PRIVACY.md) / [隐私政策](docs/PRIVACY_POLICY.md) | 授权边界、分级、安全与数据范围 |
| [授权说明](LICENSING.md) / [第三方声明](THIRD_PARTY_NOTICES.md) | 分范围授权、历史 GPL 与第三方许可证清单 |
| [社区能力研究](docs/COMMUNITY_RESEARCH.md) / [论坛规格](docs/FORUM_SPEC.md) / [用户资料规格](docs/USER_PROFILE_SPEC.md) | 只读社区与官方网页入口 |
| [后台平台](docs/ADMIN_SYSTEM.md) / [部署说明](deploy/baota/README.md) | Banner、公告、远程配置与使用统计后台 |
| [架构决策 ADR 0001–0031](docs/adr/) | 关键设计取舍与依据 |

目录结构：

```text
apps/lmwiki_app/       Flutter Android 客户端
apps/lmwiki_admin/     React 后台管理端
apps/lmwiki_web/       官网静态单页
packages/lmwiki_core/  纯 Dart 数据引擎
services/lmwiki_server/ FastAPI + SQLite 后台服务
research/              研究脚本、公开页面夹具与实验报告
docs/                  产品、架构、设计、隐私与授权文档（含 ADR）
deploy/baota/          宝塔部署模板
docs/readme/           README 界面图片与动效示意
```

---

开发者：BillWGong（独立社区项目维护者）· 非官方社区项目
