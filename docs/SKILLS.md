# Phase 5.2：设计 Skills 安装与使用记录

> 记录日期：2026-12-13
> 目标：用专业设计 Skills 改变「多轮 Flutter UI 修改仍无显著提升」的开发方式。
> 安装位置：项目级 `.trae/skills/<name>/`（TRAE CN 当前版本的项目技能目录），不污染全局环境。
> 安全边界：安装前阅读 `SKILL.md` 与脚本；未向技能提供账号、凭据、Cookie、私有数据或工作区外文件。

## 1. 安装清单

| Skill | 来源 | 固定提交 | 版本 / 许可 | 本地路径 | 文件数 |
| --- | --- | --- | --- | --- | --- |
| Impeccable | `https://github.com/pbakaus/impeccable` | `d5d8b7526ed8818e8715ae446ed60dc3d949c900` | 4.13.8 / Apache-2.0 | `.trae/skills/impeccable/` | 含 `reference/`、`scripts/` |
| Flutter Custom Design System | `https://github.com/TheSimpleApp/flutter-app-skills` | `90502edc25ec2100ce54d12c8d8538d2928be414` | 1.0.0 / MIT | `.trae/skills/flutter-custom-design-system/` | `SKILL.md` + `references/pressable.md`、`tokens.md` |
| UI/UX Pro Max | `https://github.com/nextlevelbuilder/ui-ux-pro-max-skill` | `a1f412b4…` → `8509e350…`（2026-12-20 升级） | MIT | `.trae/skills/ui-ux-pro-max/` | 本地可搜索设计库（styles / palettes / typography / UX guidelines） |
| Mobile Design | `https://github.com/RubenGlez/mobile-design` | `fac8ab5…`（2026-12-20 安装） | MIT | `.trae/skills/mobile-design/` | 纯 Markdown 设计流程与移动端设计参考，无脚本 |
| Mobile App UX Auditor | `https://github.com/AjnasNB/mobile-app-ux-auditor-skill` | `514c75823a46f60e724a4be4ce21cac1d6408ea5` | MIT | `.trae/skills/mobile-app-ux-auditor/` | `SKILL.md` + `references/` + `scripts/mobile_ux_static_scan.py` |

安装方式：浅克隆四个仓库到 `/tmp/skills-review` 审查，再复制技能目录到项目 `.trae/skills/`；
未执行 `curl | bash` 一类远程脚本，未运行需要登录或上传数据的命令。
各技能目录已保留上游 `LICENSE`（Impeccable 另含 `NOTICE.md`），随项目私有仓库一同保存。

## 2. 实际读取的规则

### 2.1 Impeccable

读取：`SKILL.md`、`reference/critique.md`、`reference/critique-rubric.md`、
`reference/craft-floor.md`、`reference/craft.md`、`reference/polish.md`、
`reference/android.md`、`reference/adapt.native.md`、`reference/quieter.md`。

实际采用的规则：

- **Brief wins**：先确认产品是「数字档案馆」，不是 RSS、后台或官网套壳。
- **Refinement preserves**：精修保留既有信息架构与真实数据，不靠重做原型逃避实现。
- **Craft floor**：正文对比度、触控目标、真实加载/错误/空状态、完整标题；
  拒绝无意义装饰、重复标签与「一侧圆角竖条」式伪设计。
- **Critique rubric**：按认知负荷、Nielsen 十项、P0–P3 分级；
  先修用户任务失败（登录），再修审美问题。
- **Quieter / polish**：同一屏幕只保留一个视觉焦点；次要信息降级而不是堆叠字重。

未使用：Impeccable 的 live 浏览器模式、图像生成与下载 engine 的脚本（本项目不需要，
也避免额外网络与依赖）。

### 2.2 Flutter Custom Design System

读取：`SKILL.md`、`references/tokens.md`、`references/pressable.md`。

实际采用的规则：

- **先检测现有系统再发明**：保留 `AppColors` / `AppTypography` / `AppSpacing` /
  `AppRadius` / `AppMotion`，不引入第二套并行 token。
- **1:1 token 纪律**：新组件只消费现有 token；新增 `ArchiveMark` 与
  `AppPressable` 也走同一套颜色、间距与动效。
- **House Pressable**：用项目自己的按压反馈替代 Material Ink ripple；
  `AppPressable` 统一 90ms 轻微下沉/缩放、`NoSplash`、Semantics 与圆角。
- **拒绝默认 Material**：不使用默认 ChoiceChip / SegmentedButton 外观，
  继续使用项目分段控件、chip、细线与纸面底色。

### 2.3 UI/UX Pro Max

读取：`SKILL.md`，并用本地 `scripts/search.py` 检索移动端排版、信息架构与设计反模式；
检索结果为 “Editorial Grid / Magazine” 方向。

实际采用：排版层级、对比度、触控目标、状态完整性检查。

**明确拒绝**：其生成的 Rose/Blue 「Feature-Rich Showcase」整包设计系统。
它与失传媒体档案馆的纸面、墨色、朱砂强调色冲突，也会把产品带回通用 AI 模板。
本轮没有用该技能替换项目设计系统。

### 2.4 Mobile App UX Auditor

读取：`SKILL.md`、`references/mobile-ux-audit-reference.md`；
运行本地静态扫描 `scripts/mobile_ux_static_scan.py`（只读源码，不上传）。

扫描结果：136 个文件，P0 = 0，P1 = 71，P2 = 27。
其中大量 P1 是 Flutter `Icon(...)` 被误判为缺少语义标签；人工复核后只采纳有效项：

- 首页搜索入口缺少持久语义标签 → 加 `Semantics(button/textField, label)`；
- 正文图片与全屏查看器缺少图片语义 → 加 `semanticLabel`（alt / caption 优先）；
- 部分 `IconButton` 缺少 tooltip → 复核后保留已有 tooltip，未为装饰图标滥加语义。

未采纳：把静态扫描的所有 P1 当作真实缺陷、或为通过扫描而添加无意义标签。

## 3. 对具体设计决策的影响

| 决策 | 来源 | 说明 |
| --- | --- | --- |
| 登录按钮改为官方登录直链 | Impeccable「先修用户任务」 | `/account/settings` 不是登录页；真实表单在 `login__LoginPopupScreen` |
| 首页增加档案统计条 | Impeccable「档案感，不是工具感」 + UI/UX 信息架构 | 用真实 `1315 / 8 / 9` 建立档案馆尺度，不造假数据 |
| 「最新发现」收敛为 1 条焦点 + 「全部 5」 | Impeccable「一个焦点」/ 去重 | 删除重复的「共 N 条发现」与第二条发现，减少首屏噪声 |
| 最近创建行加媒体类型圆标 | Flutter Skill「house components」+ Impeccable 层级 | 音频/游戏/影像有可识别形状，列表不再只是文字 |
| 徽标从圆点改为类型图标 | Impeccable craft floor + 设计系统「文字+图标+颜色」 | 状态与媒体类型不再长得一样 |
| 社区增加「正在讨论」面板 | Impeccable「社区感来自真实关系」 | 真实论坛板块、真实用户、真实时间；离线/失败自动隐藏 |
| 动态日期改为右对齐时间列 | UI/UX Pro Max 可扫读性 + Impeccable 层级 | 标题、人物、时间三列稳定，不再把日期塞进元信息长句 |
| 首页错误态改为完整面板 + 随机档案 | Impeccable 真实状态 / Mobile Auditor | 不再是一行错误字 + 大片空白；保留可用出口 |
| 新组件 `AppPressable` / `ArchiveMark` | Flutter Skill `pressable.md` / tokens | 统一触感与品牌识别，不引入第二套设计系统 |
| 未采用 UI/UX Pro Max 的整包配色 | 产品 brief 优先 | 避免通用 AI 高级感模板，保留纸面/墨色/朱砂 |

## 4. 使用方式与限制

- 所有技能均在项目级目录，可用 `git` 追溯；不修改全局 TRAE 配置。
- Impeccable 的评审对象是**实际 Flutter 渲染截图**（`docs/screenshots/ux/`），
  不是抽象评分；第二轮 critique 见 `docs/UX_AUDIT.md` 第 10 节。
- UI/UX Pro Max 只作设计顾问，不直接生成或替换项目设计系统。
- Mobile App UX Auditor 的静态扫描只作 triage；最终以真实任务走查与真机为准。
- 四个技能均不读取账号、Cookie、API Key 或应用数据库；未向任何技能上传工作区内容。

## 5. Phase 5.3 使用记录（2026-12-13）

| 技能 | 使用方式 | 实际影响 |
| --- | --- | --- |
| Impeccable | 对首页/探索/社区/我的截图做 critique：密度、层级、标签噪音 | 压缩统计栏；媒体类型改双列网格；动态只保留官方语义标签；社区脉搏去掉累计计数 |
| Flutter Custom Design System | 复用既有 tokens 与 `AppPressable`/`AppRadius`；新增组件不引入 Material Demo 风格 | 媒体网格与账号卡片沿用项目字体、间距、边框与按压反馈 |
| UI/UX Pro Max | 参考紧凑网格与移动端扫读节奏 | 网格 3.1 宽高比、48px 行高、图标+名称+数量 |
| Mobile App UX Auditor | 走查「登录→回编辑页→返回」「打开通告」「阅读嵌套回复」任务 | 登录成功返回入口、通告原生页、回复层级与锚点 |

未重新制作 A/B/C 原型，未推翻 Phase 5.2 设计体系；本轮只做针对性修正。

## 6. Phase 5.7 使用记录（2026-12-20，个人中心 / 设置 / 关于重构）

### 6.1 安装与安全审查

- **Mobile Design**（`RubenGlez/mobile-design`，固定 `fac8ab4`，MIT）：
  按其 README 的通用 Skills 结构安装；仓库仅含 `SKILL.md`、`references/*.md`、`README.md`、
  `LICENSE`，**不含任何可执行脚本、网络请求或安装钩子**。复制到 `.trae/skills/mobile-design/`。
- **UI/UX Pro Max**（`nextlevelbuilder/ui-ux-pro-max-skill`，从 `a1f412b` 升级到 `8509e35`，MIT）：
  按仓库 `.claude/skills/ui-ux-pro-max/` 的通用 Skills 结构同步 `SKILL.md`、`scripts/`、
  `references/`、`data/` 与 `LICENSE`。复核全部 Python 脚本：仅本地 CSV/JSON 检索、
  文案生成与临时预览文件清理；无 `subprocess`、`eval`/`exec`、网络请求、登录或删除用户文件逻辑；
  `urllib.parse` 只做字符串解析，不发起请求。
- 未执行任何 `curl | bash`、`npx` 或需要联网/登录的安装命令；技能不接触账号、凭据、数据库与截图原图。

### 6.2 实际读取并执行的流程

读取 Mobile Design：`SKILL.md`、`craft-floor.md`、`design-process.md`、`screen-patterns.md`、
`navigation.md`、`visual-system.md`、`typography-color.md`、`platform-android.md` 等；
按 `SKILL.md` 的 Design mode / Redesign 流程确定「Mobile Design 主导、UI/UX Pro Max 辅助」：

- **Design Read**：面向中文失传媒体读者的个人阅读档案与账号中心，Android 优先，
  视觉命题是「安静、编辑化的档案纸面」，不是开发者控制台或通用 AI 设置模板。
- **IA 重构**：`我的` 负责账号、阅读档案（收藏 / 历史 / 离线 / 草稿）、外观、阅读、
  隐私与统计、检查更新、帮助与反馈、关于与授权；`设置` 只保留系统级行为
  （性能与动效、通知与订阅、网页浏览、网络与同步、存储与缓存、高级设置），两页不再重复堆叠。
- **视觉系统**：沿用 C+ Tokens；取消逐组卡片与每行圆角图标底块，改为纸面开放分组 + 细线分隔；
  阅读档案用宋体大号计数与细线形成唯一视觉焦点；图标只保留 19px 语义线形图标；
  正文说明提升到 13.5–15px，避免大量细小灰字。
- **关于页**：顶部品牌 / 版本 / 非官方定位；声明的「非官方声明 / 内容来源」改为纸面版权页式
  colophon；应用入口与授权法律入口分两组，法律全文仍在独立阅读页。
- **子页**：外观用真实明暗小样替代无意义预览卡；阅读增加按当前字体/字号/行距实时渲染的预览；
  隐私合并状态与开关、明确列出上报内容；存储用大号占用数字与开放明细替代卡片堆叠；
  更新页去掉装饰卡块，保留真实版本与安全说明。
- **UI/UX Pro Max 辅助**：用 `search.py` 检索 `ux/style/stack` 关键词；采纳
  “E-ink Paper” 的安静纸面、高对比、无渐变方向与移动端扫读规则；
  **不采纳**其整包配色或通用模板，继续使用项目自有 C+ 设计系统。

### 6.3 产物与验收

- 新截图：`docs/screenshots/phase5_7/after/`（浅色 / 深色，覆盖我的、登录态、设置、关于、
  外观、阅读、隐私、通知、存储、性能、更新、诊断、网络、授权与法律页）。
- 对比基线：`docs/screenshots/phase5_6/after/`（上一轮被退回版本）。
- 本轮未构建 APK、未发布、未修改许可证；真机视觉验收由负责人完成。
