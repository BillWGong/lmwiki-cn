# 用户反馈与验收记录

> 本文件是历次真机反馈的唯一台账。上下文压缩、会话切换后不得丢弃。
> 状态定义：`待调查` / `待开发` / `开发中` / `已实现待验收` / `验收通过` /
> `验收失败` / `受外部条件阻塞`。
>
> **代码提交或自动化测试通过，不得把状态改为「验收通过」；只有负责人真机确认才能通过。**
>
> 编号说明（2026-12-19）：新增 **P0 缺陷 SEARCH-01**；原 Phase 5.4 的 P1
> 「搜索建议、高亮、简繁/越南语归一化」重编号为 **SEARCH-02**，避免冲突。

## 1. Phase 5.2 反馈（2026-12-13）

| ID | 原始反馈摘要 | 优先级 | 根因/证据 | 修复 | 提交 | 自动化 | 真机 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| FB-5.2-01 | 宋体正文过重、长文本阅读差 | P0 | 测试字体 TTC 首 face 为 Songti SC Black；代码本身 w400 | 默认黑体；宋体显式 w400；层级重排 | `fa3587b` | `reading_typography_test` | 负责人认可改善 | 验收通过（长标题另见 READER-01） |
| FB-5.2-02 | 最新发现按 12/1→12/8 升序，首页展示 12/1 | P0 | 适配器沿用 DOM 升序 | 年/月/日排序键，倒序，缺失不推断 | `fa3587b` | `home_adapter_test` | 负责人确认排序修复 | 验收通过 |
| FB-5.2-03 | 探索页无关键词几乎空白 | P1 | 只有搜索结果视图 | 随机、最近搜索、订阅、媒体/状态/年代本地浏览 | `fa3587b` | Widget 测试 | 负责人认可有实际价值 | 验收通过（紧凑度见 EXPLORE-01） |
| FB-5.2-04 | 设计一致性、图标、截图目录 | P1 | 多处各自实现 | 收藏/媒体图标统一；输入框/chip 统一；目录拆分 | `fa3587b` | 截图/Widget | 部分认可 | 验收通过（新问题另立） |
| FB-5.2-05 | 真实账号、头像、正文图片待验 | P0 | 需真实环境 | 诊断分类、头像 CDN、MediaPolicy | `fa3587b` | `media_loader_test` | 未完成 | 已实现待验收（AUTH-05 失败） |
| FB-5.2-06 | 构建/签名/私有仓库 | P0 | — | Release APK、签名兼容、私有推送 | `fa3587b` | 构建 | 已安装 | 验收通过 |

## 2. Phase 5.3 反馈（2026-12-13 真机后）

| ID | 问题 | 优先级 | 现象/根因 | 修复 | 提交 | 自动化 | 真机 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| AUTH-05 | 已登录但不知道是哪个账号 | P0 | 官方页面身份区域未被充分解析 | 扩大身份选择器、头像/用户名提取、诊断页会话区 | `1a47d29` | `official_session_test` | 未验（需真实登录） | 已实现待验收 |
| AUTH-06 | 个人中心技术说明、盾牌代替头像 | P1 | 会话卡片文案与降级 | 真实头像/用户名；技术说明迁诊断 | `1a47d29` | `app_shell_test` 等 | 未验 | 已实现待验收 |
| PROFILE-01 | 主页空旷、字段重复、Karma 英文、隐私声明长 | P1 | 顶部与账户区块重复；解析字段不足 | 重组、去重、Karma 本地化、缺失隐藏、隐私说明迁移；贡献 tab 为 AJAX 不调用 | `1a47d29` | `community_pages_test` | 未验 | 已实现待验收 |
| CACHE-01 | 编辑后仍看旧正文 | P0 | 缓存命中即最新 | 先读后验 + TTL/水位/首页标记 | `d8cbac6` | `sync_test` | 未验 | 已实现待验收 |
| BUDGET-01 | 120 次限制需可关闭并单独设置页 | P1 | 固定预算、开关堆在设置首页 | 开关 + 独立高级设置子页 | `37169e9` / 待迁移 | `sync_test` | 未验 | 开发中 |
| NETDIAG-01 | 需要站点连通性与毫秒延迟诊断 | P1 | 无端点注册表/诊断页 | 端点注册表 + DNS/TCP/TLS/TTFB 真实探测 + 脱敏报告 | `1c391bc` | `network_diagnostics_test` | 未验 | 已实现待验收 |
| NAV-02 | 首页「更多」进入社区默认页 | P1 | 路由未携带分类 | 最新发现/最近创建/最近编辑/全站通告打开原站完整列表；原生完整列表待后续 | `1c391bc` | `home_feed_test` | 未验 | 已实现待验收 |
| EXIT-01 | 一级页返回无二次确认 | P1 | 未拦截根返回 | PopScope + 退出确认 + WebView 历史优先 + Predictive Back | `1a47d29` / `1c391bc` | `app_shell_test` / `back_navigation_test` | 未验 | 已实现待验收 |
| STATE-01 | 切页/旋转/主题变更丢状态或重复请求 | P1 | 部分页面未保持 | 验证 IndexedStack + PageStorage 状态保持；补回归测试 | `5eaefe2` | `state_retention_test` | 未验 | 已实现待验收 |
| FORUM-01 | 嵌套回复仍不完整/分页/父子关系 | P0 | 旧解析漏帖；本轮已递归 | 递归解析 + 连接线 + 锚点 | `64d620f` / `444422c` | 21 帖夹具 | 截图已见部分嵌套 | 已实现待验收 |
| FEED-01 | 社区动态图标全部相同 | P1 | 同一筛选共用图标 | 最近创建媒体图标、最近编辑编辑者头像、最新发现短语图标、论坛作者头像 | `1c391bc` | `home_feed_test` / 页面测试 | 未验 | 已实现待验收 |
| FEED-02 | 论坛 RSS 标题重复、无作者摘要 | P1 | 未按帖子 ID 去重/聚合 | ID 去重、同主题聚合、参与者和窗口条数、摘要 | `1c391bc` | `forum_feed_adapter_test` | 未验 | 已实现待验收 |
| BRAND-01 | 未替换原站 Logo | P1 | 未找到品牌书面许可 | 已定位 SVG；暂不打包 | — | — | 未替换 | 受外部条件阻塞 |
| BRAND-02 | 开发者署名 | P2 | 未统一 | 关于页、README 统一 BillWGong | `5eaefe2` | `settings_flow_test` | 未验 | 已实现待验收 |
| READER-01 | 长标题字重偏重、顶部操作区、脚注标题等 | P1 | 渲染层级与工具栏 | 标题降为 w500；顶栏滚动后显示完整标题；脚注标题已本地化 | `fe9e7a5` | 阅读测试 | 未验 | 已实现待验收（部分） |
| READER-02 | 阅读进度、返回顶部、正文内搜索、修订信息 | P1 | 未实现 | 新增阅读进度与返回顶部；正文内搜索与版本历史待后续 | `fe9e7a5` | 阅读测试 | 未验 | 已实现待验收（部分） |
| MEDIA-01 | 图库正方形裁剪、图片/视频体验 | P0 | 装饰性裁剪损失证据 | 图库改单列原比例并补说明；共享元素保留 | `fe9e7a5` | `article_media_test` | 未验 | 已实现待验收 |
| FONT-01 | 越南文字方块、全球文字覆盖 | P0 | 系统字体缺扩展拉丁 | Noto 拉丁/越南语子集 | `2968f33` | 字体测试 | 未验 | 已实现待验收 |
| SEARCH-02（原 SEARCH-01，P1 重编号） | 搜索建议、高亮、简繁/越南语归一化 | P1 | 仅基础搜索 | 标题命中高亮；建议与简繁归一化待后续；越南语去变音符已由 P0 SEARCH-01 补齐（ADR 0032） | `fe9e7a5` | `article_row_highlight_test`、`search_search01_test` | 未验 | 已实现待验收（部分） |
| SHARE-01 | 分享卡片、接收外部 Wikidot URL | P2 | 仅文本分享 | 分享/复制原文链接；`lmwiki://` 与原站 https 深链接回流；分享卡片待后续 | `fe9e7a5` | `deep_link_test` | 未验 | 已实现待验收（部分） |
| OFFLINE-01 | 收藏/自动缓存/主动离线/历史未区分 | P1 | 仅缓存回收 | 主动离线与分类管理待开发 | 待开发 | 待补 | 未验 | 待开发 |
| APK-01 | APK 体积 | P1 | Universal 含三 ABI | ARM64 独立包 23.03 MB | `ab1227e` | 构建 | 已安装 | 部分通过 |
| STORAGE-01 | 用户数据 100+ MB | P0 | 未定位（WebView/图片/HTTP 缓存） | 存储页按数据库/正文/草稿/设置/网页数据/临时/其他实测；可清理一天前临时文件 | `fe9e7a5` | `storage_usage_test` | 未验 | 已实现待验收（需真机确认占用） |
| MOTION-01 | 动效不连续、搜索闪切 | P1 | 无共享元素/统一转场 | MotionConfig 八项开关、分段指示器、收藏回弹、分类淡入、图片共享元素；搜索框/标题/头像 Hero 待后续 | `636e5c5` | `performance_settings_test` | 未验 | 已实现待验收（部分） |
| PERF-01 | 性能模式与自动分级 | P1 | 无性能配置 | 六档模式 + 设备能力 + 掉帧单向降档 + 自定义开关 | `636e5c5` | `motion_profile_test` | 未验 | 已实现待验收 |
| SETTINGS-01 | 设置首页堆技术说明 | P1 | 无分级 | 外观/阅读/性能/网页/网络/存储/通知/实验/高级/关于分组 | `fe9e7a5` | `settings_flow_test` | 未验 | 已实现待验收 |
| LANDSCAPE-01 | 实验性横屏 | P2 | 仅竖屏 | 默认竖屏；实验开关开启后宽屏侧栏、手机底部导航 | `71e9854` | `landscape_test` | 未验 | 已实现待验收 |
| ADMIN-01 | Phase 5.5 后台 | P1 | 未开始 | 本地开发 + 宝塔部署文档 | 待开发 | 待补 | 未验 | 待开发 |

## 3. Phase 5.4 真机复验热修复（2026-12-13）

| ID | 原始反馈摘要 | 优先级 | 根因/证据 | 修复 | 提交 | 自动化 | 真机 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| AUTH-07 | 冷启动一直显示“正在获取登录状态”，需再次点击登录才恢复 | P0 | 隐藏复验 WebView 挂在「我的」页面内，页面重建/列表滚动会中断；无持久化身份；验证超时 25 秒且状态无法区分缓存身份 | 根级会话协调器 + 12 秒超时；持久化上次确认的公开身份；冷启动先展示再静默复验；重新验证保留身份；网络失败不当作退出；从官方页面确认后全局同步并持久化 | `b999d51` | `session_restore_test` / `session_probe_test` / `official_session_test` | 未验 | 已实现待验收 |
| FORUM-02 | 讨论区只显示日期，没有时分 | P1 | `_shortTime` 只输出月-日；Unix 时间已正确转本地时区 | 统一 `formatForumTime`：今天/昨天/同年/跨年，包含时分；顶层与嵌套帖子共用 | `b999d51` | `time_labels_test` | 未验 | 已实现待验收 |
| FORUM-03 | 零评论讨论区显示“站点页面有变化” | P1 | 主题页存在 `forum-thread-box` 但没有 `post-container` 时，解析器把空帖子当结构变化抛错 | 空帖子返回空列表；界面显示“暂无讨论”与“发起讨论”；保留真实网络/权限/解析异常 | `b999d51` | `community_parser_test`（真实零评论词条与主题夹具） | 未验 | 已实现待验收 |
| PROFILE-06 | 需要 Karma 官方等级图标 | P2 | 原站图标由 `userkarma.php?...&onlyKarma=true` 动态生成；项目规则明确禁止请求该地址，且无静态等级图标可离线打包 | 统一 `KarmaBadge`：中性等级图标 + 官方等级中文名；用户主页与个人中心共用；原版动态图标受规则阻塞 | `b999d51` | `karma_badge_test` | 未验 | 已实现待验收（原版图标阻塞） |
| BRAND-03 | 完整替换桌面/应用内品牌图标 | P1 | 原站 SVG 已定位但无书面品牌许可；当前 Launcher 仍为 Flutter 模板图标，App 内仍为 ArchiveMark | 不打包未授权资源；保留非官方标识；已记录资源与替换清单，等待授权 | 待授权 | — | 未替换 | 受外部条件阻塞 |

## 4. 验收规则

- 只有负责人真机确认后才能把 `已实现待验收` 改为 `验收通过`。
- 验收失败必须保留原反馈、补充新证据并重新打开，不得删除历史。
- 受外部条件阻塞（Logo 授权、服务器信息、正式签名）必须写明所需动作。
- 每项修复至少关联一个自动化测试；没有测试的 UI 调整需附截图。

## 5. SEARCH-01 P0 搜索缺陷专项（2026-12-19）

| ID | 原始反馈摘要 | 优先级 | 根因/证据 | 修复 | 提交 | 自动化 | 真机 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SEARCH-01 | 社区反馈搜不到「鲤鱼Ace早期视频」，负责人在 Android 真机搜索「鲤鱼」复现零结果；QQ 群机器人可返回正式词条与 `deleted-info:` 归档记录 | P0 | 正式词条存在且标签含「血腥内容」→ 按内容政策为 restricted；旧搜索所有层强制 `tier='normal'` 过度拦截；slug 未参与匹配；越南语分词与 `remove_diacritics` 缺陷；索引过期无刷新入口；归档路径含冒号被索引排除 | 按 CONTENT_POLICY 3.2 允许受限词条仅以标题/标签命中（受限标记、无摘要、无正文层）；标题 LIKE 子串回退（转义+绑定）、去符号压紧、slug 匹配、多词分段 AND；Unicode 分词 + `unicode61 remove_diacritics 2`；schema v4 重建搜索索引；索引过期后台/主动刷新与零结果文案；归档走官方网页 | `b45c586` | 见下方验证 | 未验（`adb devices` 无设备） | 已实现待验收 |

### 5.1 排查证据（上游 / 本地 DB / FTS）

- **最新上游索引（2026-12-19 实测）**：`/all:all` HTTP 200（530,143 bytes）包含
  `/liyuace-zao-qi-shi-pin`，标题 `鲤鱼Ace早期视频（部分发现的游戏和生活系列视频；2015-2017年）`，
  style 标签 `cn 我的世界 血腥内容 视频 部分发现`；词条页 HTTP 200，`.page-tags`
  同样确认包含 `血腥内容`。按 `ContentPolicy.evaluate` → `restricted`（原因 `gore`）。
- **本地 1315 条真实索引复现**：用 `research/reports/01_index_entries.json` 建库后，
  目标行 `id=596`、`tier=restricted`、`state=active`；`search_title_source.title` 为
  `鲤 鱼 ace 早 期 视 频 部 分 发 现 的 游 戏 和 生 活 系 列 视 频 2015 2017 年`，
  `search_title MATCH '"鲤"'` 与 `'"鲤 鱼"'` 均返回 `rowid=596`。
  **词条已在 FTS 与候选集中，零结果是因为最终过滤强制 `tier='normal'` 被丢弃。**
- **Q 群机器人对照**：正式词条 `/liyuace-zao-qi-shi-pin`；归档记录
  `/deleted-info:liyuace-zao-qi-shi-pin` HTTP 200，页面标题以「【归档记录】」开头。
  `/all:all` 中 `deleted-info` 出现 0 次；sitemap 夹具中同时存在
  `/deleted-info:liyuace-zao-qi-shi-pin` 与 `/deleted:liyuace-zao-qi-shi-pin`，但两者均不在索引。
- **归档策略**：`ArticleIndexAdapter.isArticleSlug` 拒绝含冒号路径与 `deleted` 前缀；
  `SiteLink` 新增 `/deleted:`、`/deleted-info:` 特殊路径，交官方网页打开；不进入搜索、
  不缓存正文、不与正式词条合并。本轮不新增归档索引/归档列表（见 §5.6）。

### 5.2 根因与修复

| 编号 | 根因 | 修复 | 关键文件 |
| --- | --- | --- | --- |
| RC-1 | 目标标签含 `血腥内容` → restricted；`SearchService` 标题层与最终 hydration 全部强制 `tier='normal'`，比 `CONTENT_POLICY` 3.2 更严 | 标题/标签/slug 层允许受限命中；`SearchHit.restricted=true`、`snippet=null`；正文 FTS `JOIN article_index ... a.tier='normal'`；UI 显示「受限内容」徽标与「仅展示标题与标签」说明；点开仍为拦截页 | `packages/lmwiki_core/lib/src/search/search_service.dart`、`apps/lmwiki_app/lib/features/explore/explore_page.dart` |
| RC-2 | `liyuace` 只存在于 slug，旧搜索只查标题/标签/别名/正文 | 新增 L4b 当前 slug token 边界匹配（`-`→空格，`_` 字面保留），归入别名层（520） | `search_service.dart` |
| RC-3 | `segmentForFts` 只识别 `[A-Za-z0-9_]`，`Bẽ bàng` 被拆成 `b b ng`；`unicode61` 默认 `remove_diacritics 1` 无法折叠越南语二次变音符 | 分词支持全部 Unicode 字母/数字/组合变音符；`search_title`/`search_body` 改用 `unicode61 remove_diacritics 2`；schema v3→v4 自动重建搜索索引 | `search_index.dart`、`schema.dart`、`lmwiki_database.dart` |
| RC-4 | 索引超过 24 小时无后台全量刷新；搜索页无过期状态与主动刷新；零结果未区分「本地索引」与「全站不存在」 | `SearchResults` 增加 `indexIndexedAt`/`indexStale`；启动/回前台过期走全量 bootstrap；过期零结果后台刷新一次并自动重搜；零结果提供「更新词条目录」、过期结果提供「更新」；文案改为「本地索引中没有匹配的词条」 | `search_service.dart`、`core/sync_status.dart`、`app.dart`、`explore_page.dart` |
| RC-5 | 空格多词被拼成单一短语；`9 11` 无法命中 `9·11`/`911` | 空格分段按段 AND；L3b 压紧 `· - . 空格` 后子串匹配；L3 使用 `LIKE ? ESCAPE '\'` 并转义 `% _ \`、全部参数绑定 | `search_service.dart` |

排序保持：L1 精确 1000 > L2 前缀 800 > L3 子串 600 > L3b 590 > L5b trigram 550 >
L4b slug 520 > L4 别名 500 > L5 标题/标签 FTS 400 > L6 正文 100–299。

### 5.3 修复前后实际搜索结果对照（真实 1315 条索引）

| 查询 | 修复前 | 修复后 | 说明 |
| --- | --- | --- | --- |
| 鲤 | 0 条 | 1 条：`/liyuace-zao-qi-shi-pin`（titlePrefix） | broadQuery=true；restricted=true；snippet=null |
| 鲤鱼 | 0 条 | 1 条：`/liyuace-zao-qi-shi-pin`（titlePrefix） | 同上 |
| 鲤鱼Ace | 0 条 | 1 条：`/liyuace-zao-qi-shi-pin`（titlePrefix） | 同上 |
| Ace | 8 条（无目标） | 9 条：含 `/ace-lightning`（首位）与 `/liyuace-zao-qi-shi-pin`（titleSubstring） | 目标受限标记、无摘要 |
| 鲤鱼Ace早期视频 | 0 条 | 1 条：`/liyuace-zao-qi-shi-pin`（titlePrefix） | 首位即目标 |
| liyuace | 0 条 | 1 条：`/liyuace-zao-qi-shi-pin`（alias/slug） | slug 路径命中 |
| 多维爱眼体操 / 爱眼 / 配乐 / 眼 | 1 / 1 / 3 / 5 | 不变 | 短中文与单字召回保持 |
| KANG / kang / KAN / KANG虚拟机 | 1 / 1 / 2 / 1 | 不变 | 大小写、混排保持；KAN 首位 `/kang-xu-ni-ji` |
| phigros / GIF / CreepyEye | 1 / 2 / 1 | 不变 | 拉丁与 trigram 保持 |
| 9·11 / 911 / 9 11 | 4 / 4 / 4（漏 `/jiangguozhang911`、`/lol-superman`） | 6 / 6 / 6（均包含上述两条） | 去符号与压紧修复 |
| Bẽ bàng / be bang | 1 / 0 | 1 / 1 | 越南语去变音符修复 |
| Món ngon ngày xuân / mon ngon ngay xuan | 1 / 0 | 1 / 1 | 越南语二次变音符折叠 |
| Trò chuyện với chú chó trắng / 去变音符 | 1 / 0 | 1 / 1 | 越南语 FTS 与分词修复 |
| Amairo*Clock / amairo clock / AMAIRO | 1 / 1 / 1 | 不变 | 标点、空格、大小写保持 |
| 爱眼 配乐 | 0 条 | 1 条：`/duo-wei-ai-yan-ti-cao`（titleFts） | 多词分段 AND |
| Ａｃｅ（全角） | 8 条（无目标） | 9 条（含目标） | 全角归一不回归 |
| % / _ | 按字面 1 条（`/koushaoqu` / `/av24289253`） | 同左 | LIKE 转义；`l_yuace`、`liy%ace`、`liyuac_` 均 0 条 |

完整逐查询结果、FTS probe 与前后 JSON 对照见 `research/reports/11_search_audit.json`。

### 5.4 unicode61 / trigram 行为结论

- **unicode61**：应用层已做 CJK 单字切分（`鲤 鱼 ace …`），因此 CJK 单字、双字、中文连续串
  在 FTS 中可命中；但旧 `remove_diacritics 1` 对越南语二次变音符无效（`chuyện`/`trắng`/`với`
  不折叠），已改用 `remove_diacritics 2`。
- **trigram**：索引的是切分后标题，对中文原始串（如 `鲤鱼`）不匹配；对拉丁/全角大小写不敏感
  （`CreepyEye`、`Amairo*Clock` 可命中）。中文/混排子串由 L3 LIKE 回退保证，不单依赖 trigram。
- **短关键词**：L3 标题 LIKE 子串回退对所有长度生效，单字（`鲤`/`眼`）、双字（`鲤鱼`/`爱眼`/`配乐`）
  与中英混排（`KANG虚拟机`）均不依赖 trigram。

### 5.5 性能与旧库迁移验证

- **性能（真实 1315 条）**：快照构建 155 ms；28 个查询各 25 次，中位 1.305 ms、
  最大 2.564 ms，低于 `SEARCH_SPEC` 标题搜索 < 20 ms 目标；报告写入
  `packages/lmwiki_core/build/reports/search01_real_metrics.json`（本地生成，不入 Git）。
- **旧库迁移（schema v3 → v4）**：
  - 无表结构 DDL 变更；`migrate` 推进 `user_version`；`LmWikiDatabase.open` 对 `<4` 旧库
    在事务内清空并重建派生搜索表（`search_title`/`search_title_trigram`/`search_body`）。
  - `search_migration_test.dart` 覆盖：v1→v4 自动重建；模拟旧分词/旧 tokenizer 的 v3→v4
    升级后 `version=4`、收藏 2 条（含备注）、历史 1 条、正文缓存与原文完整保留，
    越南语 `tro chuyen voi chu cho trang` 与受限正式词条 `鲤鱼` 均可召回。
- **自动化**：`lmwiki_core` 207 通过 + 2 skipped（live），`dart analyze` 0 issue；
  `lmwiki_app` 213 通过 + 32 skipped，`flutter analyze` 0 issue。
  新增/更新测试：`search_search01_test.dart`（真实语料 1315 条 + 回归 + 抽样 + 性能）、
  `search_test.dart`（受限边界改为政策语义）、`search_migration_test.dart`、
  `database_test.dart`、`search_reading_test.dart`（受限搜索展示/拦截页、主动更新目录并重搜）、
  `site_link_test.dart`（归档路径）。

### 5.6 归档记录展示策略（研究结论）

- `/deleted-info:` 与 `/deleted:` 不在 `/all:all`，只在 sitemap 中存在；索引适配器拒绝
  含冒号路径与 `deleted` 前缀；因此不会进入本地 SQLite 搜索索引、候选集、正文缓存或收藏合并。
- 站内链接（含深链）点击 `/deleted:`、`/deleted-info:` 归为官方网页（`SiteLinkKind.official`），
  不按正式词条打开；这与 `CONTENT_POLICY`「归档页不作为正常词条」一致。
- 若未来需要「归档检索」：应独立命名空间/独立分区并明确标注「归档记录」，与正式词条
  分开排序、分开索引、不做正文缓存；需另立 ADR 与任务授权，本轮不实现。

### 5.7 构建与真机

- 正式发行版本号：`v0.1.1`（`versionName 0.1.1` / `versionCode 2004`，pubspec `0.1.1+4`）；
  内部 `Phase 5.5.1` 仅作为开发阶段编号，不作为正式发行版本号。
- ARM64 Release APK：`apps/lmwiki_app/build/releases/lmwiki-0.1.1-arm64.apk`，
  23,293,524 bytes，SHA-256 `4bc834904c0891c67b47cac20090242e815da79735f1a2fa29eaf6568f4ae148`；
  已发布到官网 `/downloads/lmwiki-0.1.1-arm64.apk`。
  上一版 `lmwiki-0.1.0-arm64.apk`（`646eb39d…4bdce7`，versionCode 2002）与内部构建
  `lmwiki-0.1.0-search01-arm64.apk`（`d7792921…edbef4e1`，versionCode 2003，未分发）保留。
- 保留用户数据：同包名 `community.lmwiki.lmwiki_app`、同签名；`adb install -r` 覆盖安装，
  versionCode 2002 → 2004；首次启动数据库 v3 → v4 自动迁移并重建派生搜索索引，
  收藏、历史、正文、设置保留。
- `adb devices` 当前无设备，未执行安装；真机人工验收由负责人完成。未进入 Phase 6。

## 6. 个人中心与设置体系重构（2026-12-20）

| ID | 原始反馈摘要 | 优先级 | 根因/证据 | 修复 | 提交 | 自动化 | 真机 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| PROFILE-UI-01 | 「我的」、设置、关于等页面像开发者控制台，产品化不足 | P0 | 原页面沿用 ListTile 堆叠、技术术语与过小灰色文字，信息层级弱 | C+ 产品级设置组件与全页面重构；开发者细节集中到高级设置/诊断；法律文本独立阅读页；关于页按真实 BPL 状态展示 | 未提交 | `settings_flow_test`、`legal_pages_test`、`licensing_assets_test`、`performance_settings_test`、`network_diagnostics_test`、`community_pages_test` | 未验收 | 已实现待验收 |
| LIC-01 | BPL 迁移被错误扩大为全仓第三方内容重新授权 | P0 | 原审计将 BPL 作为整仓通过条件 | 分范围授权：原创代码 BPL-1.0；Wiki/夹具 CC BY-SA 4.0；字体 OFL 1.1；第三方各自许可；截图/品牌独立；历史 GPL 保留；无组合软件冲突 | 未提交 | `licensing_assets_test` | 不适用（文档/授权） | 已实现待验收 |

> 上述两项均为 v0.2.1 工作区改动，**尚未发布**；真机视觉与安装覆盖验收由负责人完成后再发布。
