# 动效系统

> 目标：空间连续、可中断、不过度表演；所有动效经统一 Token 与性能配置。
> 关联：`DESIGN_SYSTEM.md`、`PERFORMANCE.md`、`apps/lmwiki_app/lib/design_system/app_motion.dart`

## 1. 现有 Token

| Token | 时长 | 用途 |
| --- | --- | --- |
| `fast` | 130 ms | 按钮、收藏、选中态、图标反馈 |
| `normal` | 220 ms | 展开、筛选、状态过渡 |
| `drawer` | 240 ms | 底部弹层、目录、脚注 |
| `page` | 290 ms | 页面/全屏过渡 |
| `skeleton` | 1200 ms | 骨架呼吸（循环，低对比） |

曲线：`pageCurve=easeOutCubic`、`expandCurve=easeInOut`、`statusCurve=easeOut`、
`exit=easeInCubic`。

**减少动态效果**：`AppMotion.resolve` 在系统开启时返回零时长；不做视觉表演。

## 2. 动效原则

1. 空间连续性：元素从来源位置出现，返回时回到原位置。
2. 不阻塞主操作；动画期间可点击、可返回、可中断。
3. 快速连续点击不排队播放；以最后一次状态为准。
4. 不重复加载已有数据；转场不触发网络请求。
5. 不使用无意义循环动画；骨架只在真实加载时出现。
6. 遵守系统减少动态效果与性能模式。
7. 时长、曲线、距离统一走 Token，不在页面硬编码。

## 3. 重点场景

| 场景 | 方向 | 实现建议 |
| --- | --- | --- |
| 首页 → 探索 | 搜索框共享元素移动，原内容淡出，探索内容进入，输入框聚焦 | 跨分支共享元素需自定义 Overlay；Hero 在 IndexedStack 分支间不可靠 |
| 一级页面切换 | 连续淡入 + 轻微位移 | 保持各分支状态，不重建 |
| 列表 → 词条 | 容器转换、标题连续过渡 | `CustomTransitionPage` + 标题 Hero |
| 返回列表 | 回到原条目位置 | 保持 ScrollController / PageStorage |
| 头像 → 用户主页 | 头像共享元素 | Hero（同一 Navigator 内） |
| 图片 → 全屏 | 缩略图放大、背景渐暗 | Hero + 交互式下拉关闭 |
| 图片返回 | 缩回原始位置 | 反向 Hero |
| 筛选切换 | 选中态平滑移动 | `AnimatedAlign` / 自定义指示器 |
| 收藏 | 轻量缩放/填充 | 130ms，避免弹跳过度 |
| 下拉刷新 | 品牌化指示器 | 自定义 RefreshIndicator，遵守减少动态 |
| 目录/脚注 | 自然上滑、背景渐暗 | 现有 bottom sheet，统一 240ms |
| 展开/折叠 | 连续尺寸变化 | `AnimatedSize` + 内容淡入 |
| 加载 | 骨架 → 内容交叉淡入 | 避免布局跳动 |
| 横竖屏 | 响应式布局连续过渡 | `AnimatedSwitcher` + 断点，保留状态 |

## 4. 工程约束

- 新增动效必须使用 `AppMotion`（或后续 `MotionTokens` 扩展），不得写死 `Duration`。
- 共享元素需要稳定的 Hero tag：使用 `slug`、`postId`、`userId` 等真实标识，
  不使用列表索引。
- 转场不得创建新的数据库连接、调度器或重复请求。
- 性能模式可关闭：共享元素、物理弹性、列表渐入、模糊、微交互。
- 正式截图中的动效以静态关键帧呈现；不伪造录屏。

## 5. 待落地

- `MotionConfig`（性能模式 → 动效开关）与 `PerformanceProfile`。
- 首页搜索框跨分支共享元素。
- 词条标题/图片/头像 Hero。
- 列表返回位置与图片返回位置回归测试。
- 低端设备/电子墨水屏的降级策略。
