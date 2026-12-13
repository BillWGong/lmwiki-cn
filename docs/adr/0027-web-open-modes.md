# ADR 0027：网页打开方式与浏览器选择

- 状态：已采纳（Phase 5.3）
- 日期：2026-12-13

## 背景

官方协作页此前固定使用内置 WebView，站外链接固定交给系统浏览器。
负责人要求可选择内置 WebView、浏览器内嵌窗口（Custom Tabs）或外部浏览器，
并能指定已安装的兼容浏览器。

## 决策

1. 设置新增 `WebOpenMode`：`inApp`、`customTabs`、`external`，持久化。
2. Android 端通过 MethodChannel 提供：
   - `listCustomTabsBrowsers`：查询 `CustomTabsService` 的包；
   - `listBrowsers`：查询可处理 https 的浏览器；
   - `openCustomTab` / `openExternal`：按可选包名打开。
   不硬编码浏览器包名；列表为空时明确提示。
3. `AndroidManifest.xml` 增加 Custom Tabs 与 https VIEW 的 `<queries>`，
   满足 Android 11+ 包可见性。
4. `inApp` 模式下列表仍可指定浏览器，但普通站外链接继续交给系统浏览器，
   不把网页嵌入 App；官方协作页走内置 WebView。
5. `customTabs` / `external` 模式影响官方协作与普通网页；不复制 Cookie；
   外部浏览器会话独立，App 保留「无法确认」而不冒充登录。
6. B 站官方播放器保持独立受控 WebView（ADR 0018），不受此设置影响。
7. 不宣称 Custom Tabs 替换 Android System WebView 内核；
   普通应用无法切换 WebView 提供者。

## 备选方案

- 只提供内置/外部两种：无法满足「浏览器内嵌窗口」，拒绝。
- 绑定 CustomTabsService 自定义 UI：需要更多依赖与生命周期管理，
  当前用 ACTION_VIEW + Custom Tabs extras，由浏览器决定样式。
- 硬编码 Chrome/Samsung Internet 等：设备不一时会显示不存在的选项，拒绝。

## 限制

- 不绑定服务时，少数浏览器可能以普通标签页打开而非严格的内嵌窗口。
- 外部浏览器模式无法读取官方会话状态；这是安全边界，不是缺陷。
- 浏览器列表来自系统查询，可能包含用户不想使用的浏览器；由用户选择。

## 验证

设置持久化与非法包名回退有单测；真机浏览器列表与打开行为由负责人验收。
