# ADR 0018：官方媒体播放器的受控 WebView 例外

- 状态：已接受
- 日期：2026-12-12
- 关联：`docs/CONTENT_POLICY.md` 第 7 节、`docs/RENDERER_SPEC.md` 3/6、
  `docs/ARCHITECTURE.md` 第 8 节、`docs/MEDIA_COMPATIBILITY.md`、`docs/UAT_PHASE4.md` UX-014

## 背景

第二轮人工验收反馈：哔哩哔哩视频只显示「哔哩哔哩视频 / 链接不可用 / 在浏览器打开」，
没有画面，也没有可用的入口。

根因（可复现）：

1. 上游 iframe 的 `src` 是协议相对地址
   `//player.bilibili.com/player.html?bvid=...&amp;p=1&amp;...`。
   解析器原样保留，渲染层用 `Uri.tryParse` 得到**没有 scheme、没有 host** 的地址，
   判定为「链接不可用」，既不播放也无法外链。
2. 渲染层从未实现播放器，只渲染了一张文字卡片。
3. 原视频页面地址（`https://www.bilibili.com/video/BV...`）没有被保存，即使想外链也没有目标。
4. CONTENT_POLICY 原先笼统地禁止 WebView，导致「官方播放器」和「整页网页阅读器」
   没有区分。

## 决策

### 1. WebView 的例外范围

**只允许**一个场景：在正文中播放平台官方提供的站外播放器（当前仅哔哩哔哩）。
其余一切仍然禁止：

| 场景 | 允许 |
| --- | --- |
| 词条正文阅读 | 否，必须使用 Flutter 原生渲染器 |
| 官方站外播放器（player.bilibili.com/player.html） | 是，用户点击后按需创建 |
| 未知 iframe / 第三方页面 | 否，只保留安全外链 |
| 站内页面、论坛、编辑、登录 | 否 |
| 执行 Wiki 正文中的脚本 | 否 |

### 2. 受控播放器的安全边界

- 只加载官方播放器：
  - `https://player.bilibili.com/player.html`；
  - `https://www.bilibili.com/blackboard/*`——官方播放器在**移动 UA** 下会
    自行跳转到 `blackboard/webplayer/mbplayer.html`（已实测 200），
    不允许该路径会导致应用内白屏。
- 导航逐跳校验；**非白名单导航只静默阻止，绝不在导航回调里打开系统浏览器**：
  播放器内部的自动跳转不是用户意图。外链只能由界面上的「在哔哩哔哩观看」触发。
- 不注入 JavaScript Bridge，不共享 Cookie / 账号 / Key；不读取浏览器存储。
- 关闭文件访问（`setAllowFileAccess(false)`）、禁止混合内容。
- `setMediaPlaybackRequiresUserGesture(true)`：必须用户点击才播放。
- 不解析视频直链、不下载媒体、不绕过平台的登录、地区或会员限制。
- 播放器 WebView 不进入 `RequestScheduler` 的页面预算，因为它加载的是平台播放器，
  不是本站正文；但只在用户点击后创建，同一页面不会同时创建多个。

### 3. 数据结构

`EmbedBlock` 增加：`mediaType`、`embedUrl`、`canonicalUrl`、`videoId`、`caption`、
`aspectRatio`、`availability`。原始 `src` 保留，便于与上游对照。

`availability` 是**解析期**结论，不做网络探测：

| 值 | 含义 |
| --- | --- |
| `available` | 识别为受支持的官方播放器，且视频 ID 合法 |
| `linkOnly` | 平台已知但缺少可嵌入 ID，只能外链 |
| `unsupported` | 未知嵌入，只保留规范化后的安全外链（若有） |

### 4. 播放体验

- 默认显示 16:9 海报，点击后才创建播放器并开始加载；
- 加载失败显示「视频暂时无法播放」+ 重试 + 在浏览器打开；
- 全屏使用独立路由：沉浸式 + 横屏，退出后恢复系统界面，正文阅读位置不变；
- 应用进入后台、离开词条页时暂停/释放播放器；
- 无法内嵌或没有有效地址时不显示假按钮。

## 备选方案

| 方案 | 放弃原因 |
| --- | --- |
| 用整页 WebView 阅读词条 | 破坏原生阅读、无法执行内容政策、安全面过大 |
| 解析 B 站视频直链用原生播放器 | 属于绕过平台播放限制，且需要鉴权与签名 |
| 只保留外链，不做播放 | 用户明确要求站内可看，且官方播放器本身支持站外嵌入 |
| 用第三方 WebView 插件 | 增加供应链风险，官方 `webview_flutter` 已够用 |

## 影响

- `packages/lmwiki_core`：新增 `EmbedPolicy`；`EmbedBlock` 扩展字段；解析器补全地址。
- `apps/lmwiki_app`：新增 `MediaEmbed` / `EmbedFullscreenPage`；引入
  `webview_flutter` 与 `webview_flutter_android`。
- 文档：ARCHITECTURE、CONTENT_POLICY、RENDERER_SPEC、MEDIA_COMPATIBILITY 同步更新。
- 黄金测试：Dart 新增字段与 Python 参考输出的差异登记为已知偏差（`dart_embed_*`）。

## 未决

- 其他视频平台（腾讯、优酷、YouTube 等）：本轮未在真实词条中发现，不实现假设性适配。
- B 站播放器自身的清晰度/会员限制由平台控制，客户端不做任何绕过。
- WebView 的 TalkBack 与全屏旋转行为需在 Android 真机复验。
