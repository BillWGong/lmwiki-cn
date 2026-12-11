# ADR 0004：客户端分层与纯 Dart 数据引擎

- 状态：已接受
- 日期：2026-12-11

## 背景

需要一个能在 Phase 2 独立开发、独立测试的数据层，不被 Flutter UI 绑架。
候选：

- A. 单体 Flutter 工程，按文件夹分层
- B. Flutter App + 纯 Dart core 包（path 依赖）
- C. 独立进程/服务

## 依据

- 解析、同步、搜索都能用纯 Dart 表达，只有渲染需要 Flutter。
- Python 参考实现（`research/probes/`）已证明解析逻辑与 UI 无关。
- 单体工程里，widget 很容直接摸到 HTTP 与数据库，测试需要 `flutter_test`，慢且耦合。

## 决策

采用 **B**：

```
apps/lmwiki_app        Flutter，只依赖 core 公开 API
packages/lmwiki_core   纯 Dart，禁止 import 'package:flutter/*'
```

`lmwiki_core` 的 `pubspec.yaml` 不声明 flutter 依赖；CI 用 `dart analyze` 与 `dart test` 单独跑。

## 取舍

| 方案 | 优点 | 缺点 |
| --- | --- | --- |
| A 单体 | 起步快 | 边界靠自觉，测试慢，易腐化 |
| B 分包 | 边界可强制（analyzer 可查 import） | 多一层目录与 pubspec |
| C 独立进程 | 隔离彻底 | 移动端过重，无必要 |

## 影响

- core 内不得出现 `BuildContext`、`Color`、`Widget`。
- 数据库用 Drift（纯 Dart 可用），不依赖 Flutter 插件。
- 平台相关（路径、网络状态）通过 core 定义的接口注入，实现留在 app。
