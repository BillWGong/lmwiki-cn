# 变更记录

> 版本号约定：正式发行版本使用 `vMAJOR.MINOR.PATCH`（当前 `v0.2.x`）；
> 内部 Phase 编号仅用于开发文档与任务台账，不作为正式发行版本号。

## v0.2.1 — 待发布（Phase 5.7 分范围授权与个人中心/设置重构，2026-12-20）

> 发布说明边界：Phase 5.7 开发与 5.7.1 收尾已完成并推送至 `origin/main`（`8b28bc1`）；
> **未上传 APK、未发布 GitHub Release、未发布 OTA 清单；本轮未构建 APK**。
> 真机视觉与交互验收尚未进行，由负责人验收后再正式发布，不提前宣称已上线。
> C+ 设计体系与五入口信息架构自本轮起冻结，不再进行大范围 UI 重构。

- 授权（Mixed Licensing，分范围授权）：
  - 根目录 `LICENSE` 更换为 **BillW Public License 1.0**（SPDX `LicenseRef-BillW-1.0`），
    仅适用于项目有权重新授权的原创程序代码；BPL 为 **source-available（源码可用）**，
    不是 OSI 认可的开源许可证。
  - 新增 [LICENSING.md](LICENSING.md)（范围清单、权属依据、GPL 兼容性核查、历史 GPL 说明）、
    [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)（实际发行依赖与字体/服务端/管理端声明）
    与目录级 `NOTICE.md`（`apps/lmwiki_app`、`packages/lmwiki_core`、`research`、`docs`、
    `prototypes`、`apps/lmwiki_web`、`services`、`apps/lmwiki_admin`、`.trae/skills`）。
  - Wiki 内容与真实夹具继续按 CC BY-SA 4.0；随包字体继续按 SIL OFL 1.1；
    截图、图片、头像与品牌素材独立管理权利，不默认纳入 BPL；第三方技能保留 MIT/Apache-2.0。
  - 历史 GPL 发行（v0.1.0/v0.1.1/v0.2.0）保留原标签、原 APK 与既有权利，
    GPL-3.0 全文保存于 [LICENSES/GPL-3.0.txt](LICENSES/GPL-3.0.txt)；
    历史发行说明的 GPL/源码入口补注在正式发布时单独处理，不重写历史。
  - 兼容性核查：Android 运行时依赖仅有 MIT/BSD-3-Clause/Apache-2.0（含实际解析的
    `androidx.core 1.17.0`、`androidx.webkit 1.15.0`、Kotlin stdlib 2.4.0），
    SQLite 为 Public Domain，未发现 GPL/AGPL/LGPL/MPL 并入 APK；服务端仅 `certifi`
    为 MPL-2.0 独立包（独立进程）；管理端 72 个生产依赖均为 MIT。
  - 修正 `macos/Runner/Configs/AppInfo.xcconfig` 占位版权署名为 `BillWGong`。
- 应用内法律文本：新增独立阅读页（软件许可证 BPL-1.0、授权范围说明、第三方许可证、
  隐私政策、Wiki 内容授权、历史 GPL-3.0）；「关于」按真实状态展示 BPL-1.0 与
  `LicenseRef-BillW-1.0`，不把全文堆在关于页。
- 「我的」与设置体系重构（C+ 设计体系，信息架构冻结）：
  - 新增产品级设置组件（分组、导航行、当前值、开关、单选/分段、危险操作确认、
    状态提示、空状态、底部面板）；统一明暗主题、字号、间距与点击反馈。
  - 「我的」仅保留 Wikidot 账号区域、阅读档案（收藏/阅读历史/离线缓存）、本地草稿、
    设置、帮助与反馈、关于应用；保留真实官方会话五态与官方登录/账号页入口，不伪造登录状态。
  - 设置主页分为使用体验（外观/阅读/性能与动效）、通知（通知与订阅）、网络（网页浏览/
    网络与同步）、数据与隐私（存储与缓存/隐私与统计）、应用（检查更新）、高级（高级设置）；
    开发者细节集中在「高级设置」→「诊断」。
  - 重构外观、阅读、网页浏览、网络与同步、通知与订阅、隐私与统计、存储与缓存、
    性能与动效、社区与帮助、实验性功能、高级设置、诊断信息、网络诊断与检查更新；
    移除普通界面中的版本码/ABI 等技术术语，保留隐私说明与真实数据范围。
  - 「关于应用」展示品牌头部、版本、项目（项目主页/GitHub 仓库/开发者）与许可证及声明；
    完整非官方声明与内容来源迁至二级页 `/settings/about-info`；
    许可证入口统一命名为「软件许可证」，不修改许可证正文。
  - 不改变账号、数据库、遥测、OTA 与网络请求业务逻辑，保留全部设置项与五入口导航。
- Phase 5.7.1 收尾：
  - 账号异常状态：`unavailable`/`expired` 无缓存身份时标题降为中性「Wikidot 账号」，
    异常语义保留在状态行；应用内重新验证按钮统一改为「重试」，过期仍提供重新登录与验证已有会话。
  - 隐私与统计一致性：按实际遥测字段与服务端存储修订页面文案、隐私政策与架构说明；
    登录用户公开用户名与统计标识同时记录，因此整体统计并非完全匿名；列明事件、版本、平台、
    slug、统计标识与公开用户名、首次启动明确同意与关闭即时停止，以及原始事件 90 天保留、
    服务端安装记录与聚合统计可长期保留；未新增采集字段或修改遥测逻辑。
  - 统计标识尚未生成时隐藏「重置统计标识」按钮，生成后显示，并新增对应测试。
  - 截图测试中的 `0.2.2`（versionCode 2007）仅存在于测试 fixture 与渲染截图，
    生产版本仍为 `0.2.1`（2006）；本轮不产生 0.2.2 发行物。
  - 窄屏大字体复核：320dp 宽 1.35x 的全量设置与隐私页面、1.5x 设置页均完整可读；
    1.5x 下长标题自然换行，右侧状态无省略截断。
  - 本轮修改路径限定于本仓库工作区，未改动其他 TRAE 工作区。
- 自动化、截图与构建：
  - `lmwiki_app` 全量 `flutter test`：249 通过 + 144 skipped（skipped 含未启用的截图 golden
    与 live 测试）；显式启用 `PROFILE_SHOTS=1 SHOT_SET=after` 后 phase5_7_1 的 50 项 golden
    通过；`flutter analyze` 0 issue；`lmwiki_core` 无改动（既有 207 通过 + 2 skipped）。
  - 新增 `settings_components.dart`、`legal_page.dart`、`licensing_assets_test.dart`、
    `legal_pages_test.dart`、`profile_settings_phase5_6_test.dart`、
    `profile_settings_phase5_7_test.dart`、`profile_settings_phase5_7_1_test.dart`；
    更新受影响的设置/更新/性能/社区/法律 UI 测试。
  - 截图：`docs/screenshots/phase5_6/`、`phase5_7/`（after/compare）与
    `phase5_7_1/`（after 50 张、compare 14 对，覆盖窄屏大字体 1.35x/1.5x）。
  - 前轮曾构建 ARM64 Release APK：`apps/lmwiki_app/build/releases/lmwiki-0.2.1-arm64.apk`，
    versionName `0.2.1` / versionCode `2006`（pubspec `0.2.1+6`），23,783,874 bytes，
    SHA-256 `68ef9891117831302e3738bec994b9b731af534a3979a49f5d2006019cd4444f`，
    v2 签名，Android Debug 证书；**本轮最终收尾未重新构建 APK**，该包不包含 5.7.1
    最终文案、重试按钮与隐藏重置按钮等改动，不能视为最终验收包。
  - 真机验收尚未进行；待下一阶段指令后再构建验收包并交负责人真机验证。

## v0.2.0 — 正式版（应用内更新，2026-12-19）

> 发布说明边界：应用内更新、后台版本管理与本地 HTTPS 下载/校验流程已开发完成并通过
> 自动化测试与生产接口验签；真机更新弹窗、权限引导、系统安装器与覆盖安装数据保留
> 仍待负责人人工验收，不宣称已通过真机端到端验收。真机统计上报端到端仍未完成最终验证。

- 正式发行版本号 `v0.2.0`（`versionName` `0.2.0` / `versionCode` `2005`，pubspec `0.2.0+5`）；
  内部开发阶段记为 Phase 5.6（仅台账使用，不作为发行版本号，见 ADR 0034）。
- 后台版本管理（`https://lmwikiapp.lz-s.cn`）：
  - 新增 `releases` 表与管理端「版本发布」页；支持草稿、正式发布、撤回，Stable/Beta 渠道，
    字段含版本名/版本码、更新时间日志（Markdown）、下载地址、大小、SHA-256、ABI、
    最低兼容 versionCode、发布时间。
  - 上传 APK 时服务端解析二进制 `AndroidManifest.xml` 与 `lib/<abi>/` 自动识别包名、
    versionCode、versionName、minSdk、ABI、大小与 SHA-256；也支持配置可信 HTTPS 地址。
  - 独立 Ed25519 清单签名：私钥仅存服务器受保护文件（600 权限，不入 Git），客户端内置公钥验签。
  - 公开接口 `GET /api/v1/releases/latest`（无需登录，不携带安装标识/账号/Cookie，
    不依赖统计授权，当前版本不低于最新版时不返回可降级更新）与
    `GET /api/v1/releases/files/{sha}.apk`。
  - 生产已登记并签名发布 `v0.1.1`（versionCode 2004）版本清单；Nginx `/api/` 上传上限 300m。
- 客户端应用内更新（C+ 设计体系）：
  - 启动后非阻塞自动检查，24 小时最多一次；「设置 → 检查更新」可手动检查；按 Android
    `versionCode` 与原生包信息比较；`await settingsProvider.future` 后读写设置，合并并发检查。
  - 更新弹窗支持稍后更新、跳过当前版本（可恢复）、立即下载；更新页支持下载进度、取消、
    失败重试与更新日志纯文本渲染。
  - 下载仅允许 HTTPS（重定向逐跳校验），校验文件大小、SHA-256、设备/归档 ABI、包名、
    versionCode 与签名证书兼容性，拒绝降级；下载到应用私有 `updates/`，失败清理临时文件。
  - 通过 Android FileProvider 调起系统安装器，声明并处理「安装未知应用」权限，
    不静默安装、不绕过系统确认；安装后清理旧包，覆盖安装保留数据库、收藏、历史、
    登录会话、草稿、设置与统计授权。
- 自动化验证：`lmwiki_server` pytest 20 通过（含上传/发布/撤回/公开接口/签名与无统计写入）；
  `lmwiki_app` 240 通过 + 32 skipped，`flutter analyze` 0 issue；
  `lmwiki_core` 207 通过 + 2 skipped，`dart analyze` 0 issue；`lmwiki_admin` 构建通过。
  客户端已用内置公钥验证生产 v0.1.1 清单签名通过。
- ARM64 Release 包 `lmwiki-0.2.0-arm64.apk`，23,753,764 bytes（约 22.7 MB），
  SHA-256 `67895fdb236f548c15dca66966de418b74d220f290acd0a41a828734bf25448c`，
  v2 签名，证书与 `v0.1.0`/`v0.1.1` 一致（可直接覆盖升级）；已更新官网直链与 README。
- 真机人工验收由负责人完成（更新提示、下载、未知来源权限、系统安装器、取消与覆盖数据保留）；
  未进入 Phase 6。

## v0.1.1 — 正式版（热修复，2026-12-19）

> 发布说明边界：本热修复包对应内部 Phase 5.5.1 的冷启动统计上报修复与
> SEARCH-01 搜索修复；Phase 5.5.1 是内部开发阶段编号，不是发行版本号。
> 真机统计上报端到端尚未完成最终验证，本说明不声称统计上报已通过真机验收；
> 各项真机体验仍以负责人人工验收结果为准。

- 统计（内部 Phase 5.5.1）：修复冷启动同意隐私后 `app_open` 未上报——`AnalyticsGate`
  改为监听上报器就绪后于帧后上报一次；仅自动化覆盖，真机端到端待验证。
- 搜索（SEARCH-01）：

  - 修复真机搜索「鲤鱼」零结果：正式词条 `/liyuace-zao-qi-shi-pin` 标签含「血腥内容」，
  按 `CONTENT_POLICY` 3.2 为受限词条；旧搜索强制 `tier='normal'` 将其整体过滤。
  现允许受限词条仅按标题/标签命中，返回受限标记、无摘要、不进入正文层并仍走拦截页；
  正文 FTS 继续只覆盖 `tier='normal'` 且不写入受限正文。
  - 标题召回：L3 使用 `LIKE ? ESCAPE '\'` 连续子串回退（转义 `% _ \`、全部参数绑定），
    覆盖单字/双字/中文子串；L3b 去符号与空格压紧（`911`/`9 11` ↔ `9·11`）；
    新增当前 slug 路径匹配（`liyuace`）；空格分段按段 AND（`爱眼 配乐`）；
    标题精确/前缀/子串始终优先于别名/slug/标题 FTS/正文。
  - 越南语与 Unicode：`segmentForFts` 保留全部 Unicode 字母/数字/组合变音符；
    `search_title`/`search_body` 改用 `unicode61 remove_diacritics 2`；
    schema v4 升级自动重建派生搜索索引，保留收藏、历史、正文缓存与设置。
  - 索引新鲜度：`SearchResults` 增加 `indexIndexedAt`/`indexStale`（24h）；
    启动/回前台过期后台全量刷新；搜索零结果且过期时后台刷新一次并自动重搜；
    零结果提供「更新词条目录」、过期结果提供「更新」；文案改为「本地索引中没有匹配的词条」。
  - 归档隔离：`/deleted:`、`/deleted-info:` 明确为特殊官方页面，不进入索引、搜索、正文缓存
    或与正式词条合并；归档独立索引/展示策略仅完成研究，未实现。
  - 新增真实 1315 条语料回归/抽样/性能/旧库迁移测试与 `research/reports/11_search_audit.json`、
    ADR 0032；核心 207 通过 + 2 skipped，App 213 通过 + 32 skipped，analyze 均 0 issue。
- 正式发行版本号 `v0.1.1`（`versionName` `0.1.1` / `versionCode` `2004`，严格大于
  已分发的 `v0.1.0` `versionCode` `2002` 及内部构建 `2003`）；ARM64 Release 包
  `lmwiki-0.1.1-arm64.apk`，23,293,524 bytes，
  SHA-256 `4bc834904c0891c67b47cac20090242e815da79735f1a2fa29eaf6568f4ae148`。
  已替换官网直链与 README；APK v2 签名，证书与 `v0.1.0` 一致（可直接覆盖升级）。
  真机人工验收由负责人完成；未进入 Phase 6。

## v0.1.0 — 正式版（2026-12-17）

- 客户端接入自有后台远程内容：启动、回前台（30 分钟节流）与下拉刷新读取 `/api/v1/config`，失败静默降级。
- 首页 Banner 轮播：支持词条、论坛主题、通告与 https 外链跳转，遵循站内路由与内容分级。
- 首页公告：公告条与弹窗，支持 `once` / `daily` / `launch` / `always` 展示方式与版本范围，已读状态本地保存。
- 后台修复：公告与 Banner 的 ISO 8601 时间统一按 UTC 规范化，图片/外链强制 HTTPS，跳转目标校验；管理端补齐中文标签、目标格式提示与生效期展示。
- 版本升级为 `0.1.0` 正式版（versionCode 2002，构建标识「正式版」）；官网、README 与线上 APK 同步更新。

## Phase 5.4（开发记录，非正式发行）

- 建立持久化项目上下文：`PROJECT_STATE.md`、`USER_FEEDBACK.md`、`PRODUCT.md`、
  `MOTION_SYSTEM.md`、`PERFORMANCE.md`、`NETWORK.md`、`PRIVACY.md`、`ADMIN_SYSTEM.md`。
- 账号：官方会话身份多证据识别（用户名/头像），个人中心去技术说明，诊断页展示证据来源。
- 用户主页：去除重复账户区块、Karma 本地化、缺失字段隐藏、隐私说明精简。
- 导航：一级页退出确认、Predictive Back、官方 WebView 返回优先网页历史。
- 动态：四类动态图标语义化；论坛 RSS 按帖子去重、按主题聚合（参与者和窗口条数）。
- 首页「更多」打开原站完整列表；网络诊断页提供 DNS/TCP/TLS/TTFB 与脱敏报告。
- 状态保持：切 Tab、主题与尺寸变化保留滚动与搜索输入，首页不重复请求。
- 性能与动效：六档性能模式、八项动效开关、设备能力读取与持续掉帧降档；
  图片共享元素、分段指示器、收藏回弹、分类淡入与品牌色刷新。
- 设置新增「性能与动效」：模式、自定义、预览与恢复默认。
- 设置分级：外观、阅读、性能、网页、网络、存储、通知、实验、高级、关于。
- 阅读：标题 w500、顶栏滚动标题、阅读进度、返回顶部；图库改为原比例单列。
- 存储：按数据库/正文/草稿/设置/网页数据/临时/其他实测，可清理一天前临时文件。
- 搜索标题命中高亮；复制原文链接；深链接回流。
- 实验性横屏：默认竖屏，宽屏使用侧栏导航。
- 后台生产部署：FastAPI + SQLite 与 React 管理端上线 `https://lmwikiapp.lz-s.cn`，
  HTTPS、systemd 与证书自动续期；Banner/公告/远程配置 API。
- 使用统计（ADR 0031）：首次启动隐私同意，可随时关闭或重置匿名标识；
  上报启动/前台、词条打开与登录；后台新增登录用户、DAU/WAU/MAU、
  词条打开趋势与排行；原始事件保留 90 天。
- 修复统计上报：冷启动设置异步加载后未上报启动事件（`AnalyticsGate` 改为
  监听上报器可用后再发送）；内部开发构建 `lmwiki-5.5.1-arm64.apk`（未作为正式发行版本，
  正式发行版本见 `v0.1.1`）。
- 官网上线 `https://lmwiki.lz-s.cn`：纸白画布与手机界面示意、特性/原则/下载/
  隐私/FAQ 单页，直链 APK 下载与 SHA-256 复制；源站 Let's Encrypt，Cloudflare 代理。
- 开源公开：新增 GPL-3.0 LICENSE，重写 README（官网/下载/构建/隐私/授权），
  清理用户资料夹具中的真实姓名与个人网站占位并修正 `main` 指向当前稳定版本。
- APK：ARM64 23,448,553 bytes；Universal 67,747,792 bytes；调试证书，兼容 5.3 安装。
- 署名：关于页与 README 统一 BillWGong。
-（后续条目随 Phase 5.4 提交补充）

## Phase 5.3（2026-12-13，开发记录，非正式发行）

- 官方网页会话五态、登录返回、重启复验、账号卡片与退出流程。
- 网页打开方式：内置 WebView / Custom Tabs / 外部浏览器与浏览器选择。
- 词条缓存先读后验：TTL、sitemap 水位、首页最近编辑、编辑后返回、并发合并。
- schema v3：`needs_revalidate`，旧库自动补列。
- 每日请求总量限制可关闭；保留间隔、并发、退避、429 与真实计数。
- 站内链接分类；`notice:NN` 原生通告页；未索引页面交官方网页。
- 论坛嵌套回复递归解析，保留父子关系、锚点与阅读结构。
- 用户主页补充国家/地区、网站、账户类型、Karma；贡献数据如实隐藏。
- 内置 Noto 拉丁/越南语子集（SIL OFL 1.1）。
- 首页统计压缩、探索双列媒体网格、社区标签收敛。
- APK：Universal 67.19 MB；ARM64 23.03 MB；签名与已安装版本兼容。

## Phase 5.2（2026-12-13，开发记录，非正式发行）

- Skills 驱动设计与精修；官方登录入口、头像 CDN、正文图片排查。
- 默认黑体正文、宋体 w400；最新发现倒序；探索页本地浏览。
- 截图目录 `phase5_2/before|current|compare`。

## Phase 5.1（2026-12-12，开发记录，非正式发行）

- Direction C+ 五入口、自定义设计系统、官方网页协作容器、本地编辑器。
- 首页预算降级、官方页面生命周期修复。

## Phase 5 / 4.5（2026-12-12，开发记录，非正式发行）

- 社区只读：论坛、讨论入口、用户资料、成员列表。
- 社区能力研究、认证/写入边界 ADR 0012–0016。

## Phase 4（2026-12-12，开发记录，非正式发行）

- 核心阅读页、目录、脚注、图片查看器、收藏/历史/缓存、搜索、动态。
- 阶段验收 83/97，稳定基线 `main`。

## Phase 3（2026-12-12，开发记录，非正式发行）

- Flutter 客户端框架、五 Tab、设置、诊断、请求调度与预算。

## Phase 2（2026-12-11，开发记录，非正式发行）

- Dart 数据引擎 `packages/lmwiki_core`：解析、数据库、FTS5、同步、策略。

## Phase 1 / 0（2026-12-11，开发记录，非正式发行）

- 产品/架构/设计/数据/同步/搜索/渲染规格；站点能力与风险研究。
