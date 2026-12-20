# 项目状态

> 每次会话开始、上下文压缩恢复、接收新任务、进入新阶段前必须重新读取。
> 最后更新：2026-12-20（Phase 5.7 / v0.2.1：BPL 分范围授权、个人中心/设置/关于重构与 5.7.1 收尾完成，C+ 设计体系与五入口信息架构冻结；已推送至 `origin/main`，未构建最终 APK、未发布，真机验收尚未进行；Git 与协作工作流长期规范已生效）

## 1. Git 基线

| 项 | 值 |
| --- | --- |
| 当前分支 | `main` |
| 当前 HEAD | Phase 5.7 收尾提交 `8b28bc1` 已推送；规范与状态文档提交随后同步至 `origin/main`（见 `git log`）；**未发布** |
| 稳定分支 `main` | 当前正式发行 `v0.2.0`；v0.2.1 已完成开发并推送至 `origin/main`，待构建验收包与真机验收后发布 |
| 远程仓库 | `https://github.com/BillWGong/lmwiki-cn`（Public，2026-12-17） |
| 分支基线 | `ab1227e`（Phase 5.3 最终交付）；v0.1.1 正式基线 `1070efd` |
| Phase 5.4 分支 | `phase5.4/client-polish`（已推送） |
| Phase 5.3 分支 | `phase5.3/product-quality` @ `ab1227e`（已推送） |

**不得使用过时的阶段基线。开始工作前以 `git log` / `git status` 实际结果为准。**

## 2. 阶段状态

| 阶段 | 状态 | 说明 |
| --- | --- | --- |
| Phase 0–3 | 完成 | 研究、规格、数据引擎、Flutter 框架 |
| Phase 4 | 完成 | 核心阅读页面，`main` 基线 |
| Phase 4.5 | 研究完成 | 社区能力；账号与写入实验待授权 |
| Phase 5 | 只读社区与 B 层入口已实现 | 依赖凭据/授权的任务 `blocked` |
| Phase 5.1 | 完成 | C+ 设计体系、五入口、官方容器 |
| Phase 5.2 | 完成开发 | Skills 驱动精修，真机待验项转入 5.3 |
| Phase 5.3 | 完成开发 | 会话状态、缓存验证、预算开关、通告路由、嵌套回复、字体、APK；真机验收待负责人 |
| **Phase 5.4** | **热修复完成，待真机复验** | 上下文、身份、主页、网络诊断、动效性能、设置分级、阅读/图库、存储、横屏；2026-12-13 真机热修复 AUTH-07/FORUM-02/FORUM-03/PROFILE-06，BRAND-03 待授权 |
| **Phase 5.4 SEARCH-01 热修复** | **开发完成，待真机验收** | P0 搜索缺陷：受限词条按内容政策仅标题/标签可命中、标题 LIKE 回退/slug、Unicode 分词与 `remove_diacritics 2`、schema v4 重建、索引过期后台/主动刷新；提交 `b45c586`，见 `docs/USER_FEEDBACK.md` 第 5 节与 ADR 0032 |
| **正式发行 v0.1.1（热修复）** | **已发布，待真机验收** | 正式版本号 `v0.1.1`（`versionName 0.1.1` / `versionCode 2004`）；包含内部 Phase 5.5.1 统计修复与 SEARCH-01；`lmwiki-0.1.1-arm64.apk` 已上线官网；内部 Phase 编号不作为发行版本号 |
| Phase 5.5 | 生产部署完成 | 后台 `https://lmwikiapp.lz-s.cn`（HTTPS、systemd、certbot）；官网 `https://lmwiki.lz-s.cn` 与 APK 直链下载；隐私同意与使用统计 |
| **Phase 5.6 / 正式发行 v0.2.0** | **已发布，待真机验收** | 应用内更新：后台版本发布管理与 Ed25519 签名清单、客户端检查/弹窗/下载校验/系统安装器；`versionName 0.2.0` / `versionCode 2005`；见 ADR 0033、0034 |
| **Phase 5.7 / 待发布 v0.2.1** | **开发完成，本地提交，待构建与真机验收（未发布）** | BPL-1.0 分范围授权（`LICENSING.md`、`THIRD_PARTY_NOTICES.md`、目录 `NOTICE.md`、`LICENSES/GPL-3.0.txt`、应用内法律阅读页）；个人中心/设置/关于按 C+ 设计体系重构，五入口信息架构冻结；5.7.1 收尾（账号异常标题降权与「重试」、隐私文案与政策校正为非完全匿名、统计标识未生成时隐藏重置、软件许可证入口、窄屏大字体核查、0.2.2 仅测试 fixture）；`versionName 0.2.1` / `versionCode 2006`；已推送 `origin/main`（`8b28bc1`）；本轮未构建 APK、未发布；真机验收尚未进行 |
| Phase 6 | 未开始 | 测试与发布审查；不合并 main |

## 3. 当前已实现能力（事实）

- 阅读层：首页、探索、词条原生渲染、目录、脚注、图片查看器、视频海报、收藏、历史、缓存、搜索、分享、本地草稿。
- 社区层：论坛只读、词条讨论入口、用户公开资料、官方网页协作容器、全站通告原生页。
- 论坛显示：帖子时间按设备时区显示到时分（今天/昨天/月日/年月日）；零评论显示「暂无讨论」与官方「发起讨论」入口。
- 会话：五态官方网页会话、登录/过期/无法确认、重启复验、账号卡片、退出入口。
- 会话恢复：持久化上次确认的公开身份（用户名/主页/头像/确认时间，不含 Cookie），
  冷启动先展示再静默复验；根级隐藏 WebView 复验，12 秒超时；网络失败保留身份并标记「暂时无法确认」。
- 缓存：先读后验、TTL / sitemap 水位 / 首页最近编辑、单飞合并、404/受限失效。
- 搜索（SEARCH-01 修复）：真实 1315 条索引支持标题/标签/slug 连续子串与空格分段 AND；
  标题精确/前缀/子串优先于别名/slug/标题 FTS/正文；受限词条按 `CONTENT_POLICY` 3.2
  仅返回标题与标签（受限标记，无摘要、无正文命中），正文 FTS 仍强制 `tier='normal'`；
  索引超过 24 小时标记过期并支持后台全量刷新与用户主动「更新词条目录」；
  越南语等 Unicode 字母整词分词 + `unicode61 remove_diacritics 2`；schema v4 自动重建派生索引。
- 网络：统一调度器、串行 + 间隔、重试退避、429、每日预算可关闭、端点诊断页。
- 账号：官方会话五态与多证据身份识别；诊断页展示证据来源；无法确认时不伪造用户名。
- 动态：社区四类动态图标语义化；论坛 RSS 按帖子去重、按主题聚合。
- 列表：首页「更多」打开原站完整列表（最新发现/最近创建/最近编辑/全站通告）。
- 导航：一级页返回二次确认、Predictive Back、官方 WebView 历史优先；切 Tab/主题/尺寸不丢状态。
- 动效与性能：六档性能模式、八项动效开关、设备能力读取、持续掉帧单向降档、设置页预览。
- 阅读：标题 w500、顶栏滚动显示完整标题、阅读进度、返回顶部、原比例图库。
- 存储：数据库/正文/草稿/设置/网页数据/临时文件分类测量，可清理一天前临时文件。
- 设置：外观/阅读/性能/网页/网络/存储/通知/实验/高级/关于分级。
- 个人中心与设置（v0.2.1，C+ 设计体系与信息架构冻结）：产品级设置组件（分组、导航、
  当前值、开关、单选/分段、确认、状态提示、空状态、底部面板）；「我的」仅保留 Wikidot
  账号区域、阅读档案（收藏/阅读历史/离线缓存）、本地草稿、设置、帮助与反馈、关于应用；
  设置分为使用体验、通知、网络、数据与隐私、应用、高级六类；关于页展示品牌/版本/项目/
  许可证与声明，许可证入口统一为「软件许可证」，完整非官方声明与内容来源在
  `/settings/about-info`；软件许可证、授权说明、第三方许可证、隐私政策、Wiki 内容授权与
  历史 GPL-3.0 在独立阅读页展示。
- 账号状态（5.7.1）：官方会话五态；异常无身份时使用中性标题「Wikidot 账号」，异常语义
  保留在状态行；应用内重新验证按钮为「重试」，过期仍提供重新登录与验证已有会话。
- 授权（v0.2.1）：原创程序代码采用 BPL-1.0（`LicenseRef-BillW-1.0`，源码可用、非 OSI 开源），
  Wiki 内容与夹具 CC BY-SA 4.0、字体 SIL OFL 1.1、第三方各自许可证、截图/品牌独立管理；
  历史 v0.1.0–v0.2.0 仍为 GPL-3.0；核查未发现发行物中的 GPL/AGPL/LGPL/MPL 冲突。
- 深链接：`lmwiki://` 与原站论坛/通告路径回流，仍经白名单与内容分级。
- 横屏：默认竖屏；实验开关开启后宽屏使用侧栏导航。
- 后台（生产）：FastAPI + SQLite、Banner/公告/远程配置；管理端 React 部署在
  `https://lmwikiapp.lz-s.cn`，HTTPS 证书自动续期。
- 官网（生产）：`https://lmwiki.lz-s.cn` 单页静态站（`apps/lmwiki_web`，无外部依赖），
  含特性、设计原则、下载、隐私与常见问题；APK 直链
  `/downloads/lmwiki-0.2.0-arm64.apk`（线上为 v0.2.0 正式版，旧版直链保留）；
  Cloudflare 代理 + 源站 Let's Encrypt（证书续期 dry-run 通过）。
- 应用内更新（v0.2.0，ADR 0033）：后台「版本发布」管理与公开检查 API
  `/api/v1/releases/latest`、`/public-key`、`/files/{sha}.apk`；Ed25519 清单签名，
  客户端内置公钥验签；启动非阻塞检查（24h 节流）与设置页「检查更新」；
  弹窗支持稍后/跳过/恢复/下载进度/取消/重试；HTTPS 下载并校验大小、SHA-256、ABI、
  包名、versionCode 与签名兼容；FileProvider 调起系统安装器并处理未知来源权限；
  安装后清理旧包并保留用户数据。生产明确登记并签名发布 v0.1.1（2004）与 v0.2.0（2005）清单。
- 使用统计（ADR 0031）：首次启动隐私同意；设置 → 数据与隐私 → 隐私与统计可关闭或重置标识；
  统计标识尚未生成时隐藏重置按钮。事件覆盖启动/前台、词条打开与登录，登录事件同时记录
  公开用户名与统计标识，因此整体并非完全匿名；后台可看 DAU/WAU/MAU、登录用户、
  词条打开趋势与排行；原始事件默认 90 天删除，安装记录与聚合统计可长期保留。
- 远程内容（0.1.0）：客户端启动、回前台（30 分钟节流）与下拉刷新读取
  `GET /api/v1/config`；首页 Banner 轮播（词条 / 论坛主题 / 通告 / https 外链）；
  公告支持 `once` / `daily` / `launch` / `always` 与版本范围，已读状态保存在本机设置。
- 署名：关于页与 README 统一 BillWGong。
- 字体：内置拉丁/越南语子集，黑体/宋体回退链，OFL 许可。
- APK：v0.2.0 ARM64 23,753,764 bytes（约 22.7 MB，versionCode 2005）；签名与已安装版本兼容。

## 4. 当前已知问题（Phase 5.4 输入）

- AUTH-05/PROFILE-01 已实现，但真实登录下的用户名/头像仍需负责人真机确认。
- AUTH-07 冷启动身份恢复与静默复验已实现，等待负责人真机复验（自动化：`session_restore_test`）。
- PROFILE-06 Karma 原版图标由 `userkarma.php` 动态生成，项目规则禁止请求该地址，
  当前使用中性图标 + 官方等级中文名，未伪造分格或百分比。
- 搜索框、词条标题与头像的共享元素尚未实现；品牌刷新指示器仍为 Material 默认形态。
- 主动离线下载、正文内搜索、版本历史与分享卡片尚未实现。
- 搜索建议与简繁归一化尚未实现；越南语去变音符与 Unicode 分词已随 SEARCH-01 修复
  （见 `docs/USER_FEEDBACK.md` 第 5 节、ADR 0032）；标题高亮已实现。
- 真机帧耗时、温控降档与高刷新率切换未验证（PERF-01）。
- 100+ MB 用户数据需负责人按存储页分类在真机确认来源（STORAGE-01）。
- 原站 Logo 未获书面许可，未替换（BRAND-03）：Launcher 仍为 Flutter 模板图标，
  App 内仍为 `ArchiveMark`；原站 SVG 资源已定位但不得打包。
- 后台生产部署、客户端统计上报与远程 Banner/公告配置读取已完成（0.1.0）。
- 应用内更新真机端到端（更新弹窗、未知来源权限、系统安装器、取消与覆盖数据保留）
  尚未由负责人验收；真机统计上报端到端仍未完成最终验证。

## 5. 阻塞与待授权

| 项 | 原因 | 需要的动作 |
| --- | --- | --- |
| 原站 Logo 使用 | `/system:cc` 未覆盖图像/品牌，未找到书面许可；原站 SVG `local--files/start/cn-logo-2.svg` 已定位但无授权元数据 | 站务书面授权后再替换 Launcher/Adaptive/Round/启动画面/顶栏/关于页 |
| 真实账号身份验收 | 需要真实 Wikidot 登录 | 负责人在真机完成登录并查看「我的」 |
| 真实图片/视频验收 | 需要负责人网络环境 | 真机人工验收 |
| 客户端远程配置 | 0.1.0 已接入 `GET /api/v1/config`（Banner/公告） | 已完成；真机可复验 |
| 正式发布签名 | 当前为 Debug 证书验收版 | 发布准备阶段处理 |
| Phase 6 | 未获授权 | 不进入 |

## 6. 质量快照（2026-12-20，Phase 5.7 收尾）

- `lmwiki_core`：207 通过 + 2 skipped（本轮未改动）；`dart analyze` 0 issue。
- `lmwiki_app`：全量 `flutter test` 249 通过 + 144 skipped（skipped 含未启用的截图 golden
  与 live 测试）；`flutter analyze` 0 issue；显式启用 `PROFILE_SHOTS=1 SHOT_SET=after`
  后 phase5_7_1 的 50 项 golden 通过。
- 截图：`docs/screenshots/phase5_6/`、`phase5_7/`、`phase5_7_1/`（after 50 张与 compare 14 对，
  含 320dp 宽 1.35x 全量设置/隐私页与 1.5x 设置页窄屏大字体核查）。
- 发布边界：Phase 5.7 收尾已提交并推送 `origin/main`（`8b28bc1`）；未上传 APK、
  未发布 GitHub Release 或 OTA；
  本轮未重新构建 APK（前轮构建的 `lmwiki-0.2.1-arm64.apk` 不含 5.7.1 最终收尾）；
  真机验收尚未进行。截图测试中的 `0.2.2` 仅存在于测试 fixture 与渲染截图，生产版本仍为 `0.2.1`。
- `lmwiki_server`：20 项 pytest 通过（v0.2.0 基线；本轮未改动，含 APK 元数据解析、上传/发布/撤回、公开检查、清单签名、签名私钥缺失、无统计写入）。
- `lmwiki_admin`：`npm run build` 通过，已部署到 `/www/wwwroot/lmwikiapp`（含「版本发布」页；本轮未改动）。
- 生产部署：签名私钥已部署到服务器受保护路径（600，www 用户），
  `GET /api/v1/releases/public-key` 与客户端内置公钥一致（key id `09857836c76bb7d9`）；
  已签名发布 v0.1.1（2004）与 v0.2.0（2005）清单；客户端内置公钥对生产清单验签通过。
- 早先 Phase 5.5 快照（2026-12-16）：`lmwiki_core` 185+2、`lmwiki_app` 211+32、
  服务端 9 项 pytest；已由本轮全量结果覆盖。
- 线上：`https://lmwikiapp.lz-s.cn/` 返回 200；`/api/v1/config` 200；
  `/api/v1/admin/stats` 返回新增字段；非法 `article_open` 返回 422。
- 官网：`https://lmwiki.lz-s.cn/` 200；样式与脚本 200；APK 直链返回
  `application/vnd.android.package-archive`，下载后 SHA-256 与本地一致；
  源站证书为 Let's Encrypt，续期 dry-run 通过；后台域名未受影响。
- 0.1.0 正式版 APK：`lmwiki-0.1.0-arm64.apk`，23,293,524 bytes（约 22.2 MiB），
  versionName `0.1.0` / versionCode `2002`，SHA-256 `646eb39d…4bdce7`；官网直链已切换。
- 公开前审查（2026-12-17）：全部分支/标签/历史未发现凭据、私钥、签名文件或服务器 IP；
  社区用户资料夹具 Real name/Website 已替换为占位值；新增 GPL-3.0 LICENSE；
  GitHub 仓库已设为 Public，并配置官网主页与 Topics。
- 后台数据库已迁移：`events` 新增 `username`、`slug` 与三个去重唯一索引。
- APK（Release，调试证书，与已安装版本签名兼容）：
  - 内部开发构建（未作为正式发行版本）统计修复版 ARM64：`lmwiki-5.5.1-arm64.apk`，23,227,748 bytes（约 22.2 MiB），
    SHA-256 `d63c8aea…bbef1bcb`；修复冷启动设置异步加载时未上报启动事件
  - 统计版 ARM64（已废弃）：`lmwiki-5.5-arm64.apk`，
    SHA-256 `69cc9626…c3fc446`；首次授权后不会上报，不要继续使用
  - 热修复 ARM64：`lmwiki-5.4.5-arm64.apk`，23,227,748 bytes（约 22.2 MiB），
    SHA-256 `1bfc6e96…90ff45`
  - 上一版 ARM64：23,448,553 bytes（约 22.4 MiB），SHA-256 `6840b54b…67e37d`
  - Universal（`0becdec`）：67,747,792 bytes（约 64.6 MiB），SHA-256 `e188b75d…2e4596`
- 产物位于 `apps/lmwiki_app/build/releases/`（APK 不入 Git）。
- 真机：构建时未检测到已连接设备（`adb devices` 为空）；APK 已产出，
  待负责人连接后执行 `adb install -r` 覆盖安装（保留用户数据）。
- 统计上报缺陷（2026-12-16）：冷启动时设置异步加载完成后，`AnalyticsGate`
  在设置变更回调中读取 `analyticsReporterProvider` 得到尚未重算的 null，
  导致 `app_open` 从未发出。已改为在 `build` 中 watch 上报器，拿到非空实例后
  于帧后上报一次；新增「已同意状态冷启动」widget 测试复现并覆盖。

### 2026-12-19：SEARCH-01 搜索缺陷修复

- 真实语料：`research/reports/01_index_entries.json` 1315 条（normal 1195 / restricted 120）；
  正式词条 `/liyuace-zao-qi-shi-pin` 标签含 `血腥内容` → restricted（上游 2026-12-19 实测确认）。
- 修复提交：`b45c586`（`fix(search): SEARCH-01 ...`）。
- 测试：`lmwiki_core` 207 通过 + 2 skipped（live），`dart analyze` 0 issue；
  `lmwiki_app` 213 通过 + 32 skipped，`flutter analyze` 0 issue。
- 性能（真实 1315 条）：快照构建 155 ms；28 个查询中位 1.305 ms、最大 2.564 ms
  （标题搜索目标 <20 ms）；明细见 `packages/lmwiki_core/build/reports/search01_real_metrics.json`。
- 迁移：schema v3 → v4（无 DDL；重建派生搜索表），v1/v3→v4 回归通过；
  收藏、历史、正文缓存与设置保留。证据：`research/reports/11_search_audit.json`、
  `docs/USER_FEEDBACK.md` 第 5 节、`docs/adr/0032-search-unicode-policy-and-freshness.md`。
- 正式发行版本号纠正（2026-12-19）：`Phase 5.5.1` 仅为内部开发阶段编号，不是发行版本；
  正式发行版本统一为 `v0.1.0`（已发布，versionCode 2002）→ 本次热修复 `v0.1.1`
  （`versionName 0.1.1` / `versionCode 2004`，pubspec `0.1.1+4`）；后续应用内更新功能发行版本为 `v0.2.0`。
- ARM64 正式热修复包：`apps/lmwiki_app/build/releases/lmwiki-0.1.1-arm64.apk`，
  23,293,524 bytes，versionName `0.1.1` / versionCode `2004`（pubspec `0.1.1+4`），
  SHA-256 `4bc834904c0891c67b47cac20090242e815da79735f1a2fa29eaf6568f4ae148`；
  已发布到官网 `/downloads/lmwiki-0.1.1-arm64.apk` 并更新 README / CHANGELOG。
- 旧包保留：`lmwiki-0.1.0-arm64.apk`（`646eb39d…4bdce7`，versionCode 2002）与内部构建
  `lmwiki-0.1.0-search01-arm64.apk`（`d7792921…edbef4e1`，versionCode 2003，未分发）保留未覆盖。
- 真机：`adb devices` 无设备，未执行安装；待负责人用 `adb install -r` 覆盖安装
  （保留用户数据，versionCode 2002 → 2004）并人工验收。统计上报真机端到端尚未验证。
- 未进入 Phase 6。

### 2026-12-19：v0.2.0 应用内更新

- 正式发行 `v0.2.0`（`versionName 0.2.0` / `versionCode 2005`，pubspec `0.2.0+5`）；
  内部 Phase 5.6 仅用于任务台账。
- 后台（生产）：`releases` 表、管理端「版本发布」页、APK 上传自动解析与 SHA-256、
  Ed25519 清单签名、公开检查 API；Nginx `/api/` 上传上限 300m；私钥位于服务器
  `/www/wwwroot/lmwiki-admin/data/release-signing.pem`（600，`www:www`，不入库）。
  生产签名发布 v0.1.1（2004）与 v0.2.0（2005）。
- 客户端：更新模型/服务/控制器/平台通道/UI 页面、设置项「检查更新」、路由、
  Android FileProvider 与系统安装器、未知来源权限检查；新增 27 项更新相关测试
  （`update_service_test` 11、`update_controller_test` 6、`update_ui_test` 8、
  `app_version_test` 2），并在设置流程测试中断言「检查更新」入口；
  合计 App 240 通过 + 32 skipped，analyze 0 issue。
- ARM64 正式包：`apps/lmwiki_app/build/releases/lmwiki-0.2.0-arm64.apk`，
  23,753,764 bytes（约 22.7 MB），SHA-256
  `67895fdb236f548c15dca66966de418b74d220f290acd0a41a828734bf25448c`，
  v2 签名，证书与 v0.1.0/v0.1.1 一致；官网、README、CHANGELOG 与版本清单已更新。
- 旧包保留：`lmwiki-0.1.0-arm64.apk`（2002）、`lmwiki-0.1.1-arm64.apk`（2004，
  SHA-256 `4bc83490…4ae148`）未覆盖。
- 真机：`adb devices` 无设备，未执行安装；应用内更新真机交互与覆盖安装数据保留
  待负责人验收；真机统计上报端到端仍未最终验证。未进入 Phase 6。

## 7. 下一步（Phase 5.4 真机复验 → Phase 5.5）

0. 本轮热修复（AUTH-07 / FORUM-02 / FORUM-03 / PROFILE-06）已提交，
   ARM64 APK 已构建；构建时设备未连接，待负责人安装后复验。
   BRAND-03 需站务书面授权后才能替换品牌资源。
1. ~~AUTH-05 / AUTH-06 / PROFILE-01~~ 已实现，待负责人真机验收。
2. ~~NAV-02 / EXIT-01 / NETDIAG-01 / FEED-01 / FEED-02~~ 已实现，待负责人真机验收。
3. ~~STATE-01 / BRAND-02~~ 已实现，待负责人真机验收。
4. ~~Phase 5.4.2：MotionConfig、PerformanceProfile 六模式与帧预算~~ 已实现，真机待验。
5. ~~Phase 5.4.3：阅读器、图库、搜索高亮、分享、离线、APK/存储、设置分级~~ 大部分完成，剩余项见第 4 节。
6. ~~Phase 5.4.4：实验性横屏与响应式~~ 侧栏与方向策略完成，逐页双栏待后续。
7. 搜索框/标题/头像共享元素、品牌刷新动画、主动离线、正文内搜索与分享卡片待补齐。
8. ~~全量回归、截图、APK 构建与推送~~ 已完成；等待负责人真机统一验收。
9. 后台：生产部署完成；客户端已接入公告、首页 Banner 与远程配置（0.1.0 正式版）。
10. 使用统计与远程内容：`lmwiki-0.1.0-arm64.apk` 已构建并上线官网；
    待真机覆盖安装后确认公告弹层、首页 Banner、同意弹层与后台数据。
11. 正式发行 `v0.1.1`（含内部 Phase 5.5.1 统计修复与 SEARCH-01）已上线官网
    `lmwiki-0.1.1-arm64.apk`（versionCode 2004）；待负责人真机验收（搜索「鲤鱼」、
    「鲤鱼Ace早期视频」、受限提示与拦截页、索引更新入口、旧库升级保留数据）；
    真机统计上报端到端尚未验证，不宣称已通过真机验收。
12. 正式发行 `v0.2.0`（应用内更新）已构建并上线：`lmwiki-0.2.0-arm64.apk`
    （versionCode 2005），后台已签名发布 v0.1.1 与 v0.2.0 版本清单；
    待负责人真机验收（手动安装/覆盖升级保留数据、设置 → 检查更新、更新弹窗、
    下载进度/取消、未知来源权限、系统安装器取消与再次安装、安装后旧包清理）。
    真机统计上报端到端仍未最终验证；不宣称已通过真机验收。
13. 待发布 `v0.2.1`（Phase 5.7 分范围授权 + 个人中心/设置重构，C+ 与信息架构冻结）：
    Phase 5.7.1 收尾已完成并推送 `origin/main`（`8b28bc1`）。前轮构建的
    `apps/lmwiki_app/build/releases/lmwiki-0.2.1-arm64.apk`（versionCode 2006）不含
    5.7.1 最终收尾；本轮按指令未重新构建 APK、未执行安装、未发布。
    下一阶段指令后再构建最终验收包，交负责人真机验收「我的」、设置、关于、隐私、更新、
    诊断的浅色/深色、账号异常状态与窄屏大字体；验收通过后再推送、上传 APK、发布
    GitHub Release 与签名 OTA 清单，并在发布说明中补充历史 GPL 合规与既有权利说明。
    真机验收前不得宣称已发布或已通过真机验收。
14. 不进入 Phase 6。

### 2026-12-20：v0.2.1 分范围授权与个人中心/设置重构（待验收，未发布）

- 工作区改动基于 `096b009`；该阶段结束时尚未提交或推送，后续已由 `8b28bc1` 提交并推送，
  仍未上传 APK、未发布 GitHub Release 或 OTA 清单；待负责人真机验收后再按发布流程发布。
- 授权迁移（Mixed Licensing）：
  - 根 `LICENSE` 更换为 BPL-1.0；`LICENSING.md` 明确原创代码、Wiki 内容/夹具、字体、
    第三方组件、截图/图片/品牌与历史 GPL 的范围；`THIRD_PARTY_NOTICES.md` 登记实际发行依赖。
  - `LICENSES/GPL-3.0.txt` 永久保留历史 GPL 文本与既有权利；历史标签/发行记录未改写。
  - 目录级声明：`apps/lmwiki_app/NOTICE.md`、`packages/lmwiki_core/NOTICE.md`、
    `research/NOTICE.md`、`docs/NOTICE.md`、`prototypes/NOTICE.md`、`apps/lmwiki_web/NOTICE.md`、
    `services/NOTICE.md`、`apps/lmwiki_admin/NOTICE.md`、`.trae/skills/NOTICE.md`。
  - 依赖核查：Android releaseRuntimeClasspath 实际解析 `androidx.core 1.13.1 -> 1.17.0`、
    `androidx.webkit 1.15.0`、Kotlin stdlib 2.4.0（均 Apache-2.0）；Dart 运行时无 GPL/MPL；
    服务端 `certifi` 为 MPL-2.0 独立进程包；管理端 72 个生产依赖均 MIT。
  - `macos/Runner/Configs/AppInfo.xcconfig` 版权署名改为 `BillWGong`。
  - 应用内 `assets/legal/` 同步根 `LICENSE`、`LICENSING.md`、`THIRD_PARTY_NOTICES.md`、
    `LICENSES/GPL-3.0.txt` 与 `docs/PRIVACY_POLICY.md`；`licensing_assets_test` 校验同步。
- UI 重构：新增 `design_system/components/settings_components.dart` 与
  `features/settings/legal_page.dart`；重写 `me_page.dart`、`settings_page.dart`、
  `about_page.dart`、`storage_page.dart`、`performance_page.dart`、`diagnostics_page.dart`、
  `network_diagnostics_page.dart`、`update_page.dart`；`update_ui.dart` 弹窗移除版本码/ABI；
  路由新增 `/settings/legal/:doc`（`app-license`/`licensing`/`third-party`/`privacy`/`content`/`gpl`）。
  未改动账号、数据库、遥测、OTA 与网络请求逻辑；五入口导航与全部设置项保留。
- 自动化：`lmwiki_app` 247 通过 + 63 skipped，`flutter analyze` 0 issue；
  `lmwiki_core` 未改动（207 通过 + 2 skipped 的既有基线）。
- 截图：`docs/screenshots/phase5_6/before/` 与 `after/`（浅色/深色，至少「我的」、设置主页、
  关于、隐私、更新、诊断；另含外观、阅读、存储、通知、性能、高级、网络与法律阅读页）。
- ARM64 正式包：`apps/lmwiki_app/build/releases/lmwiki-0.2.1-arm64.apk`，
  versionName `0.2.1` / versionCode `2006`（pubspec `0.2.1+6`），23,783,874 bytes，
  SHA-256 `68ef9891117831302e3738bec994b9b731af534a3979a49f5d2006019cd4444f`；
  v2 签名，Android Debug 证书；APK 内含 `NOTICES.Z` 与 `assets/legal/` 五个法律文本。
- 真机：构建时 `adb devices` 无设备，未执行 `adb install -r`；待负责人连接后安装并人工验收。
- 未进入 Phase 6。

### 2026-12-20：Phase 5.7.1 收尾与冻结（已推送，未发布）

- 范围：只做小范围收尾，不进行新一轮视觉探索；C+ 设计体系与五入口信息架构冻结。
- 账号异常状态：`unavailable`/`expired` 无缓存身份时标题改为中性「Wikidot 账号」，
  异常语义保留在状态行；应用内重新验证按钮改为「重试」；`session_restore_test` 同步更新。
- 隐私与统计：核对客户端 `analytics.dart`/`app_providers.dart` 与服务端
  `db.py`/`main.py`：事件包含事件名、版本、平台、统计标识、slug；登录事件同时写入公开
  用户名与同一统计标识，服务端 `events` 默认保留 90 天，`installations` 与聚合统计可
  长期保留。据此修订隐私页文案、`docs/PRIVACY_POLICY.md`、应用内
  `assets/legal/PRIVACY_POLICY.md` 与 `docs/PRIVACY.md`，明确并非完全匿名、收集范围、
  授权条件与保留期限；未新增字段或修改遥测逻辑。
- 重置按钮：统计标识尚未生成时隐藏「重置统计标识」，生成后显示；新增 widget 覆盖。
- 许可证入口：关于页由「开源许可证」统一为「软件许可证」，许可证正文未改动。
- 模拟数据：确认 `0.2.2`/2007 仅存在于截图测试 fixture 与 PNG；生产仍 `0.2.1`/2006。
- 可读性：新增并复核 `settings_narrow_large_full`（320dp×1.35x）、
  `settings_narrow_xlarge_full`（320dp×1.5x）与 `privacy_narrow_large_full`；
  SettingsRow 标题与右侧状态完整可读，1.5x 下长标题自然换行，无省略截断。
- 路径核对：所有修改均在本仓库 `/Users/billwgong/Documents/Trae-CN/temp_20261211_01`，
  未改动其他 TRAE 工作区。
- 验证：`flutter analyze` 0 issue；`flutter test` 249 通过 + 144 skipped；
  phase5_7_1 golden 50 项通过，compare 14 对已重生成。
- 发布状态：已提交并推送至 `origin/main`（`8b28bc1`）；本轮未构建 APK、未上传、
  未发布 OTA/GitHub Release；真机验收尚未进行。等待下一阶段开发指令。
