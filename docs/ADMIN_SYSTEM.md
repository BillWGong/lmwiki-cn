# 后台管理平台（Phase 5.5）

> 状态：**已实现并部署**（Banner、公告、远程配置、使用统计与版本发布管理）。
> 关联：`ARCHITECTURE.md`、`NETWORK.md`、`PRIVACY.md`、`PROJECT_STATE.md`、ADR 0033。

## 1. 目标与边界

LMWiki CN Admin 是项目自有的运营后台，用于：

- 首页 Banner
- 应用公告/启动弹窗
- 活跃与请求统计
- 自有服务访问控制
- 版本更新管理
- 用户反馈
- 远程配置

**不承担**：Wiki 正文代理、Wikidot 账号认证、镜像站、全站复制。

后台故障时，App 基础阅读、直接访问官方站点与本地离线功能必须继续可用。

## 2. 技术栈（建议）

| 层 | 选型 | 说明 |
| --- | --- | --- |
| 管理端 | React + TypeScript + Ant Design | 成熟 Dashboard；统一品牌 |
| 图表 | ECharts | 趋势与分布 |
| 服务端 | Python FastAPI | 易维护、OpenAPI |
| 数据库 | SQLite（小规模）/ MySQL | 按部署规模选择 |
| 反向代理 | Nginx + HTTPS | 宝塔管理 |
| 部署 | 宝塔面板 | 文档与模板 |

技术栈可调整，但必须说明理由并更新本文与 ADR。

## 3. 目录规划

```text
apps/lmwiki_app/        Flutter 客户端
apps/lmwiki_admin/      React 管理端
services/lmwiki_server/ FastAPI 服务
packages/lmwiki_core/   Dart 数据引擎
deploy/baota/           Nginx/服务/备份模板
docs/                   规格与部署文档
```

## 4. 功能模块

### 4.1 Dashboard

- DAU / WAU（7 日）/ MAU（30 日）/ 自然月活跃。
- 参与统计的安装数、新增安装数。
- 自有后台请求总数、每日/每小时趋势、来源 IP 请求次数。
- App 版本分布、匿名网络质量统计。
- 明确口径：设备活跃量 ≠ 真实用户人数；客户端上报 ≠ 服务端实测。

### 4.2 Banner

- 图片上传、标题、跳转地址、排序、启用/禁用、全局开关、起止时间。
- 明暗主题适配、预览、手势轮播/分页指示。
- 跳转类型：词条、论坛主题、通告、允许的外部链接。
- 只下发启用项；无 Banner 时模块完全隐藏。
- 远程图片/链接通过客户端安全与内容策略校验；禁止脚本/可执行内容。

### 4.3 通知与公告

- 启动弹窗、首页公告、维护通知、紧急消息、更新提示。
- 定时发布、自动过期、版本范围、频率（一次/每日/冷启动/常驻）。
- 预览、发布、编辑、撤回、停用。
- 安全 Markdown 子集；禁止任意 HTML/JS。
- 普通通知可关闭；避免重复骚扰。

#### 4.3.1 v0.1.x 旧客户端过渡升级公告（已发布客户端兼容边界）

- v0.1.0 / v0.1.1 的公告协议只读取 `id`、`title`、`body`、`kind`、`frequency`、
  `min_version`、`max_version`；`kind=update` 与 `frequency=launch` 均被识别，
  无需改成普通通知。
- 旧客户端公告正文为**纯文本**，不支持按钮、超链接、Markdown 或选择复制；弹窗只有
  「知道了」。因此升级引导必须把官网下载页地址写进 `body` 前两行
  （首页公告条也显示正文前两行），不能依赖点击跳转。
- v0.1.x 的公告只在以下时机重新请求 `/api/v1/config`：冷启动进程初始化、回到前台且距上次成功拉取超过 30 分钟、首页下拉刷新；同一进程仅自动弹窗一次。修改公告后必须彻底结束 App 进程再冷启动；仅切后台再回来可能仍用旧配置或不再弹窗。
- v0.1.x 自动弹窗要求 `settings.hasAnalyticsConsent == true`，该值在用户完成首次隐私选择（无论「同意并继续」还是「仅阅读，不参与统计」）后都会写入当前隐私版本，因此完成首启引导的用户均可自动弹窗。
- 2026-12-16 的早期 `0.1.0` 公开测试版（构建标识「公开测试版」、versionCode 2001）早于公告功能提交 `7bc3e4b`，完全没有 `/api/v1/config` 请求能力，也不属于正式发布 v0.1.0（正式版 versionCode 2002）；该类设备只能安装正式包后才能接收公告。
- 仅面向尚未升级的 v0.1.x 用户时设置 `min_version` 留空、`max_version=0.1.99`
  （命中 0.1.0/0.1.1，排除 0.2.0）；留空上限会让 v0.2.0 也收到旧版升级公告。
- Banner 无版本过滤能力，且会同时展示给 v0.2.0，因此不用于旧版本专属升级提示。

### 4.4 访问控制

- IP 白/黑名单、安装实例白/黑名单、临时限制、有效期、原因、解除。
- 管理员操作审计。
- 仅作用于自有服务；不干涉用户访问 Wikidot。
- 随机安装标识，不使用硬件指纹；处理代理来源 IP。
- 开源客户端可被修改，不宣称不可绕过的设备封禁；服务端是最终判断方。
- 不实现远程删除本地数据、远程执行代码或隐蔽控制。

### 4.5 版本管理（已实现，ADR 0033）

- 字段：`versionName`、`versionCode`、发布时间、Markdown 更新日志、APK 下载地址、
  文件大小、SHA-256、CPU ABI、最低兼容 `minVersionCode`、渠道（Stable/Beta）、
  状态（草稿/正式发布/撤回）。
- 上传 APK：服务端解析二进制 `AndroidManifest.xml` 与 `lib/<abi>/` 得到包名、
  versionCode、versionName、minSdk、ABI、大小与 SHA-256；或配置可信 HTTPS 地址。
- 发布：管理员鉴权，要求独立 Ed25519 私钥签名清单（私钥只存服务器受保护文件，
  600 权限，不入 Git）；禁止发布同版本或低于在线版本的版本。
- 撤回：公开接口立即不再返回；已发布/已撤回记录不可编辑。
- 公开版本检查：`GET /api/v1/releases/latest`，无需登录，不携带安装标识/账号/Cookie，
  不依赖统计授权；客户端拒绝降级并验证清单签名。
- 客户端：启动后非阻塞检查，24 小时自动节流，设置页手动检查；下载进度、取消、重试；
  校验大小、SHA-256、ABI、包名、versionCode、签名兼容性；Android 系统安装器覆盖安装，
  不静默安装、不绕过权限确认。
- 正式发行版本号只使用 `vMAJOR.MINOR.PATCH`（ADR 0034）；内部 Phase 编号不是发行版本。

### 4.6 用户反馈

- 类型：建议、UI/UX、网络、媒体、其他 Bug。
- 可选截图与脱敏诊断报告；发送前预览。
- 不默认包含凭据、历史、草稿、私信、精确位置。
- 后台：列表、分类、搜索、状态、处理记录、保留期限。

## 5. API 草案

```text
GET  /api/v1/config                远程配置（Banner/公告/功能开关）
GET  /api/v1/announcements         有效公告
POST /api/v1/telemetry/events      可选聚合事件（匿名安装 UUID）
POST /api/v1/feedback              用户反馈
GET  /api/v1/releases/latest       公开版本检查（channel/abi/version_code，无登录）
GET  /api/v1/releases/public-key   发布清单验签公钥（Ed25519）
GET  /api/v1/releases/files/{sha}.apk 已上传 APK 下载
GET  /api/v1/health                服务健康

POST /admin/api/login              管理员登录
GET  /admin/api/dashboard          统计
CRUD /admin/api/banners            Banner
CRUD /admin/api/announcements      公告
CRUD /api/v1/admin/releases        版本草稿、上传、发布、撤回
GET  /admin/api/feedback           反馈
CRUD /admin/api/access-rules       访问控制
```

- 公开 API 有速率限制、输入校验与输出最小化。
- 管理 API 需要会话、CSRF 防护、权限校验与审计。
- OpenAPI 由 FastAPI 生成；部署文档附示例。

## 6. 安全与部署

- 管理员认证、强密码、安全哈希（Argon2/bcrypt）、会话管理、登录限速、2FA。
- CSRF、XSS、SQL 注入、文件上传校验、API 限速、审计日志。
- `.env.example`、数据库迁移、首次初始化、Nginx 模板、服务自启、备份/恢复、
  升级/回滚、本地开发、API 文档。
- 不提交生产密码、私钥、数据库、IP 日志或 Token。
- 生产环境变更需维护者明确授权；不得在仓库或文档中写入真实管理员令牌、服务器 IP 或私钥。
- 公开文档使用 `admin.example.com` 等占位地址；禁止在仓库记录真实凭据。

## 7. 分阶段

1. ~~本地服务骨架 + 数据库 + 管理端登录~~ 已完成（令牌登录，非账号密码）。
2. ~~配置/公告/Banner~~ 已完成本地 CRUD；客户端只读对接待服务器地址。
3. ~~版本管理~~ 已完成（草稿/发布/撤回、APK 上传元数据与 SHA-256、Ed25519 清单签名、客户端 v0.2.0 更新流程）；反馈仍未实现。
4. ~~统计~~ 已完成匿名安装、DAU/WAU/MAU、版本分布与请求计数。
5. ~~生产部署~~ 已完成：`https://lmwikiapp.lz-s.cn`（HTTPS、systemd、certbot 自动续期）；官网为 `https://lmwiki.lz-s.cn`。

## 8. 当前实现（生产，2026-12-19）

| 项 | 位置 / 状态 |
| --- | --- |
| 服务端 | `services/lmwiki_server`（FastAPI + SQLite） |
| 管理端 | `apps/lmwiki_admin`（React + TypeScript + Ant Design + Vite） |
| 官网 | `apps/lmwiki_web`（静态单页，无外部依赖） |
| 部署 | `deploy/baota/` 模板；生产由 systemd + Nginx + Let's Encrypt 运行 |
| 测试 | `pytest` 20 项通过；`npm run build` 通过 |
| 公开 API | `/api/v1/health`、`/api/v1/config`、`/api/v1/events`、`/api/v1/events/batch`、`/api/v1/releases/latest`、`/api/v1/releases/public-key`、`/api/v1/releases/files/{sha}.apk` |
| 客户端接入 | 公告、首页 Banner 与远程配置；使用统计；应用内更新（v0.2.0） |
| 管理 API | `/api/v1/admin/banners`、`/api/v1/admin/announcements`、`/api/v1/admin/config`、`/api/v1/admin/stats`、`/api/v1/admin/releases`（含 `/upload`、`/{id}/publish`、`/{id}/withdraw`） |
| 鉴权 | `Authorization: Bearer <LMWIKI_ADMIN_TOKEN>`；未配置令牌时管理接口返回 503 |
| 运行环境 | `LMWIKI_PUBLIC_BASE_URL=https://lmwikiapp.lz-s.cn`；`LMWIKI_RELEASE_DIR`；`LMWIKI_RELEASE_SIGNING_KEY_FILE`（Ed25519 私钥，600 权限，仅服务器本地） |
| Nginx | `lmwikiapp.lz-s.cn` 的 `/api/` 允许 `client_max_body_size 300m` 以支持 APK 上传 |

实现边界：

- 不代理 Wiki 正文，不接管 Wikidot 认证，不保存 Cookie 或账号。
- 统计只使用用户同意后上报的随机安装 UUID；不采集 IMEI/MAC/序列号/硬件指纹。
- 版本检查不发送安装 UUID，与统计授权相互独立；更新下载只允许 HTTPS。
- 只按日聚合请求数，不保存原始 IP 日志；日志保留策略见部署文档。
- 管理端令牌存于 `sessionStorage`，关闭浏览器会话即失效。
- 用户反馈、访问控制、2FA、审计日志与 ECharts 图表尚未实现。
