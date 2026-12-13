# Phase 5.3 截图

## 目录

| 目录 | 用途 |
| --- | --- |
| `docs/screenshots/phase5_3/current/` | 本轮 Flutter 渲染截图（明暗主题、探索、社区、我的、设置） |
| `docs/screenshots/phase5_2/` | 上一轮 `before/current/compare`，保留对照，不覆盖 |
| `docs/screenshots/ux/` | Phase 4–5.1 历史截图，仅作历史参考 |

## 重新生成

```bash
cd apps/lmwiki_app
UX_SCREENSHOTS=1 flutter test test/screenshots/ux_screenshots_test.dart --update-goldens
```

需要 macOS 上的 Noto Sans CJK、宋体与内置拉丁/越南语子集；最终以 Android 真机为准。

## 夹具声明

截图中的词条、用户、统计、头像与示例图片均为测试夹具，只用于内部视觉审查，
不进入生产数据，不作为对外宣传截图。真实账号、头像与正文图片需在真机验收时截图。

## 本轮覆盖

- 首页明暗、统计栏压缩、最新发现档案卡、长标题；
- 探索页双列媒体网格、筛选结果；
- 社区动态、正在讨论（不显示累计主题数）、论坛；
- 我的（未验证会话）、设置（预算开关与网页打开方式）、诊断；
- 词条正文、目录、脚注、图片查看器、长图折叠、视频海报；
- 离线、加载、错误与受限状态。

未覆盖：真实登录后的账号卡片、真实通告页、真实嵌套主题页（需真机或联网夹具）。
