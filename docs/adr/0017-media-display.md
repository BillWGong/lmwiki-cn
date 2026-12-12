# ADR 0017：正文媒体展示与长图组件

- 状态：已接受
- 日期：2026-12-12
- 关联：`docs/CONTENT_POLICY.md` 1.2、`docs/RENDERER_SPEC.md` 4–6、
  `docs/ARCHITECTURE.md` 第 8 节、`docs/UAT_PHASE4.md` UX-001/UX-002

## 背景

Phase 4 人工验收发现：词条正文里的图片全部显示为「图片名称 + 图标」的占位框，
长图组件的展开说明作为孤立文字出现在正文中，站点提供的大图无法查看。

排查结论（可直接复现）：

1. **渲染器从未请求图片**。`ImageBlock` / `GalleryBlock` 都落到 `_MediaPlaceholder`，
   只显示 `alt`；仓库里没有任何 `Image.network` / `ImageProvider` 调用。
2. **传输层不允许附件域名**。`IoHttpTransport.allowedHosts` 只包含
   `lostmedia.wikidot.com` 等页面域名，图片所在的 `lostmedia.wdfiles.com`
   会被直接拒绝，因此即使调用也会失败。
3. **解析器没有补全图片地址**。`src` 原样保留，相对路径与协议相对地址没有按词条 URL 解析。
4. **长图只被当作提示文本**。`ImageGate(kind: 'long')` 的提示语被渲染成红色说明，
   没有折叠、展开与全屏查看。

`docs/CONTENT_POLICY.md` 1.2 当时的表述是「unknown 状态下只做外链，不做本地转存与再分发」。
实现把「不得再分发」误读成了「不得展示」，这是本次问题的根因。

## 决策

### 1. 区分「展示」与「再分发」

| 行为 | 判定 | 说明 |
| --- | --- | --- |
| 按需从原站加载并在正文显示 | 允许 | 等同浏览器打开原页面，不复制、不打包 |
| 引用原始来源地址 | 允许 | 保留 `src` / `fullSrc`，用户可核验 |
| 内存中的图片缓存 | 允许 | 仅本次运行有效，退出即释放 |
| 本地持久化 / 离线媒体 | **本期不做** | 附件授权未确认，需要单独授权与 ADR |
| 打包进 APK 或转存到自有服务 | 禁止 | 属于再分发 |
| 第三方 CDN 重新分发 | 禁止 | 不引入任何第三方图片代理 |

结论写入 `CONTENT_POLICY.md` 1.2：**展示不等于再分发**；在附件授权未逐项确认前，
客户端只做按需展示，不落盘、不预取、不打包。

### 2. 独立的媒体请求通道

图片请求不进入 `RequestScheduler` 的页面预算（该预算保护的是爬取行为，
不应因为读者滚动正文而被耗尽），但也不能是无上限通道。因此新增 `MediaLoader`：

- 只在用户滚动到图片、或主动展开长图/警告时才发起请求（不预取）；
- 并发 2、请求间隔 ≥80ms、单次会话上限 400、单张 ≤8MB；
- 只允许 HTTPS 与白名单主机：`lostmedia.wdfiles.com`（`/local--files/`、
  `/local--resized-images/`）与 `www.wikidot.com/avatar.php`；
- 只接受 `image/*` 响应；`http:` 一律升级为 `https:`；重定向逐跳校验；
- 相同地址合并请求；内存 LRU（24 张 / 16MB）；
- 受限词条不进入正文渲染，因此不会产生任何图片请求。

### 3. 长图按 DOM 结构解析

长图不靠匹配那段中文说明识别，而是按结构：

```
.scp-image-block.scp-image-block-long
  .image-block-long
    .image-block-long-text        → 标题（图片过长）
    .image-block-long-text-main   → 原始说明
    .collapsible-block
      .collapsible-block-folded .collapsible-block-link → 展开入口文字
      .collapsible-block-content img                    → 原图地址
  .scp-image-caption              → 图注
```

`ImageGate.kind` 由外层 class 决定（`long` / `warning`），内容警告再按站点提示文字细分为
`adult` / `gore` / `scary`。渲染时：

- 长图默认折叠，只显示「图片过长」+ 第一句说明 + 站点原有的展开文字；
- 展开后才请求图片，并保留图注与「收起长图」；
- 点击图片进入全屏查看器（双指缩放、拖动、双击缩放、多图切换）。

### 4. 正文图片地址解析

解析阶段用词条 URL 补全地址（相对路径、`//host/...`、`http:`），并在 `MediaPolicy`
中统一做白名单校验；无法确认的地址返回 null，渲染层显示「这张图片无法在应用内显示」，
不发起请求，也不伪造内容。

## 备选方案

| 方案 | 放弃原因 |
| --- | --- |
| 用 WebView 渲染整篇正文 | 破坏原生阅读、无法控制内容政策、引入脚本执行风险 |
| 图片走页面请求预算 | 一张词条十几张图会瞬间耗尽 120 次预算，读者无法继续阅读 |
| 引入第三方图片代理/CDN | 属于再分发，且把阅读行为暴露给第三方 |
| 本地持久化全部图片 | 附件授权未确认，且需要缓存淘汰与体积策略，超出本期范围 |
| 长图整块替换为「点击查看原文」 | 丢失站点语义，读者需要离开应用才能看图 |

## 影响

- `packages/lmwiki_core`：新增 `MediaPolicy`、`ImageGateKind`；解析器补全图片地址；
  长图按 DOM 结构判定。
- `apps/lmwiki_app`：新增 `MediaLoader`、`ArticleImage`、`ImageViewerPage`；
  渲染器支持真实图片、长图折叠与图库查看器。
- 文档：`CONTENT_POLICY.md`、`RENDERER_SPEC.md`、`ARCHITECTURE.md` 同步更新；
  `docs/UAT_PHASE4.md` 记录对应问题编号。

## 未决

- 附件逐项授权确认后，才评估「离线保存图片」；届时需要新的 ADR 与体积预算。
- 头像（`/avatar.php`）只在 Phase 5 用户资料页使用，正文不请求。
