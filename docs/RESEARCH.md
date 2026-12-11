# Phase 0 研究报告

> 阶段：技术调研与可行性验证（不含客户端实现）
> 取证时间：2026-12-11（UTC）
> 全部数字来自 `research/probes/` 下的脚本与 `research/reports/` 下的报告，可重复运行。

## 0. 结论速览

| 问题 | 结论 | 证据 |
| --- | --- | --- |
| 能否合规获取公开词条 | 能。匿名读取渲染后的 HTML 即可 | `reports/01_site_structure.json`、`reports/02_articles.json` |
| 全站词条量 | 1315 篇，`/all:all` 单次请求即可拿到全部标题、slug、标签 | `01_index_entries.json` |
| 是否需要 API Key | XML-RPC 全部方法都返回 401，需要站务分配 | `01_site_structure.json` → `xmlrpc_anonymous` |
| 增量同步是否可行 | 可行。sitemap `lastmod` 与页面最后编辑时间分钟级一致；近 7 天变更 32 篇 | `03_sync_signals.json` |
| 词条能否结构化解析 | 能。9 篇样本平均文本覆盖率 100.38%，字符召回 ≥ 99.3% | `04_parse_poc.json` |
| 中文搜索 | SQLite 内置分词均不完整；`unicode61` 单字切分召回 14/15，500 万字索引 25.2MB | `05_search_bench.json`、`05b_search_scale.json` |
| 内容分级 | 站点服务端不分级，带警告标签的词条匿名也能读全文，客户端必须自行拦截 | `06_policy.json` |
| 推荐架构 | 纯客户端 + 本地优先；暂不引入后端 | `docs/adr/0001-data-source.md` |

## 1. 上游站点及平台结构

### 1.1 三个域名的实际角色

| 域名 | 实测行为 | 角色 |
| --- | --- | --- |
| `lostmedia.wikidot.com` | 200，Wikidot 站点 | **唯一数据源** |
| `lostmediawiki.cn` | 302 → `lostmedia.wikidot.com` | 别名，无需单独适配 |
| `lostmedia.cn` | 200，独立静态导航页（Tailwind CDN，无数据接口） | 导航站，不是数据源 |

`lostmedia.cn` 同时托管了站内编辑辅助组件（`/component/copy`、`/component/audio`），
它们只出现在**编辑工具区**，不属于词条正文。客户端的正文解析不需要请求它们。

### 1.2 页面骨架

所有页面共用同一套 Wikidot 结构：

```
body#html-body
└─ #container-wrap-wrap
   └─ #container
      ├─ #header          站点头部（自定义主题）
      ├─ #content-wrap
      │  ├─ #side-bar     侧栏（自定义模块）
      │  └─ #main-content
      │     ├─ #page-title
      │     ├─ #page-content     ← 正文 + 站点注入工具
      │     ├─ .page-tags        ← 标签（权威来源）
      │     ├─ #page-info        ← 页面版本 / 最后编辑时间
      │     └─ #page-options-container
      └─ #footer / #license-area
```

**关键陷阱**：站点把编辑工具注入到了 `#page-content` 内部，直接取 `#page-content` 会把它们当成正文。

| 注入节点 | 内容 | HTML 长度（字符，KANG 词条实测） |
| --- | --- | --- |
| `.pagestyle-container` | 暗色模式、宽页面等主题控件 | ≈3.4k |
| `.tags-tool` | 标签编辑面板（89 个按钮） | ≈28k |
| `.copy-box` | 快捷语法复制（多个 iframe） | ≈6.6k |
| `.comments-box` | 评论模块占位 | ≈0.3k |
| `.anchor` | 目录 | ≈1.2k |
| `.top-info` | 创建/编辑信息 | ≈1.5k |
| `.radius-div` | 状态 / 类型横幅 | ≈0.7k |

此外正文里还有 `<script>`（TheCreepyEye 词条 16 个）、内联 `onclick`、B 站 iframe。
这些一律不执行，解析时剥离或降级（见第 4 节）。

### 1.3 命名空间

`/system:recent-changes` 的分类下拉框暴露了全部 25 个命名空间：
`_default, admin, all, apply-a, apply-m, component, deleted, deleted-info, forum,
found-list, fragment, guide, hidden, info, list, moretheme, nav, notice, search,
setting, statistics, system, tags, template, zzxcw`。

与客户端相关的只有三个：

- `_default`：词条正文（1315 篇）
- `deleted` / `deleted-info`：归档词条（sitemap 中分别 597 / 119 条），**仍可匿名访问**，页面顶部有归档横幅
- `component` / `template` / `nav`：站点自用组件，不进入客户端

### 1.4 索引与分页

| 入口 | 实测 | 说明 |
| --- | --- | --- |
| `/all:all` | 1315 条，526KB（原始）/ 8–42s | **全站词条索引**，含标题、slug、标签注释 |
| `/most-recently-created` | 20 条/页，`/p/2` 可翻页，共 66 页 | 按创建时间倒序 |
| `/system:page-tags/tag/<tag>` | 单页返回全部（如「丢失」278 条） | 按标签筛选，无分页 |
| `/system:page-tags` | 89 个标签（非管理标签） | 标签云 |
| `/sitemap.xml` | 3686 条 URL，2476 条带 `lastmod` | 变更水位 |
| `/system:recent-changes` | 仅 20 条；翻页是 JS + CSRF token | 不能匿名深翻 |
| `/feed/forum/posts.xml` | 60 条 | 社区动态 |
| `/statistics:all` | 词条总数 1315，按年月统计 | 历史总览 |

### 1.5 讨论与社区动态

- 每个词条若有讨论，`#page-options-bottom` 会出现「讨论 (N)」链接（KANG 词条为 8）。
- 讨论串 `/forum/t-<id>/<slug>` 的正文是 `.post-container` 嵌套树：

  ```
  .forum-thread-box > .thread-container > div > .post-container
    > .post > .long > .head   （作者、时间 time_<unix>、折叠按钮）
    > .post > .long > .content（正文 HTML）
    > .post-container          （子回复，递归嵌套）
  ```

  实测 8 帖、最大嵌套 3 层，作者与 Unix 时间可完整解析（`08_forum_assets.json`）。
- 论坛 RSS `/feed/forum/posts.xml` 返回 60 条最新帖子，含作者、时间、正文 HTML，可用于社区动态。
- 附件直链（`lostmedia.wdfiles.com/local--files/...`）匿名可访问，返回正确 MIME；
  但授权不统一，客户端只做外链，不转存。

### 1.6 标签体系（站点自定义，不是英文 LMW 的规则）
`/guide:tags` 把标签分成四类：

1. **必加标签**
   - 状态（LM 过程）：`丢失` `部分发现` `发现` `存在性待定` `不存在`
   - 状态（LW 过程，仅音频/图像）：`来源不明` `部分确定` `来源确定`
   - 类型：`音频` `动画` `电影` `剧集` `视频` `漫画` `图像` `游戏` `应用` `文本` `其他`
2. **警告标签**：`成人内容` `血腥内容`
3. **特性标签**：地区（`cn` `jp` `us` `uk` …）、IP（`vocaloid` `任天堂` `东方project` …）、内容性质（`历史性` `hoax` `creepypasta` `广告` …）
4. **页面标记**：`起草中` `需更新` `待改进` `来源缺失` `待处理` `编辑保护`

实测分布（`/all:all` 全量统计）：

| 标签 | 数量 | 标签 | 数量 |
| --- | --- | --- | --- |
| `cn` | 682 | `发现` | 185 |
| `部分发现` | 486 | `视频` | 144 |
| `音频` | 390 | `游戏` | 125 |
| `丢失` | 278 | `来源确定` | 120 |
| `jp` | 259 | `成人内容` | **77** |
| `剧集` | 203 | `血腥内容` | **58** |

任一页面的标签有两个来源，实测 9/9 样本完全一致：

- `.page-tags` 列表（权威）
- 状态条 `style="/* cn 发现 应用 */"` 注释（列表页也有，用于快速索引）

## 2. 实际验证的数据源

| 数据源 | 方式 | 是否需要凭据 | 实测结果 |
| --- | --- | --- | --- |
| 全站词条索引 | `GET /all:all` | 否 | 1315 条，含 slug/标题/标签 |
| sitemap | `GET /sitemap.xml` | 否 | 3686 URL，2476 带 lastmod |
| 词条页面 | `GET /<slug>` | 否 | 200，正文 + 标签 + 版本号 |
| 标签筛选 | `GET /system:page-tags/tag/<tag>` | 否 | 单页全量 |
| 标签云 | `GET /system:page-tags` | 否 | 89 个标签 |
| 最近变更 | `GET /system:recent-changes` | 否（仅首页 20 条） | 含修订号、变更类型、Unix 时间戳 |
| 最近创建 | `GET /most-recently-created[/p/N]` | 否 | 20 条/页 |
| 统计 | `GET /statistics:all` | 否 | 总数与年月分布 |
| 讨论串 | `GET /forum/t-<id>/<slug>` | 否 | 帖子、作者、时间、嵌套回复 |
| 论坛 RSS | `GET /feed/forum/posts.xml` | 否 | 60 条最新帖子 |
| 归档词条 | `GET /deleted:<slug>` | 否 | 200，带归档横幅 |
| XML-RPC | `POST /xml-rpc-api.php` | **是** | 401，需要 API Key |
| 修订历史 | `/page/history`、`?action=history` | 是（会话 token） | 均回落到当前页面 |
| 原始 wikitext | 页面源代码按钮 | 是（会话 token） | 匿名不可得 |
| 附件目录 | 附件按钮（JS 模块） | 是（CSRF token） | 匿名不可得；但正文中的附件 URL 可解析 |

## 3. 数据能力矩阵

### 3.1 已实际验证

| 能力 | 证据 | 备注 |
| --- | --- | --- |
| 公开词条清单 | `/all:all` = 1315，与 `/statistics:all` 总数一致 | 单请求 |
| 标题 / slug / URL | `01_index_entries.json` 1315 条无缺失 | — |
| 标签 | `.page-tags`；与状态条注释 9/9 一致 | — |
| 创建时间 / 创建者 | `.top-info` → `2026-11-29 04:07 由 BillWGong 创建` | 精确到分钟 |
| 更新时间 / 编辑者 | `#page-info` + `.top-info` | 精确到分钟 |
| 修订号 | `#page-info` → `页面版本: 29` | 单调递增 |
| 完整正文 | 9 篇样本 HTML 全部可读 | 平均正文 21.1KB / gzip 5.9KB |
| 图片 / 画廊 | `.scp-image-block`、`.gallery-item` | 附件托管在 `lostmedia.wdfiles.com` |
| 视频 / 音频嵌入 | B 站 iframe、`lostmedia.cn/component/audio` | 组件定义已验证，音频实际用例未采样到 |
| 脚注 | `.footnoteref` + `.footnotes-footer` | 含双向锚点 |
| 寻回履历（结构化） | `.forum-group` 表格 | 持有人/数据简介/存储位置/寻回时间/备注 |
| 页面删除 / 归档 | `deleted:` 200 + 归档横幅 | 旧 slug 返回 404 |
| 页面重命名 | 旧 slug 404，最近变更出现 `R` 标记与「A 至 B」文案 | 无 301 |
| 增量变更水位 | sitemap lastmod 与 `#page-info` 分钟级一致（9/9） | — |
| 公开讨论 | `/forum/t-<id>/<slug>`：8 帖、3 层嵌套、作者与时间可解析 | `08_forum_assets.json` |
| 社区动态 | 论坛 RSS 60 条 | 含作者、时间、正文 HTML |
| 站点授权 | `/system:cc` 明确 CC BY-SA 4.0（仅正文） | 见第 6 节 |

### 3.2 文档支持但未实际验证

| 能力 | 说明 |
| --- | --- |
| XML-RPC `pages.get_one` / `pages.get_meta` | 官方文档列出的读方法，需 Key，未调用 |
| 附件清单接口 | Wikidot 有文件模块，但匿名无法枚举 |
| 更深的历史变更 | RecentChanges 支持按页/按类型筛选，但需 JS + token |
| 全文搜索接口 | 站点自身有 `/search:` 命名空间，未评估为客户端依赖 |

### 3.3 需要账号或站务授权

| 事项 | 现状 |
| --- | --- |
| Wikidot XML-RPC API Key | 401，需管理员分配 |
| 原始 wikitext | 需登录会话 |
| 完整修订历史 | 需登录会话 |
| 批量导出 / 镜像许可 | CC BY-SA 4.0 允许再分发，但仍应与站务沟通 |
| 附件逐项授权 | 站点声明「未必遵循 CC BY-SA 4.0」 |
| 讨论区内容的再分发 | 未在授权页说明 |

### 3.4 暂不支持（技术上不可依赖）

| 事项 | 证据 |
| --- | --- |
| HTTP 条件缓存 | `cache-control: no-store`；无 `Last-Modified`；ETag 三次采样互不相同，带回刚拿到的 ETag 仍返回 200（`07_http_semantics.json`） |
| 匿名深翻最近变更 | 翻页为 `WIKIDOT.modules.SiteChangesModule.listeners.updateList(2)`，无 token 不可用 |
| 匿名修订历史 | `/page/history`、`?action=history` 都返回当前页面 |
| 重命名重定向 | 旧 slug 直接 404 |

### 3.5 不应获取 / 不应展示

| 内容 | 处理 |
| --- | --- |
| `成人内容`（77 篇）、`血腥内容`（58 篇） | 默认不展示正文、不进推荐/通知/预览/离线包 |
| `deleted:` / `deleted-info:` | 不作为正常词条索引；已缓存词条变为归档时显示墓碑 |
| 登录后才可见的内容 | 本阶段不实现登录，也不尝试获取 |
| 用户隐私信息 | 只读取公开用户名，不抓取用户页、不聚合个人信息 |

## 4. 词条解析实验结果

### 4.1 样本

9 篇，覆盖不同媒体类型与结构（`02_articles.json`）：

| 词条 | 标签 | 版本 | 正文字符 | 结构特征 |
| --- | --- | --- | --- | --- |
| `/kang-xu-ni-ji` | cn 发现 应用 | 29 | 5438 | 代码块、表格×4、画廊、寻回履历 |
| `/duo-wei-ai-yan-ti-cao` | cn 来源不明 音频 | 4 | 3955 | 长段落、18 个脚注引用 |
| `/thecreepyeye-gif` | creepypasta 图像 来源不明 | 148 | 13505 | 7 个 Tab、16 个 script、14 张图 |
| `/jiangguozhang911` | us 丢失 血腥内容 视频 | 17 | 1890 | 引用框、受限图片（策略样本） |
| `/sushesannanjingyatupian` | cn 图像 来源确定 | 85 | 2728 | B 站 iframe×2、样式块 |
| `/phigros` | cn 游戏 起草中 部分发现 | 28 | 776 | 起草中短条目 |
| `/metro4` | 游戏 部分发现 | 54 | 1436 | 短篇对照 |
| `/samcookeachangeisgonnacome` | us 视频 起草中 部分发现 | 16 | 3626 | 视频嵌入 |
| `/fengdanzhiyin` | cn 动画 发现 成人内容 | 29 | 1178 | 受限图片（策略样本） |

含警告标签的两篇只保留结构统计，不落盘正文快照。

### 4.2 解析结果

| 指标 | 结果 |
| --- | --- |
| 平均文本覆盖率（多重集） | **100.38%**（>100% 来自图注/alt/表头的有意保留） |
| 字符召回 | 99.3% – 100% |
| 未支持元素 | **0** |
| 结构计数校验（B站/表格/折叠/Tab/寻回履历/图片） | 9/9 全部通过 |

残余缺失字符只有三类，均可解释：

- `折叠` / `展开` / `收回`：折叠控件的第二个标签，属于 UI 文案，不是正文
- `_`：画廊折叠器里的占位符
- 个别单字：`.top-info` 中重复的用户名，已修复

### 4.3 内容模型

`ArticleDocument` + `ContentBlock`（完整定义见 `docs/DATA_MODEL.md`）：

- 块：`heading / paragraph / list / table / quote / code / image / gallery /
  collapsible / tabview / embed / found_record / footnotes / divider / unsupported`
- 行内：`text(marks) / link / image / user / footnote_ref`
- 保留：正文顺序、章节层级、图注、脚注双向关系、原始链接、来源 URL、版本号
- 降级：无法原生渲染的合法内容记为 `unsupported`，保留文本与 HTML 片段，**不静默丢弃**

### 4.4 必须处理的站点自定义组件

| 组件 | DOM 特征 | 处理 |
| --- | --- | --- |
| 图片框 | `.scp-image-block` + `.scp-image-caption` | `image` + caption + float |
| 受限图片 | `.scp-image-block-warn` > `.image-block-warn` | `image.gate{kind:adult/gore/scary}`，默认只显示提示 |
| 长图折叠 | `.scp-image-block-gallery` > `.image-block-long` | `image.gate{kind:long}` |
| 画廊 | `.gallery-grid-box`、`.gallery-box`、`.gallery-item` | `gallery` |
| 折叠块 | `.collapsible-block` | `collapsible` |
| Tab | `.yui-navset` > `.yui-nav` + `.yui-content` | `tabview` |
| 方框 / 样式块 / 歌词 | `div.方框块` / `.样式块` / `.歌词` | `quote{variant}` |
| 代码块 | `div.code` | `code` |
| 寻回履历 | `.forum-group` 表格 | `found_record`（结构化行） |
| B 站视频 | `iframe[src*="player.bilibili.com"]` | `embed{provider:bilibili,bvid,page,t}` |
| 音频 | `iframe[src*="lostmedia.cn/component/audio"]` | `embed{provider:audio,url}` |
| 用户提及 | `span.printuser` | `user{name}` |

### 4.5 安全处理

| 风险 | 处理 |
| --- | --- |
| `<script>` | 丢弃，不执行（TheCreepyEye 单页 16 个） |
| 内联 `onclick` | 不绑定，只保留目标 URL |
| 任意 iframe | 仅识别 B 站播放器与站点音频组件；其他记为 `embed{provider:unknown}`，不加载 |
| 外部链接 | 保留 URL，打开前二次确认 |
| 附件下载 | 只展示，不自动下载 |

## 5. 搜索技术验证结果

### 5.1 真实语料召回（1315 条标题 + 7 篇正文，9.0 万字符）

| 方案 | 精确召回 | Top3 命中 | 索引大小 | 失败原因 |
| --- | --- | --- | --- | --- |
| `unicode61` | 8/15 | 7/15 | 668KB | 中文整段成一个 token，`虚拟机`、`爱眼` 全失败 |
| `trigram` | 11/15 | 9/15 | 1692KB | 少于 3 字的中文查询无结果（`爱眼`、`配乐`、`眼`、`游`） |
| `unicode61` + 单字切分 | **14/15** | **12/15** | 748KB | 仅英文中缀 `CreepyEye`（实际文本为 `TheCreepyEye`）失败 |
| `unicode61` + 双字切分 | 11/15 | 10/15 | 896KB | 单字查询失败；`部分发现` 出现 487 vs 486 的误召回 |
| `jieba` 分词 | 10/15 | — | 716KB | 未登录词与短词召回差，`部分发现` 489 vs 486 |

`LIKE '%q%'` 基线在全部 15 个查询上耗时中位数 8.1ms（真实语料）。

### 5.2 规模化（1315 篇 / 505 万字符，真实正文循环拼接）

> 语料规模是合成的，只用于容量与延迟评估；语义结论以 5.1 为准。

| 方案 | 索引大小 | 每字符 | 构建耗时 | 1 字查询 | 2 字查询 | 英文中缀 |
| --- | --- | --- | --- | --- | --- | --- |
| `trigram` | 37.9MB | 7.88B | 1.76s | ✗ | ✗ | ✓ |
| `unicode61` + 单字切分 | **25.2MB** | **5.25B** | 1.55s | ✓ | ✓ | ✗ |
| `unicode61` + 双字切分 | 32.0MB | 6.65B | 1.98s | ✗ | ✓ | ✗ |

单字切分方案查询延迟 0.04–0.71ms；`LIKE` 在 5M 字符上 8–36ms（桌面端）。

### 5.3 结论

没有一种内置分词能同时满足中文短词与英文子串。推荐组合：

1. **主索引**：`unicode61` + 单字切分（索引与查询都在客户端做空格插入），覆盖中文 1 字到长串。
2. **英文子串**：标题另建 `trigram` 索引（1315 条标题 ≈ 1MB），或对英文查询回退 `LIKE`。
3. **标签筛选**：普通 B-tree 表，`tags` 多对多，不依赖 FTS。
4. **不接受**：把 `trigram` 作为唯一索引（2 字中文查询会 0 结果）。

注意：单字切分是**应用层预处理**，不是自定义 SQLite 扩展，Flutter 端用 `sqlite3` 即可实现，
但必须在 Phase 1 用真机验证 SQLite 版本与 FTS5 可用性。

## 6. 内容授权与安全约束

### 6.1 授权矩阵（`/system:cc` 原文）

| 内容 | 授权 | 客户端义务 |
| --- | --- | --- |
| 词条正文 | CC BY-SA 4.0（无特别说明时） | 署名、协议链接、原文入口、衍生同协议 |
| 词条内图片 / 音频 | **未必**遵循 CC BY-SA 4.0 | 逐项判断；未确认前只做「查看原图」外链 |
| 视频 | B 站外链，版权不归本站 | 只能以播放器嵌入，不下载、不转存 |
| 站点 Logo / 侧栏图标 | ICONS8 授权，Logo 由站内用户制作 | 不用于本项目品牌 |
| 站点前端代码 | 原创部分 CC BY-SA 4.0；版式来自第三方 | 若复用需分别署名 |

页脚只写「本页内容采用授权方式参见授权指导」，协议细节在 `/system:cc`。

### 6.2 内容分级

- 标签：`成人内容` 77 篇、`血腥内容` 58 篇（占 5.9% / 4.4%）。
- 站点的「可见性影响」只是**不在未登录用户的主页最近创建中展示**。
- 实测：带 `成人内容` 的词条匿名访问返回 200、正文 5510 字，**没有任何服务端门禁**。
- 图片级还有 `.image-block-warn`（惊吓 / 血腥 / 成人）与 `.image-block-long`（长图）两种折叠。

因此客户端必须自己做：默认屏蔽 → 用户显式确认 → 才渲染；且屏蔽范围要覆盖推荐、通知、预览、离线包、搜索摘要。

### 6.3 安全边界

| 边界 | 规则 |
| --- | --- |
| 脚本 | 不执行任何来自页面的 JS；不启用 WebView JS |
| HTML | 只映射到白名单块；未知块降级为纯文本 + 标记 |
| 外链 | 二次确认，显示完整域名 |
| 附件 | 不自动下载；下载前显示来源与体积 |
| 登录 / 写操作 | 本阶段完全不实现 |
| 抓取 | 1 req/s、单次预算、缓存、退避；遵守 robots.txt（仅禁止双重分页路径） |

## 7. 推荐技术架构

### 7.1 方案比较

| 维度 | A. 纯客户端 Local-first | B. 客户端 + 集中式同步服务 |
| --- | --- | --- |
| 上游请求压力 | 每设备每日 2–35 次页面请求 | 服务端每日约 40 次，可集中缓存 |
| 数据可靠性 | 依赖单设备本地库 | 服务端可校验、可回滚 |
| 开发复杂度 | 低 | 高（服务、部署、鉴权、监控） |
| 部署成本 | 0 | 服务器 + 域名 + 运维 |
| 安全性 | 攻击面小 | 需处理服务端安全与内容分级下发 |
| 离线能力 | 原生 | 需额外设计 |
| 搜索性能 | 本地 FTS5，毫秒级 | 服务端搜索更强，但需联网 |
| 推送支持 | 无 | 可做 |
| 长期维护 | 低 | 中高 |
| 社区合作依赖 | 低 | 高（需站务认可服务端） |

### 7.2 结论

**采用 A：纯客户端 + 本地优先**，理由是有实测支撑的：

- 全站只有 1315 篇，正文 gzip 平均 5.9KB，全量正文约 **7.6MB**，完全可离线。
- 单次 `/all:all` 就能拿到全部标题与标签；sitemap 提供可靠的变更水位。
- 近 7 天变更 32 篇、近 30 天 99 篇，逐篇抓取的压力很小。- 没有 API Key，也没有站务授权，引入服务端只会放大合规风险。
- 搜索在本地 25MB 索引、毫秒级返回，不需要服务端。

**预留 B 的触发条件**（写进 ADR，不在 Phase 1 实现）：
需要跨设备同步、推送、或站务提供批量导出时，再评估集中式缓存。

### 7.3 同步设计（已验证的部分）

```
首次：
  GET /all:all            → 1315 条 (slug, title, tags)
  GET /sitemap.xml        → lastmod 水位
  GET /<slug> × N         → 正文（分批、可中断）

增量：
  GET /sitemap.xml        → 与本地 lastmod 比对，得到变更集合
  GET /<slug> × 变更数    → 更新正文
  GET /system:recent-changes → 仅用于补充重命名（R 标记）与删除
  GET /feed/forum/posts.xml  → 社区动态
```

限制与对策：

| 限制 | 对策 |
| --- | --- |
| RecentChanges 只能看 20 条 | 以 sitemap 为主，RecentChanges 只做补充 |
| 重命名无 301 | 从 `R` 标记的「A 至 B」文案建立映射；旧 slug 404 时标记失效 |
| 删除后旧 slug 404 | 404 + 本地存在 → 标记 `archived`，不删除用户收藏，只提示 |
| 无 HTTP 缓存 | 用 `revision` + `sitemap lastmod` + 正文哈希判定 |
| 归档页仍 200 | 检查 slug 前缀 `deleted:`；索引中不出现即视为归档 |

## 8. 风险及未解决问题

| 编号 | 风险 | 影响 | 状态 |
| --- | --- | --- | --- |
| R1 | 无 API Key，全部依赖 HTML 结构 | 站点改版会导致解析失效 | 需回归夹具 + 版本监控 |
| R2 | 站点未授权「官方客户端」身份 | 不能使用官方名义 | 待站务沟通 |
| R3 | 附件授权不统一 | 不能整站再分发图片/音频 | 需逐项授权或只做外链 |
| R4 | 成人/血腥内容服务端不拦截 | 合规风险 | 客户端强制拦截 |
| R5 | 单字切分索引 25MB + 正文 8MB | 低端机存储压力 | Phase 1 真机测量 |
| R6 | 英文中缀搜索需额外索引 | 召回不完整 | 标题 trigram 或 LIKE 回退 |
| R7 | 修订历史与 wikitext 不可匿名获取 | 无法做「版本对比」 | 暂不支持，列入待授权 |
| R8 | 站点时间使用 2026 年（疑似站点时区/系统时间） | 时间字段解释 | 以 sitemap UTC 为准 |
| R9 | 音频组件真实用例未采样到 | 渲染覆盖不全 | Phase 1 补样本 |
| R10 | 讨论区嵌套结构与分页未全量验证 | 社区功能受限 | 只做只读摘要 |

## 9. Phase 1 的进入条件

以下条件必须全部满足，才进入客户端开发：

1. **数据层**：用现有 probes 能稳定产出 1315 条索引 + 变更集合，重复运行结果一致。
2. **解析层**：`04_parse_poc.py` 在夹具上覆盖率 ≥ 99%、未支持元素 = 0；新增词条类型必须先加夹具。
3. **搜索层**：在真机上验证 FTS5 可用，且单字切分对 1/2/3 字中文、英文、混合查询的召回与 5.1 一致。
4. **合规**：`docs/CONTENT_POLICY.md` 的拦截规则落到数据层（不是 UI 层）。
5. **授权**：至少完成一次与站务的沟通，明确第三方客户端身份与附件使用边界；未获回复则明确记录并按最保守策略执行。
6. **容量**：真机测量全量同步耗时、存储占用、首屏解析耗时，给出可接受的上限。

## 10. 证据与来源

| 报告 | 内容 |
| --- | --- |
| `research/reports/01_site_structure.json` | robots、sitemap、索引、标签、统计、XML-RPC |
| `research/reports/01_index_entries.json` | 1315 条词条索引明细 |
| `research/reports/01_recent_changes.json` | 最近变更样本 |
| `research/reports/02_articles.json` | 9 篇样本的体积、元信息、结构普查 |
| `research/reports/03_sync_signals.json` | lastmod 对齐、变更分布、重命名、删除、RSS |
| `research/reports/04_parse_poc.json` | 解析覆盖率与结构校验 |
| `research/reports/parsed/` | 结构化解析结果（JSON） |
| `research/reports/parsed_md/` | 人工可读的解析结果 |
| `research/reports/05_search_bench.json` | 真实语料召回对比 |
| `research/reports/05b_search_scale.json` | 500 万字容量与延迟 |
| `research/reports/06_policy.json` | 授权矩阵、分级、待授权清单 |
| `research/reports/07_http_semantics.json` | 响应头、ETag 稳定性、404 |
| `research/reports/08_forum_assets.json` | 讨论串嵌套、讨论入口、附件直链 |
| `research/fixtures/` | 可追溯的正文夹具 + 来源清单 |

上游文档与页面（2026-12-11 读取）：

- `https://lostmedia.wikidot.com/guide:tags`
- `https://lostmedia.wikidot.com/guide:article`
- `https://lostmedia.wikidot.com/guide:syntax`
- `https://lostmedia.wikidot.com/guide:attach`
- `https://lostmedia.wikidot.com/guide:div`
- `https://lostmedia.wikidot.com/guide:file-found-record`
- `https://lostmedia.wikidot.com/system:cc`
- `https://lostmedia.wikidot.com/system:page-tags`
- `https://lostmedia.wikidot.com/statistics:all`
- `https://www.wikidot.com/doc:api`（文档，未登录不可调用）

## 11. Phase 1 增补实验

Phase 1 只做了两项零成本补充实验，未重新进行大规模抓取。

### 11.1 解析质量指标（`09_quality_metrics.py`，零网络）

Phase 0 的「字符多重集覆盖率 100.38%」不能证明内容正确，Phase 1 起废弃为验收指标，
改为七项可独立核对的指标。7 篇公开样本结果：

| 指标 | 目标 | 实测 |
| --- | --- | --- |
| 3-gram 召回率 | ≥0.97 | 平均 0.9878，最低 0.9766 |
| 3-gram 精确率 | ≥0.96 | 最低 0.9630 |
| 8-gram 重复率 | ≤0.25 | 最高 0.2272 |
| 结构保真度 | =1.00 | 1.00（7/7） |
| 脚注双向匹配 | 100% | 7/7 |
| 站内链接可解析率 | ≥0.99 | 1.00 |
| 未支持块 | 0 | 0 |

两个方法学修正：

- 重复率必须用 8-gram。中文自然语言的 3-gram 重复率本就在 30–50%，会把正常文本判成重复。
- 链接解析必须以 **sitemap** 为基准，而不是 1315 条词条索引。`/linkrot` 这类页面真实存在但不在索引中，
  用索引当基准会把可解析率误算成 0.60。

### 11.2 页面身份（`10_page_identity.py`，1 次请求）

- 9/9 样本页面暴露 `WIKIREQUEST.info.pageId`，`siteId` 均为 `4979479`。
- 归档页 `/deleted:yinyangshiyanshengyouxi` 同样暴露 `pageId=1470168828`。
- 因此 `pageId` 可作为跨重命名的稳定身份；`slug` 只作寻址。
- **未验证**：重命名后 `pageId` 是否真的不变（本次未触发重命名）。该结论标记为高可信假设，
  见 `docs/adr/0006-page-identity.md`。
