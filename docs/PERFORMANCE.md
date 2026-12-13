# 性能体系

> 目标：在真实设备上稳定、可解释地运行；不虚报 FPS，不用测试数字代替体验。
> 关联：`MOTION_SYSTEM.md`、`NETWORK.md`、`PROJECT_STATE.md`

## 1. 性能模式

设置 → 性能与动效：

| 模式 | 行为 |
| --- | --- |
| 智能匹配 | 根据设备等级、内存、刷新率、系统省电与运行表现选择 |
| 省电 | 关闭非必要动效、降低预取与图片规格 |
| 均衡 | 默认；保留核心转场与必要反馈 |
| 高性能 | 完整核心动效与共享元素 |
| 极致 | 设备可稳定运行的高级动效（模糊、弹性、复杂过渡） |
| 自定义 | 用户逐项开关 |

## 2. 自动识别（仅 API 可得信息）

实现（`core/motion_profile.dart`、`core/device_profile_reader.dart`、
`android/.../MainActivity.kt`）：

- `ActivityManager.isLowRamDevice`、`MemoryInfo.totalMem`。
- `Display.refreshRate` 与设备支持的最高显示模式。
- `PowerManager.isPowerSaveMode`、`currentThermalStatus`（API 29+）。
- `FrameTiming` 持续掉帧监测：智能模式下单向降档，最多两级、10 分钟冷却。
- 系统减少动态效果（Flutter `MediaQuery.disableAnimations`）。

**不获取** IMEI、MAC、序列号、硬件指纹；不按设备型号硬编码结论。
无法获取时按均衡档运行，不阻塞启动；平台通道缺失时静默降级。

## 3. 帧预算

| 刷新率 | 帧预算 |
| --- | --- |
| 60Hz | 16.67 ms |
| 90Hz | 11.11 ms |
| 120Hz | 8.33 ms |

Profile 模式下记录帧耗时、慢帧、列表滚动与页面切换；报告只写本机实测，
不声称代表所有 Android 设备。

## 4. 自定义开关

- 基础页面转场
- 共享元素
- 物理弹性
- 列表渐入
- 品牌刷新动画
- 背景模糊/透明
- 微交互
- 高刷新率适配

支持恢复默认与效果预览。智能模式在持续掉帧时可降级，但避免频繁切换档位；
手动模式优先尊重用户，同时遵守系统无障碍设置。

## 5. 当前基线

- 词条正文为原生 Flutter 渲染，长列表使用 `ListView.builder`/分片构建。
- 图片按视口懒加载，有独立并发与缓存上限。
- 首页模块单次请求；社区论坛按需请求。
- 论坛主题一次性解析全部帖子；超长主题需后续分页/懒构建评估。
- 电子墨水屏（Onyx）真机上动效应默认保守；待真机采样。

## 6. 工程约束

- 统一 `PerformanceProfile` / `MotionConfig` / `MotionTokens`，页面不得自行硬编码开关。
- 不在每次启动运行高负载基准测试。
- 不以降低字体覆盖、安全策略或内容政策换取性能。
- 性能结论必须附测量方法、设备与构建模式；Debug 与 Release 不混用。

## 7. 当前实现与待验证

- 设置入口：设置 → 性能与动效；支持六档模式、八项自定义开关、预览与恢复默认。
- 智能匹配无法读取设备信息时按均衡档；低内存/省电/温控降为省电档；
  高刷或 6GB 以上设备使用高性能档。
- 高刷新率开关通过 Android `preferredDisplayModeId` 请求设备最高模式，
  设备不允许时保持系统默认。
- 自动化：`motion_profile_test` 覆盖档位解析与序列化；
  `performance_settings_test` 覆盖模式切换、自定义与预览。
- 真机帧耗时、慢帧与温控表现尚未由负责人验收；不得用测试环境数字代替。
