# 社区能力研究（Phase 4.5）

> 研究时间：2026-12-12（UTC）。
> 范围：Wikidot 官方 XML-RPC API、平台公开页面、本站站规与指导页。
> 关联：`docs/AUTH_SPEC.md`、`docs/EDITOR_SPEC.md`、`docs/FORUM_SPEC.md`、`docs/USER_PROFILE_SPEC.md`、`docs/adr/0012`–`0015`
> 结论用途：决定 LMWiki CN 的社区能力（登录、编辑、标签、论坛、用户资料）能做什么、不能做什么、要等什么授权。

## 0. 方法与边界（本轮实际做了什么）

| 项 | 说明 |
| --- | --- |
| 访问方式 | 匿名，仅 `GET` 公开页面与官方文档页；**无登录、无 API Key、无写入** |
| 请求量 | 两轮共 21 次页面读取（wikidot.com 10 次、lostmedia.wikidot.com 11 次）+ 4 次站外搜索；无并发、无重试风暴 |
| 未做 | 未注册账号、未使用任何凭据、未调用 XML-RPC、未发帖、未编辑、未上传文件 |
| 合成数据测试 | 本轮未进行；写入路径测试必须在获得许可的测试 Wiki 中进行（见 `docs/CHECKLIST.md` 第 9 节） |
| 结论标注 | 每条结论标「据官方文档」「据公开页面实测」「第三方资料（未核实）」 |

**核心判断：官方 API 确实存在且覆盖读取源码与保存页面，但它的可用性取决于「用户计划 + 站点是否开启 API access」两个我们无法单方面满足的条件；论坛写入没有任何官方接口。**

### 0.1 修订记录（2026-12-12，Phase 4.5 review）

首版研究有三处结论需要纠正，本文件已就地修订，**原始证据与来源保留**，纠正原因一并记录：

| # | 原结论 | 纠正后 | 原因 |
| --- | --- | --- | --- |
| 1 | 「Wikidot 无头像体系，只能用首字母占位」 | Wikidot 官方支持头像上传、默认头像、站点级开关、用户名旁显示与 Karma 标识；本站已实际输出头像 | 首版只看了 `user:info` 的文本化输出与 `span.printuser` 的纯文字渲染，漏掉 `avatar.php` 图片与 `explore-features` 的 AVATAR 条目。本轮用原始 HTML 复核，词条署名、成员列表、论坛帖、用户主页四处均有 `<img ... avatar.php?userid=...>` |
| 2 | 「API Key 是唯一长期认证路线」 | 改为 A/B/C/D 能力分层：A 匿名、B 官方网页入口（Chrome Custom Tabs）、C 获授权的 XML-RPC、D 未来经平台许可的第三方认证 | 产品负责人指出 API Key 受计划与站点开关双重限制，不能承担「长期唯一路线」；官方网页入口才是所有用户都可用的 B 层 |
| 3 | 论坛写入「永久不做」 | 原生写入**暂缓**（deferred），等待平台提供受支持接口或明确授权；V1 提供经内容政策校验的官方网页入口 | 「当前无受支持接口」不等于「永远不做」；把临时技术限制写成永久产品决策是错误的 |

复核请求：4 次原始 HTML 读取（论坛主题、词条页、成员列表、用户主页），仍为匿名只读。

## 1. 平台与账号体系

| 事实 | 依据 | 对本项目的影响 |
| --- | --- | --- |
| 全 Wikidot 网络共用一套账号，同一身份跨站通用 | `doc:users` | 无需也不得自建账号体系；客户端只做 Wikidot 身份的凭据载体 |
| 站点角色：匿名 / 注册用户 / 成员 / 版主（页面、论坛）/ 管理员 / Superuser | `doc:users` | 「本站成员身份」可判定；「权限位」无接口，只能靠页面与操作结果推断 |
| 成员加入方式：申请、成员密码、管理员邀请 | `doc:users` | 客户端不能代替用户加入站点，只能外链申请页 |
| 计划：Free / Pro Lite / Pro / Pro+ / Community Site | `plans` | **XML-RPC api 一栏：Free 为「-」，Pro 系与 Community 为「yes」** |
| API 需在站点后台开启：`Admin Panel » Security » API access`，默认无人有权限 | 官方 developer 文档「I want API access」 | 即使有 Key，本站未开启则所有调用失败 → 必须由站务授权 |

## 2. 官方 XML-RPC API

### 2.1 端点与认证

| 项 | 内容 |
| --- | --- |
| 端点 | `https://www.wikidot.com/xml-rpc-api.php` |
| 传输 | XML-RPC over HTTPS，HTTP Basic Authorization |
| Basic user | 应用名（自定义字符串，用于标识客户端） |
| Basic password | 用户的 API Key |
| Key 位置 | `My Account » Settings » API access`，用户可重新生成 |
| 速率 | 240 req/min（per user） |
| 授权模型 | Key 即身份：官方原文「This would be the same as giving someone username and password」 |

### 2.2 现行方法清单（据官方 `doc:api`）

| 命名空间 | 方法 | 能力 |
| --- | --- | --- |
| system | `listMethods` `methodHelp` `methodSignature` `multicall` | 自省与批量调用 |
| categories | `select` | 站点命名空间列表 |
| tags | `select` | 站点 / 分类 / 指定页面的标签集合（只读） |
| pages | `select` | 按分类、标签、创建者、评分筛选页面全名（只读） |
| pages | `get_meta` | 最多 10 页的元信息：`created_at/created_by/updated_at/updated_by/title/tags/rating/revisions` |
| pages | `get_one` | 单页全量：含 **`content`（wikitext 源码）**、`html`、`comments` 计数 |
| pages | `save_one` | 保存页面：`title` `content` `tags` `parent_fullname` `save_mode` `rename_as` `revision_comment` `notify_watchers` |
| files | `select` `get_meta` `get_one` `save_one` | 附件枚举 / 元信息 / 下载（≤6MB）/ 上传（≤50MB，受站点配额限制） |
| posts | `select` `get` | **仅评论（comments）**；`thread` 参数标注「not yet implemented」 |
| users | `get_me` | 当前 Key 对应用户：`name`（URL 形式）、`title`（显示名）、`id` |

已删除、不可依赖的方法：`site.pages`、`site.categories`、`page.get`、`page.files`、`page.save`、`user.sites`。

### 2.3 关键缺口

| 缺口 | 影响 |
| --- | --- |
| `posts` 无写入方法，且官方声明该命名空间「not yet stable」 | 论坛发帖/回复/编辑帖子**无官方路径** |
| `save_one` **没有 revision / 基线 / ETag 参数** | 服务端不支持原子「比较并交换」，冲突检测只能在客户端尽力而为 |
| 无删除页面方法 | 归档/删除只能由站务在网页完成 |
| 无修订历史方法（只有 `revisions` 计数） | 不能列历史版本、不能取旧版源码、不能做官方 diff |
| 无成员/权限方法（只有 `users.get_me`） | 无法直接取「是否成员、是否版主、具体权限位」 |
| 无消息/通知方法 | 不能收发 Wikidot 私信，无法接入社区提醒系统 |

### 2.4 计划与门槛

| 计划 | XML-RPC | 备注 |
| --- | --- | --- |
| Free | **不可用**（plans 表为「-」） | 第三方资料称可「申请开通」，属 application-only、需等待；**官方现行 plans 表未承诺**，标注「待账号验证」 |
| Pro Lite / Pro / Pro+ | 可用 | 用户自助取 Key |
| Community Site | 可用 | 需站务/平台授予，站点级 |

因此存在两个独立门槛，缺一不可：

1. **用户侧**：账号具备 API Key（Pro 计划，或免费账号获批）；
2. **站点侧**：`lostmedia.wikidot.com` 在 Admin Panel 开启 API access（默认关闭）。

目前二者都无法从公开渠道确认，**本站是否开启 API access 未知** → 全部写能力默认「待授权验证」。

## 3. 逐项能力矩阵

状态定义：

| 代码 | 含义 |
| --- | --- |
| `API` | 官方 API 明确支持（文档可查，仍需账号与站点开启） |
| `PUB` | 公开页面匿名可获取，已实测 |
| `ACCT` | 需要账号验证：接口存在但必须持有效凭据才能确认行为 |
| `AUTH` | 需要站务或平台授权：涉及站点设置、计划、管理层许可 |
| `NONE` | 尚未找到可靠实现方案；不得基于未公开接口臆造 |

### 3.1 认证与身份

| 能力 | 状态 | 依据与说明 |
| --- | --- | --- |
| 第三方登录取代密码 | `NONE` | 官方仅提供 API Key，无 OAuth / SSO；社区确认「除 Facebook 登录 Wikidot 自身外无 SSO」 |
| 用户名 + 密码登录 | `NONE` | 只能走网页登录表单（未公开接口、需明文密码）→ 禁止实现 |
| API Key 认证 | `API` | HTTP Basic；Key 等价密码；可重新生成 |
| 免费账号取得 Key | `AUTH` | plans 表为不可用；第三方资料称可申请。需真实账号验证 |
| 站点开启 API access | `AUTH` | `Admin Panel » Security » API access`，默认关闭 |
| 当前用户身份 | `API` | `users.get_me` → `name` / `title` / `id` |
| 本站成员身份 | `PUB` | `/system:members` 匿名可读，含头像、用户名与加入时间（实测第一页 106 人） |
| 全量成员名单 | `ACCT` | 分页为「page 1 of 27」，翻页是 `javascript:;` + `updateMemberList(id, n)`，无静态链接；深翻属模块内部 AJAX，不作为支持能力 |
| 成员/版主/管理员角色 | `ACCT` | `[[module Members group="admins"]]` 需站点页面实际调用；未见统一入口 → 需账号与站务确认 |
| 细粒度权限位 | `NONE` | 无接口；只能由操作结果（403/错误文案）反推 |
| 会话/Key 失效 | `ACCT` | Key 被重新生成即失效；具体错误码需账号验证 |
| 账号切换 | `API` | 客户端本地行为：替换 Key 并重新 `get_me` |

### 3.2 用户资料

| 能力 | 状态 | 依据与说明 |
| --- | --- | --- |
| 公开用户主页 | `PUB` | `https://www.wikidot.com/user:info/<name>`；实测含头像、注册时间、Karma、成员/版主/管理员身份分区、近期贡献、近期帖子 |
| 注册时间 | `PUB` | 同上，精确到分钟 |
| 公开简介 | `PUB` | 主页自填的介绍性文本；**不采集**「Real name」「Website」等身份/联系方式字段 |
| 加入本站时间 | `PUB` | `/system:members` 的「自 <日期>」列（实测第一页 106 人） |
| 贡献记录 | `PUB` + `API` | 主页「Recent contributions」为网页；`pages.select(created_by=…)` 可列「创建的页面」（非全部编辑） |
| 用户数字 ID | `PUB` | 头像 URL 中直接暴露 `userid`（如 `userid=8108397`），可作为稳定引用 |
| 头像 | `PUB` | 官方功能：用户可上传头像、设默认头像或关闭；站点可统一关闭展示。本站在词条署名、成员列表、论坛帖、用户主页四处均输出头像 |
| 头像 URL | `PUB` | 实测 `https://www.wikidot.com/avatar.php?userid=<id>&size=small&v=<hash>`；主页版本无 `size` 参数；`v` 为版本哈希，可用于缓存失效。**URL 非文档化**，只能从页面或该模式读取，不得用于其他用途 |
| Karma 标识 | `PUB` | 作为头像背景图：`https://www.wikidot.com/userkarma.php?u=<id>`；只展示原始图形，不推断等级名称 |
| 用户名点击跳转 | `PUB` | 词条内 `.printuser` 可解析；讨论帖作者可解析；`[[*user 名称]]` 语法会输出带头像的用户链接 |

### 3.3 词条源码与编辑

| 能力 | 状态 | 依据与说明 |
| --- | --- | --- |
| 源码（wikitext）获取 | `API` | `pages.get_one.content`；匿名网页不可得（Phase 0 已证） |
| 源码只读查看 | `API` | 同上；建议用只读 Key |
| 本地预览 | `NONE` | 无服务端渲染接口；只能本地渲染，**不得声称等同于站点渲染** |
| 官方差异对比 | `NONE` | 无历史/diff API；只能对比「本地基线源码 vs 编辑中源码」 |
| 保存词条 | `API` | `pages.save_one`，需读写 Key；`save_mode` 支持 `create` / `update` / `create_or_update` |
| 创建词条 | `API` | `save_mode=create` 可避免覆盖既有页；站点规范要求先保存再标「起草中」 |
| 编辑摘要 | `API` | `revision_comment` |
| 通知关注者 | `API` | `notify_watchers`（默认 false，客户端必须让用户显式选择） |
| 重命名 | `API` | `rename_as`；本站规范要求重命名属特殊操作，需按站规申请 |
| 删除/归档 | `NONE` | 无 API；只能由站务网页操作 |
| 编辑冲突检测 | `ACCT` | 服务端无基线参数 → 只能「提交前重读比对 + 提交后复核」；真实并发窗口需账号验证 |
| 编辑保护 | `ACCT` | 保护状态无接口；只能用 `编辑保护` 标签做前置提示 + 保存失败兜底 |
| 附件上传 | `API` | `files.save_one`；V1.x 不做（授权与体积风险） |

### 3.4 标签

| 能力 | 状态 | 依据与说明 |
| --- | --- | --- |
| 读取页面标签 | `API` + `PUB` | `pages.get_meta.tags` / `.page-tags` |
| 站点标签全集 | `API` + `PUB` | `tags.select` / `/system:page-tags`；可区分「已有标签」与「新标签」 |
| 添加/删除标签 | `API`（间接） | `pages.save_one.tags` 为**全量替换**，无独立 add/remove → 必须读改写 |
| 标签并发保护 | `NONE` | 无版本校验；他人同时改标签会被覆盖 → 提交前重读 + 明示风险 |
| 站务专属标签识别 | `PUB` | `/guide:tags`：`待改进` `来源缺失` `待处理` 仅站务可增删；`起草中` 限创建者/重写者/站务 |
| 编辑保护标签 | `PUB` | `编辑保护` 标记与页面锁定同步 |

### 3.5 论坛

| 能力 | 状态 | 依据与说明 |
| --- | --- | --- |
| 板块列表 | `PUB` | `/forum:start` 分类 + 主题数/帖数/最新回复（实测） |
| 板块内主题分页 | `PUB` | `/forum/c-<id>/p/N`，20 主题/页，实测「page 1 of 201」 |
| 排序切换 | `PUB` | `/forum/c-<id>/sort/start` |
| 置顶主题 | `PUB` | 列表标题前缀「置顶:」 |
| 主题与嵌套回复 | `PUB` | `/forum/t-<id>/<slug>`；`.post-container` 嵌套树；`#post-<id>` 永久链接 |
| 帖子分页 | `ACCT` | 长主题分页路径（`/p/N`）未逐条验证，需 1 次针对性只读验证 |
| 论坛 RSS | `PUB` | `/feed/forum/threads.xml`、`posts.xml`、板块级 `ct-<id>.xml` / `cp-<id>.xml` |
| 发新主题 / 回复 | `NONE`（暂缓） | 当前无官方 API；网页提交走未公开的 AJAX 模块接口。**决策为暂缓**，等平台提供受支持接口或明确授权；V1 提供官方网页入口（B 层） |
| 引用回复 / 编辑自己帖子 | `NONE`（暂缓） | 同上；当前只能通过官方网页完成 |
| 删除/移动主题 | `NONE` | 版主网页操作，无 API |

### 3.6 举报、提醒与合规入口

| 能力 | 状态 | 依据与说明 |
| --- | --- | --- |
| 站点举报按钮 | `NONE` | 本站无结构化举报入口；站规要求「联系站务」 |
| 举报入口（外链） | `PUB` | `guide:site-rules`、`meet-the-staff`、讨论区发帖；客户端只做入口与文案 |
| 社区提醒系统 | `NONE` | 第三方 Notifier 走 Wikidot 私信；无消息 API，客户端不能收发 → 只做说明与外链 |
| 站内通知/未读 | `NONE` | 无接口，不实现 |

### 3.7 内容与合规

| 能力 | 状态 | 依据与说明 |
| --- | --- | --- |
| 讨论内容授权 | `AUTH` | 站点授权页只说明正文 CC BY-SA 4.0；讨论区未说明 → 只做只读展示与原文入口，不缓存全量 |
| 用户资料再分发 | `AUTH` | 公开主页可读，但「简介/贡献」属个人信息，默认不落库、不聚合 |
| 附件授权 | `AUTH` | 与 Phase 0 结论一致：未确认前只外链 |

### 3.8 认证与账号能力分层（A–D）

API Key 受「用户计划 + 站点开关」双重限制，**不能作为唯一长期路线**。账号相关能力按四层组织：

| 层 | 名称 | 覆盖能力 | 依赖 | 状态 |
| --- | --- | --- | --- | --- |
| A | 匿名原生客户端 | 阅读、搜索、收藏、动态、论坛与用户主页只读 | 无 | Phase 4 进行中 / P5-01..04 |
| B | 官方网页账号操作入口 | 登录、编辑、标签管理、发帖与回复、举报、提醒设置 | 系统浏览器（Chrome Custom Tabs） | 已实现（P5-15；系统浏览器；Custom Tabs 真机待验） |
| C | 获授权的 XML-RPC 集成 | 原生源码读取、编辑器、标签工具、冲突复核 | 用户 API Key + 站点开启 API access | 待授权（P5-05..12） |
| D | 未来经平台许可的第三方认证 | 免粘贴 Key 的原生登录 | Wikidot 明确许可的机制 | 平台未提供，保持观察，不自行实现 |

B 层（官方网页入口）的硬约束：

| 约束 | 说明 |
| --- | --- |
| 只启动 URI | 用 Chrome Custom Tabs（Android）打开 `lostmedia.wikidot.com` / `www.wikidot.com` 官方页面 |
| 不读取浏览器数据 | 不获取密码、Cookie、会话令牌、LocalStorage；不注入 JS；不拦截请求；不读 DOM |
| 不冒充登录态 | 浏览器里已登录 ≠ App 已登录；App 内不得显示「已登录」「已连接账号」 |
| 不代填不代提交 | 不自动填表、不代替点击保存、不代理发帖 |
| 返回不假设成功 | 回到 App 后不认为操作已完成；如需确认，只能用 C 层重新读取 |
| 可回退 | 未安装支持 Custom Tabs 的浏览器时，退回系统浏览器 Intent；两者行为一致 |

D 层不设实现计划：在没有平台书面许可前，不逆向认证接口、不模拟登录、不复用会话。

## 4. 对产品目标的直接影响

| 产品目标 | 结论 | 处理 |
| --- | --- | --- |
| 1. 用 Wikidot 账号登录/退出 | 分两层：B 层官方网页完成登录/退出（所有用户可用）；C 层 API Key 仅供原生读取与写入，且需计划与站点开关 | B 层入口常驻；C 层默认隐藏，授权后启用 |
| 2. 当前用户身份/成员身份/权限 | 身份可（C 层）；成员身份可（成员列表第一页）；权限位不可 | 权限以「能力探测 + 操作结果」表达，不展示猜测的权限清单 |
| 3. 查看公开用户主页 | 可（跨域页面） | 需把 `www.wikidot.com` 加入白名单域名，且只读、不落库 |
| 4. 用户名可点击 + 头像 | **均可**：官方支持头像、默认头像、站点开关与 Karma 标识；本站四处页面均输出头像 | 用官方 `avatar.php` 头像；仅缺失时用首字母占位 |
| 5. 简介/注册时间/加入本站时间/贡献 | 前三者可；贡献仅「创建页面」与主页近期贡献 | 贡献必须标注口径与时间范围；不采集真实姓名、联系方式、位置、生日 |
| 6–8. 源码编辑器/编辑/创建/预览/差异/摘要/冲突/草稿 | C 层：源码、保存、创建、摘要可；预览与差异只能本地；冲突只能尽力检测 | 见 `docs/EDITOR_SPEC.md`；预览必须标注「本地渲染，非站点预览」 |
| 9. 标签增删改 | C 层可（全量替换），需读改写与站务标签保护 | 见 `docs/EDITOR_SPEC.md` 第 7 节 |
| 10–12. 讨论区/论坛/发帖/回复/编辑帖子 | **读取可（A 层）；原生写入暂缓（无受支持接口）** | 论坛只读；发帖/回复/编辑经 B 层官方网页入口完成 |
| 13. 举报与提醒适配 | B 层外链入口 | 不伪造举报按钮、不实现私信与通知 |

## 5. 平台条款、稳定性与风险

| 编号 | 风险 | 依据 | 应对 |
| --- | --- | --- | --- |
| C1 | API 可能整体不可用（站点未开启或用户免费） | 官方文档：默认无人有 API 权限 | 功能默认隐藏；检测失败即回退只读与网页入口，不伪造成功 |
| C2 | API Key 等价账号密码 | 官方原文 | Keystore 存储、不落库、不打日志、可一键撤销（见 `docs/AUTH_SPEC.md`） |
| C3 | `posts` 命名空间不稳定 | 官方声明 | 不依赖；只用其读评论作为可选增强 |
| C4 | 无服务端冲突控制 | `save_one` 无 revision 参数 | 基线 + 提交前重读 + 提交后复核 + 明确用户确认（ADR 0013） |
| C5 | 论坛 AJAX 接口未公开 | 无文档 | 原生写入**暂缓**（非永久不做）；V1 走官方网页入口（ADR 0015） |
| C6 | 网页登录需明文密码 | 无 OAuth | 禁止实现；不做「cookie 复用」类黑盒方案 |
| C7 | 用户资料属个人信息 | 公开页可读 | 仅当前会话内存展示，不写库、不聚合成画像 |
| C8 | 讨论内容授权未明 | `/system:cc` 只覆盖正文 | 只读展示 + 原文入口，不缓存全文 |
| C9 | 站点 2026 年时间戳异常 | Phase 0 R8 | 时间仍以 UTC 存储与展示，不据此推断新鲜度 |
| C10 | 计划/权限随时可变 | 平台商业策略 | 能力探测每次会话重跑；权限变更即时降级 |
| C11 | 浏览器入口被误解为「App 已登录」 | B 层机制 | UI 明确「操作在 Wikidot 官方网页完成」，不显示已登录状态（ADR 0016） |
| C12 | 头像 URL 非文档化、站点可整体关闭头像 | `explore-features`、实测 DOM | 头像加载失败或字段缺失即回退首字母占位；不重试、不拼接他人 ID |
| C13 | 成员列表深翻依赖模块内部 AJAX | 实测 `updateMemberList(...)` | 只支持第一页；不做深翻，不推断「非成员」 |

## 6. 未验证清单（需要账号或授权）

| 编号 | 待验证项 | 需要的条件 | 影响文档 |
| --- | --- | --- | --- |
| V1 | 免费账号能否取得 API Key | 真实账号 + 平台审批 | `AUTH_SPEC` |
| V2 | 本站是否开启 API access | 站务确认（Admin Panel） | 全部写能力 |
| V3 | `pages.get_one` 在本站返回的字段与体积 | 有效只读 Key | `EDITOR_SPEC` |
| V4 | `save_one` 的冲突/保护/无权限错误形状 | 测试 Wiki + 可写 Key | `EDITOR_SPEC` 第 6 节 |
| V5 | 只读 Key 与读写 Key 的实际差异 | 账号设置页 | `AUTH_SPEC` 第 3 节 |
| V6 | 长主题分页路径与「编辑」入口 | 1 次只读请求 | `FORUM_SPEC` |
| V7 | `/system:members` 分页与管理员分组入口 | 只读请求 + 站务确认 | `USER_PROFILE_SPEC` |
| V8 | 用户主页各分区的稳定性与空字段表现 | 抽样 3–5 个用户 | `USER_PROFILE_SPEC` |
| V9 | Wikidot ToS 对自动化访问的明确条款 | 平台条款页（本轮抓取为空） | `CONTENT_POLICY` |
| V10 | 讨论区内容授权口径 | 站务答复 | `CONTENT_POLICY` |
| V11 | 本站头像是否对所有访客展示、受限词条页头像是否照常输出 | 抽样只读（已见普通页正常） | `USER_PROFILE_SPEC` |
| V12 | Chrome Custom Tabs 在目标 Android 版本/浏览器上的行为（返回、无浏览器回退） | Android 真机 | `AUTH_SPEC`、`FORUM_SPEC` |
| V13 | 成员列表是否存在静态深翻路径 | 只读请求 + 站务确认 | `USER_PROFILE_SPEC` |
| V14 | 用户主页「简介」对应的确切字段与空值表现 | 抽样 3–5 个用户 | `USER_PROFILE_SPEC` |

以上任一项未完成，对应能力在 `docs/TASKS.md` 中保持 `blocked` 或 `pending`，**不得**在验收清单中勾选。

## 7. 研究结论

1. **当前唯一受支持的凭据式集成是 API Key（HTTP Basic）**：没有 OAuth，也没有第三方登录。
   免费账号与站点开关是两个独立门槛，本站均未确认。但 API Key 只是 C 层，
   账号操作的长期主路径是 **B 层官方网页入口**（所有账号可用，无需客户端持有凭据）。
2. **读取侧能力足够**：源码、元信息、标签、页面列表、当前用户身份、头像、论坛与用户资料都能拿到；
   头像有官方体系（`avatar.php` + `userkarma.php`），本站四处页面均实际输出。
3. **写入侧能力残缺**：能保存页面与标签，但没有服务端条件写入保证、没有删除、没有历史；
   论坛写入当前没有受支持接口，**决策为暂缓**，等平台接口或授权。
4. **因此产品按 A/B/C/D 分层推进**：A 层匿名阅读永远可用；B 层官方网页入口覆盖账号操作；
   C 层在授权后提供原生读取与写入；D 层只在平台明确许可后考虑。
5. **不得把未公开网页接口包装成 API**：`ajax-module-connector.php` 一类入口不在任何官方文档中，
   不实现、不测试、不写进能力矩阵的「支持」栏。

## 8. 来源

| 来源 | 用途 |
| --- | --- |
| `https://www.wikidot.com/doc:api` | 现行方法清单、240 req/min、`save_one` / `get_one` 参数 |
| `https://developer.wikidot.com/doc:api` | HTTP Basic 认证、Key 即身份、Key 位置 |
| `https://developer.wikidot.com/i-want-api-access` | Pro 用户自助取 Key；站点需开启 API access |
| `https://www.wikidot.com/plans` | Free 无 XML-RPC；Pro 系与 Community 有 |
| `https://www.wikidot.com/doc:users` | 账号、成员、版主、管理员、Superuser |
| `https://www.wikidot.com/doc-modules:members-module` | 成员列表属性（`group` / `showSince` / `order`） |
| `https://lostmedia.wikidot.com/system:members` | 成员名单与加入时间（匿名实测） |
| `https://lostmedia.wikidot.com/forum:start` | 13 个板块（4 个分区）、主题/帖数、RSS |
| `https://lostmedia.wikidot.com/forum/c-7851843/help-search` | 板块分页 201 页 × 20、排序、置顶 |
| `https://lostmedia.wikidot.com/guide:article` | 新建流程、编辑保护、归档、特殊操作申请 |
| `https://lostmedia.wikidot.com/guide:tags` | 标签权限：页面标记仅站务；警告标签可见性 |
| `https://lostmedia.wikidot.com/guide:site-rules` | 编辑他人词条、标签职权、处罚与申诉 |
| `https://lostmedia.wikidot.com/guide:getting-start` | 创建词条与「先保存再加标签」流程 |
| `https://lostmedia.wikidot.com/guide:notification` | 第三方 Notifier 提醒系统（私信） |
| `https://www.wikidot.com/user:info/h-w` | 公开用户主页字段与头像实测（原始 HTML） |
| `https://www.wikidot.com/more:explore-features` | AVATAR / GRAVATAR / KARMA / FORUM SIGNATURE 官方条目（修订用） |
| `https://www.wikidot.com/doc-wiki-syntax:users` | `[[user]]` 与 `[[*user]]`：后者带 buddy icon（头像）（修订用） |
| `https://lostmedia.wikidot.com/forum/t-18535122` | 原始 HTML：43 处 `.printuser.avatarhover` 与 `avatar.php?userid=`、`userkarma.php?u=`（修订用） |
| `https://lostmedia.wikidot.com/phigros` | 原始 HTML：词条署名 5 处带头像；`top-info` 创建者结构（修订用） |
| `https://lostmedia.wikidot.com/system:members` | 原始 HTML：106 人/页、带头像、分页为 JS `updateMemberList`（修订用） |

第三方资料（未核实，仅用于提出待验证假设）：`ste-wiki.wikidot.com/access-forbidden`（免费用户可申请 Key、只读/读写 Key 区分）、`editor.wikidot.com/thread:171`、`community.wikidot.com/forum/t-764270`（头像上传入口）。
