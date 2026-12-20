# LMWiki CN 第三方组件与许可证声明

> 更新日期：2026-12-20（随 v0.2.1 发布）
> 本文件列出实际发行或运行所依赖的第三方组件及其许可证。
> 完整许可证文本由各上游项目提供；Android APK 内同时打包 Flutter 自动生成的
> `NOTICES.Z`（含所有随包 Dart/Flutter 依赖的许可证全文）。

## 1. Android 客户端（`community.lmwiki.lmwiki_app`）

### 1.1 Flutter 与 Dart

| 组件 | 版本/来源 | 许可证 | 说明 |
| --- | --- | --- | --- |
| Flutter SDK / Engine | 随构建工具链 | BSD-3-Clause | 包含 `libflutter.so` 与嵌入层 |
| Dart SDK / Runtime | 随 Flutter SDK | BSD-3-Clause | 包含 `libdartjni.so` 等运行时 |
| Material Icons | Flutter 内置 | Apache-2.0 | 通过 `uses-material-design: true` 打包 |
| `material_ui` / `material_color_utilities` | 见 `pubspec.lock` | BSD-3-Clause / Apache-2.0 | Flutter 传递依赖 |

### 1.2 运行时 Dart 依赖

以下为应用运行时依赖闭包（解析自 `apps/lmwiki_app/pubspec.lock` 与 `packages/lmwiki_core/pubspec.yaml`，
包含跨平台插件接口；APK 仅打入 Android 实际使用的子集）：

- **MIT**：`archive 4.6.0`、`cupertino_icons 1.0.9`、`flutter_riverpod 3.5.0`、`riverpod 3.5.0`、
  `state_notifier 1.0.0`、`html 0.15.8`、`petitparser 7.1.0`、`sqlite3 3.9.3`（Dart 绑定）、
  `xml 6.6.1`、`yaml 3.1.4`、`posix 6.5.4`、`uuid 4.7.0`。
- **Apache-2.0**：`cryptography 2.9.0`（Dart 包）、`clock 1.1.3`、`material_color_utilities 0.13.0`。
- **BSD-3-Clause**：`go_router 18.2.0`、`path 1.9.1`、`path_provider 2.1.6`（及 Android/Foundation/Linux/Windows 实现）、
  `share_plus 13.3.1`、`url_launcher 6.3.3`（及各平台实现）、`webview_flutter 4.14.1`、
  `webview_flutter_android 4.14.1`、`webview_flutter_wkwebview 3.27.2`（iOS/macOS）、
  `crypto 3.0.8`、`intl 0.20.3`、`vector_math 2.4.0`、`collection 1.19.1`、`meta 1.19.0`、
  `async 2.13.1`、`cross_file 0.3.5+5`、`ffi 2.2.0`、`jni 1.2.1`、`jni_flutter 1.1.0`、
  `web 1.1.2`、`plugin_platform_interface 2.1.8`、`webview_flutter_platform_interface 2.15.1`，
  以及其余构建/平台支持包（见 `pubspec.lock` 与 APK 内 `NOTICES.Z`）。
- **项目自有**：`lmwiki_core`（本地路径依赖，BPL-1.0，见 `LICENSING.md`）。

上述依赖未发现 GPL、AGPL、LGPL 或 MPL 许可证。

### 1.3 Android 平台与原生组件

| 组件 | 实际版本 | 许可证 | 说明 |
| --- | --- | --- | --- |
| AndroidX Core (`androidx.core:core`) | 1.17.0（传递解析） | Apache-2.0 | `build.gradle.kts` 声明 1.13.1，实际解析到 1.17.0 |
| AndroidX WebKit (`androidx.webkit:webkit`) | 1.15.0（传递解析） | Apache-2.0 | 由 `webview_flutter_android` 引入 |
| AndroidX Annotation / Collection / Lifecycle 等 | Annotation 1.10.0 等，随 Flutter/插件解析 | Apache-2.0 | 完整列表见 Gradle releaseRuntimeClasspath 与 APK 内声明 |
| JSpecify (`org.jspecify:jspecify`) | 1.0.0 | Apache-2.0 | 由 AndroidX WebKit 引入 |
| Kotlin 标准库 | 随 Kotlin 工具链 | Apache-2.0 | 随 APK 打包 |
| SQLite (`libsqlite3.so`) | SQLite 3.x | Public Domain | SQLite 官方预编译产物（含 FTS5） |
| Android Gradle Plugin / Gradle wrapper | 构建工具 | Apache-2.0 | 仅用于构建，不进入 APK 运行时 |
| WebView 内核 | 设备系统组件 | 系统许可 | 应用不打包 WebView 内核，使用 Android System WebView |

完整 Android 第三方许可证全文由 Flutter 工具写入 APK 的
`assets/flutter_assets/NOTICES.Z`，覆盖 Dart 包、Flutter 引擎与 Android 依赖。

### 1.4 随包字体

| 字体 | 版权 | 许可证 | 位置 |
| --- | --- | --- | --- |
| Noto Sans VI（Regular / Bold 子集） | Copyright 2015–2021 Google LLC | SIL Open Font License 1.1 | `assets/fonts/NotoSansVI-*.ttf` |
| Noto Serif VI（Regular / Bold 子集） | Copyright 2015–2021 Google LLC | SIL Open Font License 1.1 | `assets/fonts/NotoSerifVI-*.ttf` |

许可证全文与版权声明见 `apps/lmwiki_app/assets/fonts/OFL.txt`；字体文件不适用 BPL-1.0。

## 2. 服务端（`services/lmwiki_server`，独立进程）

`requirements.txt` 固定依赖：

| 包 | 版本 | 许可证 |
| --- | --- | --- |
| fastapi | 0.115.6 | MIT |
| pydantic | 2.10.4 | MIT |
| httpx | 0.28.1 | BSD-3-Clause |
| uvicorn[standard] | 0.34.0 | BSD-3-Clause |
| python-multipart | 0.0.20 | Apache-2.0 |
| cryptography | 44.0.0 | Apache-2.0 OR BSD-3-Clause |
| pytest | 8.3.4 | MIT（仅测试环境） |

实际运行环境的传递依赖包括 `starlette`、`anyio`、`httpcore`、`h11`、`click`、`idna`、
`pydantic_core`、`annotated_types`、`typing_extensions`、`python-dotenv`、`pyyaml`（MIT/BSD/Apache/PSF）、
`uvloop`（MIT）、`httptools`（MIT）、`watchfiles`（MIT）、`websockets`（BSD-3-Clause）等，均未见 GPL/AGPL/LGPL。
其中 **`certifi` 为 MPL-2.0**，作为独立 Python 包由 CPython `ssl` 加载；MPL-2.0 的源码提供义务仅针对
`certifi` 本身，其源码可从 PyPI 获取，不与客户端或服务端自有代码形成许可证冲突。
`pytest` 及其依赖不随生产服务运行。

## 3. 管理后台（`apps/lmwiki_admin`，独立部署）

- 运行时直接依赖：`react`、`react-dom`、`antd`、`@ant-design/icons`（均为 MIT）。
- 按 `package-lock.json` 解析的生产依赖闭包共 72 个包，许可证全部为 MIT；
  构建产物中保留了上游许可证注释。完整依赖版本见 `apps/lmwiki_admin/package-lock.json`。
- 管理后台仅部署到自有服务器，不随 Android APK 分发。

## 4. 官网与原型

- `apps/lmwiki_web`：自写静态页面，无第三方运行时库；`favicon.svg` 与 `og.png` 为独立视觉素材，
  不默认纳入 BPL-1.0。
- `prototypes/**`：自写原型代码（BPL-1.0）；`data.js` / `cplus/data.js` 使用公开 Wiki 内容夹具，
  按 CC BY-SA 4.0 保留；不随 APP 分发。

## 5. 开发工具与设计技能（不随应用分发）

- `.trae/skills/flutter-custom-design-system`、`.trae/skills/mobile-app-ux-auditor`、
  `.trae/skills/ui-ux-pro-max`：MIT，保留各自 `LICENSE`。
- `.trae/skills/impeccable`：Apache-2.0，保留原始 `LICENSE`。
- 研究脚本使用的 Python 工具（如 `beautifulsoup4` 等）仅用于本地研究与测试，不进入 APK 或服务端运行时。

## 6. 历史发行版本

- `v0.1.0`、`v0.1.1`、`v0.2.0` 的 APK 与源码按 GPL-3.0 分发；
  其内含的第三方组件同样遵循各自许可证，GPL-3.0 全文保留在 `LICENSES/GPL-3.0.txt`。
- 历史版本与当前 BPL-1.0 分范围授权并存，详见 [LICENSING.md](LICENSING.md) 第 5 节。

## 7. 维护方式

- 新增或升级依赖时更新本文件与 APK 内声明的对应章节。
- Flutter 会在每次构建时重新生成 `NOTICES.Z`，不得删除或手工裁剪。
- 字体新增/替换必须同时更新 `assets/fonts/OFL.txt` 与 `docs/DESIGN_SYSTEM.md`。
