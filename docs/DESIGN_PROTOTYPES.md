# Phase 5.1 设计原型

> 三套可运行的高保真方向，用于负责人在正式 UI 迁移前选择视觉方向。
> 入口：`prototypes/index.html`。
> 评审结论：以 Direction C 为基础深化，**Direction C+ 已于 2026-12-12 批准为正式设计基线**，
> 并在 P5.1-07 完成正式 Flutter 展示层迁移（ADR 0022）。原型入口保留为设计参考。
> 2026-12-12 真机退回后按 C+ 完成设计还原修订，同尺寸并排对照见
> `docs/screenshots/phase5_1_ui/fidelity_01_home.png` … `fidelity_08_me.png`。

## 1. 预览方式

直接双击打开：

- `prototypes/direction-a.html`
- `prototypes/direction-b.html`
- `prototypes/direction-c.html`

也可用任意静态服务器：

```bash
cd prototypes
python3 -m http.server 8080
# 打开 http://localhost:8080/direction-a.html
```

查询参数：

| 参数 | 值 | 说明 |
| --- | --- | --- |
| `screen` | `home` `explore` `article` `forum` `thread` `profile` `me` | 直接打开指定屏幕 |
| `theme` | `light` `dark` | 明暗主题 |
| `state` | `normal` `loading` `error` `empty` | 加载/错误/空态 |
| `chrome=0` | — | 隐藏原型工具条，用于截图 |

示例：`direction-b.html?screen=article&theme=dark&chrome=0`

## 2. 三套方向

### Direction A · Editorial Archive

现代数字档案馆与编辑式阅读。

- 纸张底色、衬线标题、编号索引、细线分隔。
- 首页以「最新发现」为头条，媒体位采用档案标签而非假图片。
- 词条标题完整、字重克制；正文首段有编辑式引导。
- 论坛与用户页沿用同一套衬线/细线语言。
- 适合强调「档案、阅读、历史记录」。

### Direction B · Community-first

现代社区客户端。

- 柔和圆角卡片、蓝色/紫色渐变焦点、头像与作者优先。
- 首页是发现信息流；论坛和主题是卡片化讨论。
- 词条页作者卡、操作 pill、正文卡片；社区操作更显眼。
- 适合强调「人、讨论、参与」。

### Direction C · Modern Web / Hybrid

具有现代 Web 产品质感的移动端界面。

- 高对比、紧凑信息密度、等宽元信息、细线分隔。
- 首页是编辑式仪表盘；论坛是密集列表；悬浮 dock 导航。
- 词条页标题紧凑但不截断，操作使用小型 pill。
- 适合强调「效率、搜索、快速浏览」。

三套方向在布局、信息结构与视觉语言上有实质区别，不是只换颜色。

## 3. 覆盖屏幕

每套包含：

1. 首页
2. 探索与搜索
3. 词条详情（完整长标题）
4. 论坛板块
5. 论坛主题
6. 用户主页
7. 我的与账号入口

同时覆盖：浅色、深色、长标题、无图片词条、加载骨架、错误态。原型中的「媒体档案」是明确标注的占位，不伪造历史图片；头像使用官方 `avatar.php` 真实地址。

## 4. 截图索引

目录：`docs/screenshots/phase5_1/`

- `{a,b,c}_{home,explore,article,forum,thread,profile,me}_light.png`
- `{a,b,c}_{home,explore,article,forum,thread,profile,me}_dark.png`
- `{a,b,c}_{article,forum}_{loading,error}.png`

共 54 张，由本机 Chrome headless 实际渲染生成，不是设计稿或手绘示意图。

重新生成示例：

```bash
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --headless=new --disable-gpu --hide-scrollbars \
  --window-size=500,844 --virtual-time-budget=5000 \
  --screenshot=/tmp/home.png \
  "file:///绝对路径/prototypes/direction-a.html?screen=home&theme=light&chrome=0"
# Chrome headless 最小视口约 500px；截图后居中裁到 390×844
sips -c 844 390 /tmp/home.png --out docs/screenshots/phase5_1/a_home_light.png
```

## 5. 边界

- 原型只用于设计比较，不连接正式数据库、不发起 Wiki 写入、不包含真实登录态。
- 原站附件 CDN 在当前开发网络不可达；原型没有用无关库存图伪造封面，而是使用明确标注的媒体占位。
- 原型中的作者、标题、论坛主题来自公开页面夹具；没有伪造点赞、关注、贡献统计。
- 负责人选择方向后，正式实现仍走 Flutter 自定义设计体系（见 `UI_TECH_EVALUATION.md`）。

## 6. Direction C+（当前评审）

入口：`prototypes/cplus/index.html`。单一深化方向，不再维护三套平行方案。
交互预览尺寸 412×915，支持明暗主题、页面导航、返回、搜索、筛选、目录、收藏与状态切换。

### 6.1 信息架构

- 底部五个一级入口：首页、探索、社区（动态 / 论坛）、收藏、我的。
- 词条、主题、用户、板块、设置与官方网页为二级页面，隐藏主导航。
- 社区内用「动态 / 论坛」分段保留原有动态功能，不以论坛取代动态。

### 6.2 覆盖屏幕

首页、探索、搜索结果、词条详情、动态、论坛板块、论坛主题、板块主题列表、
用户主页、我的、收藏、官方协作入口、设置，共 13 个可导航屏幕。

### 6.3 数据来源

- 词条标题、创建者、最近编辑者、时间、修订号、正文、表格与脚注：
  `packages/lmwiki_core/test/fixtures/python_parsed/*.json`。
- 论坛板块统计、20 个公开主题与主题帖子：
  `research/fixtures/community/forum_*.html`。
- 用户资料：`research/fixtures/community/user_info.html` 对应夹具中的用户名、官方头像与
  Wikidot 注册时间；公开主题回复来自板块页夹具。Real name / Website 等字段一律不读取。
- 词条标题完整保留，不拆分、不改写；列表也不做截断省略。
- 未加载原站图片（CDN 当前不可达），采用纯文本排版，不伪造封面。
- 不展示无法可靠获取的用户贡献、关注数或点赞数；官方登录始终显示为「未登录」。

### 6.4 截图索引

目录：`docs/screenshots/phase5_1/cplus/`，共 39 张，均为 412×915 原始分辨率：

- 13 个屏幕 × 浅色 / 深色：`cplus_{home,explore,search,article,activity,forum,category,thread,profile,favorites,me,official,settings}_{light,dark}.png`
- 10 个状态：`cplus_home_loading.png`、`cplus_home_error.png`、`cplus_explore_loading.png`、
  `cplus_search_empty.png`、`cplus_article_loading.png`、`cplus_article_error.png`、
  `cplus_community_loading.png`、`cplus_thread_loading.png`、`cplus_thread_error.png`、
  `cplus_profile_loading.png`。
- 收藏页在本地没有收藏数据，`cplus_favorites_light/dark.png` 本身即为空态。
- 3 张补充滚动视图：`cplus_home_lower_light.png`（通告、随机探索、统计）、
  `cplus_forum_recent_light.png`（最近主题）、`cplus_article_table_light.png`（版本状态表）。

重新生成示例：

```bash
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --headless=new --disable-gpu --hide-scrollbars \
  --window-size=500,915 --virtual-time-budget=5000 \
  --screenshot=/tmp/cplus_home.png \
  "file:///绝对路径/prototypes/cplus/index.html?screen=home&theme=light&chrome=0"
sips -c 915 412 /tmp/cplus_home.png --out docs/screenshots/phase5_1/cplus/cplus_home_light.png
```

### 6.5 边界

- 仅用于设计评审，不修改正式客户端基线，不启动 P5.1-07，不进入 Phase 6。
- 原型不发起 Wiki 请求、不写入、不读取 Cookie，也不模拟已登录状态。
- 官方网页入口只表达能力与安全边界；真实登录、会话恢复与编辑仍待 Android 真机验证。
