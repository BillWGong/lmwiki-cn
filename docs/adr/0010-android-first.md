# ADR 0010：平台策略改为 Android First

- 状态：已接受
- 日期：2026-12-12
- 关联：`docs/ARCHITECTURE.md` 第 9、11 节，`docs/TASKS.md` Phase 3/6

## 背景

Phase 3 开始搭建客户端时的事实条件：

- 手上只有 Android 真机，没有可用的 iOS 设备；
- 本机未安装 iOS Simulator Runtime，也未安装 CocoaPods；
- iOS 需要签名、TestFlight/分发配置，成本与当前阶段不匹配；
- macOS 可以构建并运行 Flutter 应用，但它是桌面平台，不能代表移动端行为。

此前规格写的是「优先 Android 与 iOS」，验收也隐含两个移动平台。

## 决策

1. **Android 是 V1.0 唯一的正式开发、测试与发布目标。**
   - 构建、安装、交互、SQLite/FTS5、网络、持久化、返回手势、内容策略
     都必须在 Android 真机上验证。
2. **macOS 仅作为辅助开发与调试平台**，用于快速迭代 UI 与数据引擎联调，
   其构建成功不计入移动端验收。
3. **iOS 延期**：保留 `ios/` 工程与跨平台代码，但本阶段与 V1.0 不把 iOS
   列为验收条件；不安装模拟器 Runtime、不配置 CocoaPods、不处理签名分发。
4. **不引入 Android 专属耦合**：业务层、数据层、路由、设计系统保持平台无关；
   平台差异只用 `defaultTargetPlatform` 等标准能力判断，不写死 Android-only API。
5. **分发**：V1.0 通过 GitHub Releases 分发 APK，不要求上架应用商店；
   Release 签名、ABI 拆分、版本与更新机制在发布阶段单独处理。

## 备选与取舍

| 方案 | 取舍 |
| --- | --- |
| 继续双平台验收 | 需要 iOS 设备、Runtime 与签名配置；本阶段无法完成，会阻塞交付 |
| 只做 macOS 桌面 | 与「移动客户端」定位不符，且 SQLite 打包路径与移动端不同 |
| 放弃 iOS 工程 | 会增加后续恢复成本；保留工程即可，代价很小 |
| **Android First（选中）** | 验收可落地、风险集中在唯一平台；iOS 明确标注未验证 |

## 影响

- `docs/TASKS.md`：Phase 3 验收与 Phase 6 真机项改为 Android 优先；
  iOS 相关任务标记为「延期」，不计入 V1.0 出口条件。
- `docs/CHECKLIST.md`：新增「平台验证矩阵」，逐项区分
  Android 已验证 / macOS 已验证 / iOS 未验证。
- 发布材料（P6-05）只需覆盖 Android 渠道。
- 设计系统与组件不得依赖 iOS 专有交互；iOS 返回手势相关逻辑保留但暂不验收。
- SQLite 运行时策略见 ADR 0011。

## 后续

- iOS 恢复支持时，需要重新执行：移动端 SQLite 打包验证、返回手势、
  字体回退、深链接与分享，并把本 ADR 标记为被取代。
