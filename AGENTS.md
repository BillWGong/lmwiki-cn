# AGENTS.md

本文件面向在本仓库中工作的 AI 代理与人类贡献者，记录项目背景、开发原则、工程约束与当前阶段。

## 1. 项目背景

LMWiki CN 是失传媒体中文维基（Lost Media CN Wiki）的第三方开源跨平台移动客户端，使用 Flutter，优先 Android 与 iOS。

- 现有 Wiki 是唯一权威数据源，本项目不重建 Wiki、不迁移社区。
- 本项目为独立社区项目，**尚未获得官方客户端身份或品牌授权**。任何界面文案、发布说明都不得暗示官方身份。
- 站点正文授权为 CC BY-SA 4.0（例外见 `docs/CONTENT_POLICY.md`），客户端必须保留署名、协议与原文入口。

上游站点：

| 域名 | 说明 |
| --- | --- |
| https://lostmedia.wikidot.com/ | Wikidot 主站，全部词条与讨论 |
| https://lostmediawiki.cn/ | 302 跳转到主站 |
| https://lostmedia.cn/ | 独立静态导航站，非主站数据源 |

## 2. 当前阶段

Phase 0：技术调研与可行性验证。产出位于 `docs/` 与 `research/`。

**Phase 1 尚未开始。** 在 `docs/RESEARCH.md` 的进入条件被逐条满足之前，不要开始完整客户端开发、不要提前搭建大量 UI。

## 3. 开发原则

1. **实验优先**：任何关于上游能力的结论必须有可重复运行的脚本与报告支撑。禁止用模拟数据掩盖真实接口问题。
2. **不伪造成功**：需要凭据或站务授权的项，标记为「待授权验证」，不得绕过访问控制。
3. **克制抓取**：默认 1 req/s，单次运行有请求预算，带缓存、超时与退避。禁止全站高频抓取。
4. **本地优先**：先做纯客户端方案；只有实验证明必要时才引入集中式服务。
5. **最小实现**：不做未被需求驱动的抽象层，不提前实现未来功能。
6. **不执行页面脚本**：Wiki 页面中的 `<script>`、内联事件、任意 iframe 一律不执行。

## 4. 工程约束

- 解析真实来源是 **渲染后的 HTML**，不是 wikitext。匿名访问无法取得原始源代码（见 `docs/RESEARCH.md` 第 3 节证据）。
- 站点在 `#page-content` 内注入了编辑工具（`.tags-tool`、`.copy-box`、`.pagestyle-container`、`.comments-box`），解析时必须剥离。
- 标签的唯一可信来源是页面 `.page-tags`；列表页可用 `style="/* ... */"` 注释作为快速索引，但不得作为最终依据。
- 中文搜索不得假定 FTS5 `unicode61` 可用：2 字关键词必须被验证覆盖（见 `docs/RESEARCH.md` 第 5 节）。
- 页面含 `成人内容` / `血腥内容` 标签时，默认屏蔽正文、预览、通知与离线包。
- 禁止硬编码 API Key、账号、密码或其他凭据；凭据只能来自环境变量。

## 5. 文档入口

| 文档 | 内容 |
| --- | --- |
| `README.md` | 项目定位、目录结构、如何复现研究 |
| `docs/RESEARCH.md` | Phase 0 全部实验结论、能力矩阵、风险 |
| `docs/DATA_MODEL.md` | `ArticleDocument` / `ContentBlock` 结构定义 |
| `docs/CONTENT_POLICY.md` | 授权、内容分级、安全边界 |
| `docs/adr/` | 架构决策记录（数据源、内容模型、搜索） |

## 6. 研究脚本

| 脚本 | 作用 |
| --- | --- |
| `research/probes/01_probe_site_structure.py` | robots / sitemap / 索引 / 标签 / 统计 / XML-RPC |
| `research/probes/02_probe_articles.py` | 样本词条的体积、元信息、结构普查 |
| `research/probes/03_sync_signals.py` | lastmod 对齐、变更分布、重命名、删除、RSS |
| `research/probes/04_parse_poc.py` | 解析 PoC + 覆盖率校验 + 生成夹具 |
| `research/probes/05_search_bench.py` | 真实语料的中文搜索召回对比 |
| `research/probes/05b_search_scale.py` | 500 万字规模的索引体积与延迟 |
| `research/probes/06_policy.py` | 授权矩阵、内容分级、待授权清单 |
| `research/probes/07_http_semantics.py` | 响应头、ETag 稳定性、404 |
| `research/probes/08_probe_forum_assets.py` | 讨论串嵌套、讨论入口、附件直链 |

## 7. 后续开发规则

- 新增上游请求前，先确认 `docs/RESEARCH.md` 能力矩阵中该项的状态。
- 新增内容块类型前，先在真实词条中找到实例，并加入 `research/fixtures/`。
- 修改解析器后必须运行 `research/probes/04_parse_poc.py`，覆盖率 ≥99%、未支持元素为 0 才算通过。
- 架构变更必须新增 ADR，写清依据、备选方案与取舍。
