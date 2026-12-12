# 渲染规格

> 依据：`docs/RESEARCH.md` 第 4 节、`research/reports/04_parse_poc.json`、`09_quality_metrics.json`
> 关联：`docs/DATA_MODEL.md`（ContentBlock）、`docs/DESIGN_SYSTEM.md`（视觉）、`docs/CONTENT_POLICY.md`（门禁）

## 1. 原则

1. 原生渲染，不使用 WebView 承载整篇词条（ADR 0002）。
2. 不执行任何上游 JavaScript；`<script>` 在解析阶段即被丢弃。
3. 剥离非正文：`.tags-tool` `.copy-box` `.pagestyle-container` `.comments-box` `.anchor` `.top-info` `.radius-div`。
4. 未支持元素必须可见地降级，不允许静默消失。
5. 渲染器只消费 `ArticleDocument`，不接触原始 HTML。

## 2. 解析质量指标（Phase 1 重新定义）

Phase 0 的「100.38% 字符覆盖率」只能说明字符没丢，不能说明内容正确，**已废弃为验收指标**，仅保留为调试信息。

新指标定义（`research/probes/09_quality_metrics.py`）：

| 指标 | 定义 | 目标 | 实测（7 篇公开样本） |
| --- | --- | --- | --- |
| 正文召回率 | 基准 3-gram 中被解析结果覆盖的比例 | ≥ 0.97 | 平均 0.9878，最低 0.9766 |
| 正文精确率 | 解析结果 3-gram 中能在基准找到的比例 | ≥ 0.96 | 最低 0.9630 |
| 重复内容率 | 解析结果内 8-gram 的重复比例 | ≤ 0.25 | 最高 0.2272 |
| 结构保真度 | 语义元素数量匹配率（表格/图片/画廊/折叠/Tab/嵌入/寻回履历） | = 1.00 | 1.00（7/7） |
| 脚注对应正确性 | 引用集合 == 定义集合 | 100% | 7/7 通过 |
| 链接完整性 | 站内链接在 sitemap 中可解析的比例 | ≥ 0.99 | 1.00（基准=sitemap） |
| 未支持组件 | `unsupported` 块数量 | 0（新增类型除外） | 0 |

指标说明：

- **重复内容率**用 8-gram 而非 3-gram：中文自然语言 3-gram 重复率天然在 30–50%，不能反映解析错误。
- **链接完整性**以 sitemap 为基准，而不是 1315 条词条索引：`/linkrot` 这类页面真实存在但不在索引中，用索引做基准会误判为死链。
- 指标由 Python 参考实现计算；Dart 解析器必须对齐同一套指标并纳入 CI。

### 2.1 Phase 2 增量修订（人工评审条件）

上表 Python 实测值只作为**参考基线**，不是验收上限，也不是正确性 Oracle：

- Python 输出可能包含错误（例如把站点注入节点算进正文、对未知元素静默降级），
  关键样本必须同时对照原始公开页面结构与人工核验结果。
- Dart 实现**不得低于**经复核的 Python 基线；正式发布目标提高为：

| 指标 | Python 基线（参考） | Dart 发布目标 |
| --- | --- | --- |
| 正文召回率 | 平均 0.9878 / 最低 0.9766 | ≥ 0.995 |
| 正文精确率 | 最低 0.9630 | ≥ 0.990 |
| 结构保真度 | 1.00 | = 1.00 |
| 脚注对应正确性 | 7/7 | 100%（双向集合相等） |
| 已支持链接保留正确率 | 1.00 | 100%（内部链接 href 与文本均一致） |
| 重复内容率（8-gram） | 最高 0.2272 | ≤ 0.25 |
| 未支持组件 | 0 | 仅允许显式降级，不允许静默丢弃 |

- 任何未知元素必须产出 `unsupported` 块（含元素名、类名、纯文本、HTML 摘要），
  不得静默丢弃；已知但暂未建模的组件按 `unsupported` 处理并计入指标。
- 若 Dart 指标低于目标，必须修复解析器或补充夹具，**不得**删除复杂样本、放宽统计口径或跳过断言。
- 指标比较基准统一由 Python 参考脚本生成（`research/reports/09_quality_metrics.json`），
  Dart 侧用同一夹具、同一算法复算；两者的差异必须能从实现差异解释。

## 3. 块映射

| ContentBlock | Flutter 组件 | 说明 |
| --- | --- | --- |
| `heading` (1–6) | `ArticleHeading` | h1→H2 视觉层级，最多 4 级可见；生成锚点 |
| `paragraph` | `ArticleParagraph` | 支持行内 marks |
| `list` | `ArticleBulletList` / `ArticleNumberedList` | 嵌套最多 3 层，超出缩进递减 |
| `table` | `ArticleTable` | 横向滚动；首行 sticky；列数 >6 时横向滚动 |
| `quote` | `ArticleQuote`（variant 决定样式） | `box`/`quote`/`lyrics`/`note`/`error` |
| `code` | `ArticleCode` | 等宽字体，横向滚动，可复制 |
| `image` | `ArticleImage` | 按需加载原站附件；长图/内容警告默认折叠；点击全屏；保留 float 语义 |
| `gallery` | `ArticleGallery` | 两列缩略图；点击进全屏查看器，可左右切换 |
| `collapsible` | `ArticleCollapsible` | 默认折叠，保留 label |
| `tabview` | `ArticleTabView` | 顶部 Tab，滑动切换 |
| `embed` | `MediaEmbed` | B 站官方播放器：海报 → 点击播放 → 全屏；其他仅安全外链（矩阵见 `docs/MEDIA_COMPATIBILITY.md`） |
| `foundRecord` | `ArticleFoundRecord` | 简历式表格，字段名可见 |
| `footnotes` | `ArticleFootnotes` | 文末编号列表 |
| `divider` | `Divider` | — |
| `unsupported` | `ArticleUnsupported` | 一行提示 + 可见文本，不输出 element/class |

### 3.1 行内

| InlineContent | 渲染 |
| --- | --- |
| `text` + `bold`/`italic`/`code`/`sup`/`sub` | 对应 TextStyle |
| `text` + `color`/`size` | 仅保留颜色与相对字号，限制在可读范围（不继承上游的极端字号） |
| `link` 站内 | 可点击，跳转 `pageId`/slug；不存在则显示为红链样式并提示 |
| `link` 外链 | 直接交给系统浏览器；仅 HTTPS 且非 `javascript:` 等可执行协议 |
| `user` | 用户名；有官方主页地址时可点击进入资料页，否则纯文本（Phase 5） |
| `footnoteRef` | 上标数字，点击打开脚注弹层；可再定位到文末 |
| `image` 行内 | 小图内联，最大高度 1.5 行 |

### 3.2 页面级社区信息（Phase 5）

| 来源 | 处理 |
| --- | --- |
| `.top-info .printuser` | 提取 `createdByRef` / `lastEditedByRef`：用户名、头像、官方主页；用于来源区署名 |
| 正文 `span.printuser` | `UserInline` 附带 `profileUrl` / `avatarUrl` / `userId`；无主页地址时不可点击 |
| `#discuss-button`（`#page-content` 之外） | 提取讨论串地址与讨论数，存入 `ArticleMetadata.discussionUrl/discussionCount`；客户端不自行拼接主题地址 |
| `Real name` / `Website` 等字段 | **不读取、不展示**（`USER_PROFILE_SPEC` 第 5 节） |

讨论入口只在词条页出现一次；点击后在应用内打开论坛主题（只读），回复走官方网页入口。

## 4. 目录（TOC）

- 由 `heading` 块生成，取 h2–h4，h1 作为文档标题。
- 右侧抽屉式，点击滚动定位。
- 阅读进度指示：当前章节高亮。
- 少于 3 个标题不显示 TOC。

## 5. 脚注

- 文末统一渲染，编号与正文一致。
- 点击正文引用 → 底部弹层直接显示脚注正文（不打断阅读，不需要先滚到文末）。
- 弹层内提供「在文末定位」：跳转后高亮该条脚注，并提供「返回引用」回到点击处。
- 同一脚注被多次引用时，以实际点击的那一处记录返回位置；弹层提示「正文中引用 N 处」。
- 引用与定义不匹配时（解析异常）：引用显示为普通上标数字，文末不渲染空列表，并记录 `parseWarnings`。

## 5.1 图片

- 地址在解析阶段按词条 URL 补全（相对路径、`//host`、`http:` 升级为 `https:`），
  并经 `MediaPolicy` 白名单校验；非白名单地址不请求。
- 正文图片按可用宽度等比显示，保留站点 `block-right` / `block-center` 的固定宽度语义；
  加载完成前使用静态占位，避免正文跳动。
- 长图（`.scp-image-block-long` / `.image-block-long`）默认折叠：显示标题、第一句说明与
  站点原有的展开文字；展开后再请求图片，可再次收起。
- 内容警告（`.image-block-warn`）默认折叠，展开后才请求图片。
- 点击图片进入全屏查看器：双指缩放、拖动、双击缩放、多图左右切换、顶部关闭与页码。
- 图库为两列等宽缩略图；只加载可见区域的图片，不做批量预取。

## 5.2 媒体嵌入

- 只有 `player.bilibili.com/player.html` 会在应用内播放；其余 iframe 一律只保留安全外链。
- 播放器地址在解析阶段规范化：协议相对 → HTTPS，补全 BV/av 与分 P，强制 `autoplay=0`。
- 默认显示 16:9 海报（标题 + 播放按钮 + 「在哔哩哔哩观看」），**用户点击后**才创建播放器。
- 全屏使用独立路由：沉浸式 + 横屏，退出后恢复系统界面，正文阅读位置不变。
- 加载失败：海报区域显示「视频暂时无法播放」+「重试」+「在浏览器打开」。
- 没有合法视频 ID 时不显示播放按钮；没有合法外链时不显示「打开」。
- 音频组件不内嵌，只提供外链。

## 6. 降级策略
| 场景 | 表现 |
| --- | --- |
| 未知块 | 一行提示「这部分内容暂时无法显示」+ 可见文本，不输出技术字段 |
| 未知嵌入 | 浅底卡片：标题 + 「此内容无法在应用内播放」+ 安全外链（仅地址有效时） |
| 视频加载失败 | 海报区域显示「视频暂时无法播放」+ 重试 + 在浏览器打开 |
| 视频缺少合法 ID | 不创建播放器，不显示假按钮；有原视频页时才给入口 |
| 图片加载失败 | 占位框 + 「图片没有加载出来」+ 重试 |
| 图片地址不在白名单 | 「这张图片无法在应用内显示」，不发起请求 |
| 表格过宽 | 横向滚动，首列固定 |
| 超长折叠内容 | 保留折叠，默认不展开 |
| 脚本/内联事件 | 直接丢弃，不提示（属于非正文） |
| 受限图片 | 词条不返回 blocks，因此不会渲染也不会请求图片 |

## 7. 内容门禁（渲染层）

渲染器接收 `ContentTier`：

- `normal`：正常渲染。
- `restricted`：**不接收 blocks**，只渲染拦截页（标签、原因、原文链接、解锁按钮）。
- `unknown`：按 `restricted` 处理。

拦截必须在数据层完成（`docs/CONTENT_POLICY.md` 第 3 节），渲染层只是最后一道。

## 8. 黄金测试

样本来自 `research/fixtures/articles/`（7 篇，已排除含警告标签的词条）：

| 词条 | 覆盖的结构 |
| --- | --- |
| `kang-xu-ni-ji` | 代码块、表格、画廊、寻回履历、多图 |
| `duo-wei-ai-yan-ti-cao` | 长段落、18 个脚注 |
| `thecreepyeye-gif` | 7 个 Tab、16 个 script（应全部丢弃）、14 图 |
| `sushesannanjingyatupian` | B 站嵌入、样式块 |
| `phigros` | 起草中短条目、列表 |
| `metro4` | 短篇、混合结构 |
| `samcookeachangeisgonnacome` | 视频嵌入、长文本 |

测试要求：

1. Dart 解析器输出与 `research/reports/parsed/*.json` 的结构差异必须为零（字段级比对，忽略顺序无关字段）。
2. 指标不得低于第 2 节的目标值。
3. 新增块类型必须先补样本，再加入映射表。

禁止：把 `成人内容` / `血腥内容` 词条作为普通测试夹具；如需测试门禁，只用标签元数据构造，不落盘正文。

## 9. 可访问性

- 图片必须有 `alt`（无则用图注，再无则用「图片」）。
- 表格有表头语义。
- 折叠块与 Tab 可被读屏操作，状态可朗读。
- 脚注跳转后焦点落到目标，返回后恢复到原引用。
- 正文最小字号 16sp，可随系统字号缩放至 200% 不截断。

## 10. 验收标准

| 编号 | 条件 |
| --- | --- |
| RE-1 | 7 篇黄金样本渲染无异常，结构保真度 = 1.00 |
| RE-2 | 三篇含 `<script>` 的样本中无任何脚本被执行（可用断点/日志断言） |
| RE-3 | 未支持块渲染为可见降级卡片，且带原文链接 |
| RE-4 | 脚注双向跳转正确，7/7 |
| RE-5 | TOC 与正文标题一致，滚动定位误差 < 8px |
| RE-6 | 受限词条不发起正文请求、不渲染 blocks |
| RE-7 | 表格在 360dp 宽度下可横向滚动且首行不丢失 |
| RE-8 | 200% 字号下无文本截断或重叠 |
