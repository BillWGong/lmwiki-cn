# LMWiki CN

失传媒体中文维基（Lost Media CN Wiki）的第三方开源跨平台移动客户端，Flutter 实现，目标平台 Android / iOS。

> **非官方项目**：本项目由社区独立开发，尚未获得站务的官方客户端身份或品牌授权。
> 所有词条内容版权归原作者，正文以 CC BY-SA 4.0 授权，详见 [内容策略](docs/CONTENT_POLICY.md)。

## 当前状态

**Phase 0：技术调研与可行性验证**（已完成，待评审）。

本仓库目前**没有客户端代码**。已有内容是研究脚本、真实样本、实验报告与架构文档，
用于确认数据获取、词条解析、中文搜索与合规边界是否可行。

- 研究报告：[docs/RESEARCH.md](docs/RESEARCH.md)
- 数据模型：[docs/DATA_MODEL.md](docs/DATA_MODEL.md)
- 内容策略：[docs/CONTENT_POLICY.md](docs/CONTENT_POLICY.md)
- 架构决策：[docs/adr/](docs/adr/)

## 关键结论

| 项 | 结果 |
| --- | --- |
| 数据源 | 匿名解析公开 HTML；XML-RPC 需要 API Key（401） |
| 词条量 | 1315 篇，`/all:all` 单请求可得全部标题与标签 |
| 增量同步 | sitemap `lastmod` 与页面编辑时间一致；近 7 天 32 篇变更 |
| 解析 | 9 篇样本平均覆盖率 100.38%，未支持元素 0 |
| 中文搜索 | FTS5 `unicode61` + 单字切分，500 万字索引 25.2MB，召回 14/15 |
| 架构 | 纯客户端 + 本地优先，暂不引入后端 |

## 目录结构

```
AGENTS.md                  项目背景、开发原则、工程约束
README.md                  本文件
docs/
  RESEARCH.md              Phase 0 研究报告
  DATA_MODEL.md            ArticleDocument / ContentBlock 定义
  CONTENT_POLICY.md        授权、内容分级、安全边界
  adr/
    0001-data-source.md    数据获取方案
    0002-content-model.md  内容模型
    0003-search.md         搜索方案
research/
  probes/                  可重复运行的研究脚本
  fixtures/                可追溯的正文样本 + manifest
  reports/                 实验输出（JSON / Markdown）
```

## 复现研究

环境：Python 3.9+，依赖 `beautifulsoup4`、`lxml`，可选 `jieba`。

```bash
python3 -m venv .venv
./.venv/bin/pip install beautifulsoup4 lxml jieba

# 依次运行（脚本自带缓存、限速与请求预算）
./.venv/bin/python research/probes/01_probe_site_structure.py
./.venv/bin/python research/probes/02_probe_articles.py
./.venv/bin/python research/probes/03_sync_signals.py
./.venv/bin/python research/probes/04_parse_poc.py
./.venv/bin/python research/probes/05_search_bench.py
./.venv/bin/python research/probes/05b_search_scale.py
./.venv/bin/python research/probes/06_policy.py
./.venv/bin/python research/probes/07_http_semantics.py
./.venv/bin/python research/probes/08_probe_forum_assets.py
```

说明：

- 首次运行会真实抓取，间隔 ≥1.2s，单脚本预算 ≤40 次请求；缓存落在 `research/.cache/`（已 gitignore）。
- 重复运行直接读缓存，不再请求上游。
- `04_parse_poc.py` 会重新生成 `research/fixtures/` 与 `research/reports/parsed*/`。
- 含 `成人内容` / `血腥内容` 的样本只输出结构统计，不落盘正文。

## 数据与授权

- 词条文本：CC BY-SA 4.0（`/system:cc`）。
- 词条内图片 / 音频：**未必**遵循该协议，客户端不做整站再分发。
- 视频：B 站外链，版权不归站点。
- `research/fixtures/` 中的样本保留来源 URL、版本号、抓取时间与 SHA-256，见 `research/fixtures/manifest.json`。

## 参与

Phase 0 结论仍在评审。请不要在此之前提交完整客户端实现；
如发现新的内容结构或数据源，请附上可重复运行的脚本与样本。
