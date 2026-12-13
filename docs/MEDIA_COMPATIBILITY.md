# 媒体兼容性矩阵

> 依据：真实公开词条夹具（`packages/lmwiki_core/test/fixtures/articles/`）与本轮实现。
> 只记录**实际出现过**的组件；不臆测未发现的平台。
> 状态：`原生` 应用内完整展示 / `官方嵌入` 受控播放器 / `外链` 仅安全跳转 /
> `未验证` 有结构但未在真机验证 / `不支持` 明确不展示

## 1. 图片

| 组件 | 上游结构 | 状态 | 说明 |
| --- | --- | --- | --- |
| 普通图片 | `.scp-image-block img` | 原生 | 按需加载、保持比例、图注、全屏查看（ADR 0017） |
| 长图 | `.scp-image-block-long .image-block-long` | 原生 | 默认折叠，展开后显示原图，可收起，可全屏 |
| 内容警告图 | `.image-block-warn` | 原生 | 默认折叠，展开后才请求 |
| 图库 | `.gallery-box` / `.gallery-grid-box` | 原生 | 两列缩略图 + 多图查看器 |
| 行内小图 | `<img>` 在段落内 | 不支持 | 仅显示 alt 文本，避免撑破行高 |
| GIF 动图 | `img[src$=.gif]` | 原生 | Flutter `Image` 直接播放动画；受单张 8MB 限制 |
| 外部图床 | 非 `*.wdfiles.com` | 外链 | 不请求，正文显示「这张图片无法在应用内显示」 |

## 2. 视频

| 组件 | 上游结构 | 状态 | 说明 |
| --- | --- | --- | --- |
| 哔哩哔哩 | `iframe.iframe_video` → `//player.bilibili.com/player.html?bvid=` | 官方嵌入 | 海报 → 点击播放；强制 `autoplay=0`；逐跳导航校验；失败可重试。移动 UA 下官方播放器会跳转到 `www.bilibili.com/blackboard/webplayer/mbplayer.html`，该路径同样在允许范围内 |
| 哔哩哔哩（缺 ID / 非法 ID） | 同上但无合法 BV/av | 外链 | 只有存在合法原视频页时才显示入口 |
| 其他视频平台 | 任意其他 iframe | 外链 | 仅当地址可规范化为 HTTPS 时提供「打开」 |

## 3. 音频

| 组件 | 上游结构 | 状态 | 说明 |
| --- | --- | --- | --- |
| 站内音频组件 | `iframe` → `lostmedia.cn/component/audio/?url=` | 外链 | 不内嵌第三方页面；解析出音频地址后交给系统浏览器 |
| 直接音频文件链接 | `<a href="...mp3">` | 外链 | 沿用普通外链规则 |

## 4. 其他嵌入

| 组件 | 状态 | 说明 |
| --- | --- | --- |
| 未知 iframe | 外链 | 只保留规范化后的 HTTPS 地址，不自动加载 |
| `javascript:` / `data:` 地址 | 不支持 | 解析阶段直接丢弃 |
| 受限词条内的媒体 | 不支持 | 数据层不返回 blocks，因此不会渲染也不会请求 |

## 5. 请求与授权边界

- 图片：按可见区域加载，并发 2、间隔 80ms、会话 400、单张 8MB、仅内存缓存。
- 播放器：只在用户点击后创建；同一页面不会同时创建多个；应用后台时暂停。
- 不请求视频直链，不下载媒体文件，不做第三方 CDN 代理。
- 所有媒体展示都受内容分级约束：受限词条不产生任何媒体请求。

## 6. 待验证

- 哔哩哔哩播放器在 Android WebView 中的实际清晰度、全屏旋转与 TalkBack 表现。
- GIF 动图在长文中的内存占用。
- 音频组件地址在当前站点是否仍全部有效（本轮只做结构解析，未逐条请求）。

## 7. 已知环境限制

- 开发机所在网络对 `lostmedia.wdfiles.com` 的 80/443 连接会被直接重置，
  主站 `lostmedia.wikidot.com` 正常（200）。因此本机无法验证真实图片加载；
  真机若在同一网络，图片会全部失败，与客户端代码无关。
- 图片失败的判断依据：诊断页「图片加载」中「已请求 > 0 且失败 > 0」= 网络/CDN；
  「已请求 = 0」= 懒加载或页面问题。
- 可选的真实验证：`LM_MEDIA_NETWORK=1 flutter test test/integration/media_network_test.dart`，
  只请求 1 张附件，需在能访问 CDN 的网络运行。

## 8. Phase 5.2 统一排查结果（2026-12-13）

### 8.1 头像

- 官方地址：`https://www.wikidot.com/avatar.php?userid=<id>`；
  `size=small` 返回 302 → `https://d2qhngyckgiutd.cloudfront.net/<hash>_small`（16×16 PNG），
  不带 `size` 返回 100×100；`medium/large` 为 403。
- 旧实现只允许 `www.wikidot.com` 的图片地址，重定向到 Wikidot 官方 CDN 时被
  `MediaPolicy` 拒绝，导致所有真实头像降级为首字母。本轮新增
  **仅限** `avatar.php` → `d2qhngyckgiutd.cloudfront.net` 的 HTTPS 重定向白名单
  （`MediaPolicy.isAllowedRedirect`），其他跨域仍拒绝。
- 若用户头像上游指向 Facebook 等第三方（实测 `userid=1` 会 302 到
  `graph.facebook.com`），客户端按策略拒绝并显示首字母；这不属于加载失败。
- 证据：`avatar.php?userid=8108397&size=small` → 302 → CloudFront 200 `image/png`，
  16×16；`userid=10249778` → `default_avatar_small`。

### 8.2 正文图片

- 正文图片仍是 `https://lostmedia.wdfiles.com/local--files/*` 与
  `/local--resized-images/*`；主站 `/local--files/*` 会 302 回 `wdfiles.com`。
- 当前开发网络对 `lostmedia.wdfiles.com` 的 TLS/HTTP 均被重置
  （`curl (35) Recv failure`，0.3s 内失败），因此真实正文图片在本机不可验证；
  与客户端白名单、解析 URL、Content-Type 无关。
- 本轮没有放开任意域名、没有提高媒体预算、没有关闭 TLS 校验。
- 失败分类与降级：`MediaLoader` 把 `HandshakeException` / `SocketException` 归为
  「图片所在域名在当前网络无法连接，可尝试切换网络」；超时单独提示；其他错误给通用提示。
  可重试错误同时提供「重试」与「在浏览器打开」，不把真实图片永久替换成占位。
- 头像与正文图片共用 `MediaLoader` 的并发/会话/单张大小限制，但头像只走官方地址，
  不写数据库、不落盘。

### 8.3 回归

- `packages/lmwiki_core/test/unit/media_policy_test.dart`：
  官方头像 CDN 跳转允许；其他跨域（含 Facebook）拒绝。
- `apps/lmwiki_app/test/unit/media_loader_test.dart`：重定向逐跳校验、错误分类。
- `apps/lmwiki_app/test/widget/article_media_test.dart`：失败提示、重试、浏览器入口。
- `apps/lmwiki_app/test/unit/official_web_test.dart`：登录 URL、路径与 `originSiteId`。

## 9. Phase 5.2 第二轮：诊断口径（2026-12-13）

诊断页把两条链路分开，避免把头像与正文图片混为一谈：

| 指标 | 含义 |
| --- | --- |
| 正文图片 / 头像 请求 | 已发出的请求数（不含缓存命中） |
| 请求失败 | 网络、超时、HTTP 状态、内容类型、大小限制等失败 |
| 重定向 | 实际跟随的 3xx 次数（含 `avatar.php` → CloudFront） |
| 网络失败 | `SocketException` / `HandshakeException` / 连接重置 |
| 加载超时 | 连接、请求或读取超时 |
| 策略拒绝 | `MediaPolicy` 拒绝的地址或跨域跳转（未发出请求） |
| 解码失败 | `Image.memory` 解码失败（格式/损坏/设备解码器） |

注意：

- 开发机对 `lostmedia.wdfiles.com` 的 TLS 重置是**本机网络现象**，
  不能直接推断 Android 真机也会失败；真机需在负责人网络下单独验证。
- 诊断信息不包含 URL、用户名、账号、Cookie 或令牌，也不上传。
- 截图测试中的示例位图与首字母头像只用于内部视觉审查，不代表真实媒体可用性，
  不得作为对外宣传截图。

## 10. Phase 5.3：媒体回归与诊断分工

- 保留头像 CDN 兼容（`avatar.php` → `d2qhngyckgiutd.cloudfront.net`），
  不放开任意域名，不关闭 TLS 校验。
- 诊断页继续分开统计：头像/正文图片的请求与失败、重定向、网络失败、
  加载超时、策略拒绝、解码失败、内存缓存。
- 图片与头像请求有独立并发与数量上限，不计入核心请求预算；
  官方网页加载也不计入核心预算，但会消耗流量。
- 开发环境出现的 TLS 重置不作为 Android 真机故障结论；
  真机失败需按上述分类定位，并由负责人手动验收。
- 本轮未新增图片域名或嵌入组件；B 站播放器策略不变。
