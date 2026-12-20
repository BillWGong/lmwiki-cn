# LMWiki CN 授权说明

> 生效版本：v0.2.1（2026-12-20）
> 本文件说明仓库与发行物中不同材料的授权范围，采用**分范围授权（Mixed Licensing）**。
> 完整许可证文本见 [LICENSE](LICENSE)（BPL-1.0）、[LICENSES/GPL-3.0.txt](LICENSES/GPL-3.0.txt)（历史 GPL 文本）与
> [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)（第三方组件）。

## 1. 结论

LMWiki CN 的**原创程序代码**由项目维护者 BillWGong 以
**BillW Public License 1.0**（SPDX：`LicenseRef-BillW-1.0`）分范围授权。
该授权仅覆盖项目有权重新授权的原创代码，不改变下列材料的原有授权：

- Wiki 词条正文、真实词条夹具及其受保护的衍生内容：继续遵循 **CC BY-SA 4.0**。
- 随包字体：继续遵循 **SIL OFL 1.1**。
- 第三方组件：继续遵循各自许可证（见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)）。
- 截图、图片、头像与品牌素材：独立管理权利，**不默认纳入 BPL**。
- 历史发行版本（v0.1.0、v0.1.1、v0.2.0）及对应提交仍按 **GPL-3.0** 提供，既有接收者的权利不受影响。

BPL-1.0 是 **Source-available（源码可用）许可证**，**不是 OSI 认可的开源许可证**。
本项目不将 BPL-1.0 称为开源许可证，也不以 BPL-1.0 覆盖第三方材料。

## 2. 分范围授权清单

| 范围 | 路径 | 授权 | 分发说明 |
| --- | --- | --- | --- |
| 客户端原创代码 | `apps/lmwiki_app/lib/**`、`packages/lmwiki_core/lib/**` | BPL-1.0 | 随 Android APK 与源码分发 |
| 客户端配置与原生扩展 | `apps/lmwiki_app/android/app/src/main/kotlin/**`、`AndroidManifest.xml`、`res/xml/**`、`build.gradle.kts` 等项目自有配置 | BPL-1.0 | 随 APK 与源码分发；Flutter/Gradle 模板脚手架除外（见第 4 节） |
| 数据引擎测试代码 | `packages/lmwiki_core/test/**`（`test/fixtures/**` 除外） | BPL-1.0 | 仅源码分发，不进入 APK |
| 服务端原创代码 | `services/lmwiki_server/app/**`、`tests/**` | BPL-1.0 | 独立服务进程；第三方依赖另计 |
| 管理端原创代码 | `apps/lmwiki_admin/src/**` 及项目配置 | BPL-1.0 | 独立部署；构建产物含 MIT 许可的第三方组件 |
| 官网原创代码 | `apps/lmwiki_web/{index.html,styles.css,main.js,robots.txt}` | BPL-1.0 | 静态站点；无第三方运行时库 |
| 研究脚本 | `research/probes/**` | BPL-1.0 | 开发工具，不进入 APK |
| 原型代码 | `prototypes/**`（`*/data.js`、`data.js` 除外） | BPL-1.0 | 设计资料，不进入 APK |
| 部署脚本与文档文字 | `deploy/**`、`docs/**/*.md`、`README.md`、`AGENTS.md`、`CHANGELOG.md` 等项目自有文字 | BPL-1.0 | 引用的第三方文字与图片除外 |
| Wiki 内容与真实夹具 | `packages/lmwiki_core/test/fixtures/**`、`research/fixtures/**`、`research/reports/**`、`prototypes/**/data.js`、`prototypes/data.js` | CC BY-SA 4.0 | 来源、修订号、抓取时间与 SHA-256 见 `research/fixtures/manifest.json`；测试夹具不进入 APK |
| 随包字体 | `apps/lmwiki_app/assets/fonts/**` | SIL OFL 1.1 | 保留 Google 版权声明与 `OFL.txt`；字体文件不是程序代码 |
| 第三方设计技能 | `.trae/skills/**` | 各自 MIT / Apache-2.0 | 开发工具资料，不进入 APK；保留各自 `LICENSE` |
| 第三方组件 | Flutter、Dart、Gradle、AndroidX、Dart 包、Python 包、Node 包等 | 各自许可证 | 见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) |
| 截图与图片 | `docs/screenshots/**`、`docs/readme/**`、`apps/lmwiki_web/{favicon.svg,og.png}`、`prototypes/**/*.{png,jpg,svg}` | 独立权利，不默认纳入 BPL | 截图可能包含 Wiki 内容或界面素材，保留原有权利；不逐张重新授权 |
| 品牌与站点标识 | 应用内 `ArchiveMark`、站点 Logo/名称 | 不授予商标或官方身份 | 未获得原站 Logo 书面许可，不打包原站 Logo；不暗示官方隶属关系 |

目录级补充声明见各目录的 `NOTICE.md`：
`apps/lmwiki_app/NOTICE.md`、`packages/lmwiki_core/NOTICE.md`、`research/NOTICE.md`、
`docs/NOTICE.md`、`prototypes/NOTICE.md`、`apps/lmwiki_web/NOTICE.md`、
`services/NOTICE.md`、`apps/lmwiki_admin/NOTICE.md`、`.trae/skills/NOTICE.md`。

## 3. 重新授权依据与边界

- 仓库历史提交的作者记录均为同一维护者身份；未发现他人提交、合并提交或 `Co-authored-by` 记录。
- 解析器移植链 `research/probes/04_parse_poc.py` → `packages/lmwiki_core/lib/src/parser/article_html_parser.dart` 由同一作者先后提交，未发现外部复制的受保护实现。
- 本次迁移复用既有只读审计证据（提交、路径台账、发行物证据与依赖清单），只对尚未确认的事项做增量核查，未重复全仓扫描。
- 上述依据是项目维护者的善意权属判断，不等同于对每一行代码的绝对原创性证明，也不替代独立法律意见。
- 未能确认权属的代码不重新授权；本次核查未在核心程序代码中发现此类文件。
  `macos/Runner/Configs/AppInfo.xcconfig` 原先的 `community.lmwiki` 模板占位署名已改为项目开发者 `BillWGong`。
- `apps/lmwiki_app/{android,ios,macos}` 中由 Flutter 创建的模板脚手架与生成文件继续遵循 Flutter 的 BSD-3-Clause（Gradle wrapper 为 Apache-2.0），
  项目对其所作修改属于 BPL-1.0。具体见 `apps/lmwiki_app/NOTICE.md`。
- 如果后续发现新的第三方权利主张，将停止对该部分的 BPL 分发并单独处理，不追溯解除既有接收者的权利。

## 4. 组合软件与许可证兼容性

本次核查以**实际发行依赖**为准，而不是以锁文件数量或目录归属推定：

- **Android APK 运行时**：Flutter 引擎与 Dart SDK 为 BSD-3-Clause；
  运行时 Dart 依赖仅包含 MIT、BSD-3-Clause 与 Apache-2.0（见 THIRD_PARTY_NOTICES）；
  原生 SQLite 为 Public Domain；AndroidX 与 Kotlin 运行时为 Apache-2.0。
  未发现 GPL、AGPL、LGPL 或 MPL 组件被静态或动态并入 APK。
  `androidx.core` 在 `build.gradle.kts` 声明 1.13.1，实际由传递依赖解析为 1.17.0（Apache-2.0）；
  发行声明按实际解析版本登记。
- **字体**：Noto 子集为 SIL OFL 1.1，作为独立字体文件聚合分发，OFL 允许与程序组合而无需替换程序许可证。
- **Wiki 内容**：客户端通过公开站点按需读取，不将全站正文并入程序；仓库内的真实夹具与报告按 CC BY-SA 4.0 保留。
  CC BY-SA 的 ShareAlike 仅约束受保护的改编内容，不要求客户端程序代码采用相同许可证。
- **独立服务**：服务端 Python 依赖为 MIT / BSD / Apache-2.0，并有单独的 `certifi`（MPL-2.0）；
  `certifi` 是独立 Python 包、运行在独立进程，MPL 的源码义务仅限该文件，不与 BPL 程序代码冲突。
  管理端 72 个生产 Node 依赖全部为 MIT。两者均通过 API/静态文件与客户端通信，不并入 APK。
- **开发资料**：`.trae/skills/**` 为 MIT / Apache-2.0 的第三方技能资料，不进入发行物；研究脚本依赖的开发库不随 App 分发。

因此，本次没有发现阻碍合法分发的版权或许可证冲突。该判断不是通过排除目录来回避 GPL 对组合软件的要求：
发行物中实际不包含 GPL 组件；历史 GPL 版本仍完整适用 GPL-3.0。

## 5. 历史 GPL 发行与既有授权

v0.2.0 及更早的正式发行（`v0.1.0`、`v0.1.1`、`v0.2.0`）在发布时以 **GPL-3.0** 提供：

| 发行版本 | 标签 | 历史许可证 | 说明 |
| --- | --- | --- | --- |
| v0.1.0 | `v0.1.0` | GPL-3.0 | 保留原标签、原 APK 与原发布记录；不得撤回既有权利 |
| v0.1.1 | `v0.1.1` | GPL-3.0 | 同上 |
| v0.2.0 | `v0.2.0` | GPL-3.0 | 同上；升级到 v0.2.1 不改变已获得的 GPL 权利 |

- GPL-3.0 全文永久保留在 [LICENSES/GPL-3.0.txt](LICENSES/GPL-3.0.txt)。
- 历史版本的对应源码可从仓库对应标签获取：
  `https://github.com/BillWGong/lmwiki-cn/tree/v0.1.0`、
  `https://github.com/BillWGong/lmwiki-cn/tree/v0.1.1`、
  `https://github.com/BillWGong/lmwiki-cn/tree/v0.2.0`。
- 历史发行记录中未写明 GPL 与源码入口的合规缺口单独处理：不修改、不重打、不删除历史标签与 APK；
  在后续正式发布说明中补充历史版本仍适用 GPL-3.0 及源码标签入口。
- v0.2.1 的新提交按本文件分范围授权；对既有的 GPL 接收者，其依据 GPL-3.0 获得的权利继续有效。

## 6. 日常维护规则

1. 新增源码文件默认属于其所在目录的授权范围；如来自第三方，必须在来源处保留许可证并在 THIRD_PARTY_NOTICES.md 登记。
2. 新增字体必须附 OFL 等许可证并更新 `docs/DESIGN_SYSTEM.md`。
3. 新增真实 Wiki 夹具必须保留来源与修订信息，放入 CC BY-SA 4.0 范围，不得改为 BPL。
4. 新增截图、图片、头像或品牌素材不得默认宣称采用 BPL，应单独确认分发条件。
5. 引入新的运行时依赖前，先核查其许可证是否与 BPL 发行兼容；禁止把 GPL/AGPL 组件并入客户端发行物。
6. 应用内「关于 → 软件许可证 / 第三方许可证 / 隐私政策」读取 `apps/lmwiki_app/assets/legal/` 下的正式文本；
   更新本文件或 THIRD_PARTY_NOTICES.md 时同步更新对应资源文件。
