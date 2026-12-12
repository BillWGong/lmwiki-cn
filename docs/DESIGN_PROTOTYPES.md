# Phase 5.1 设计原型

> 三套可运行的高保真方向，用于负责人在正式 UI 迁移前选择视觉方向。
> 入口：`prototypes/index.html`。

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
