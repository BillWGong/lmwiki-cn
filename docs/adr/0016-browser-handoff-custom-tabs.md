# ADR 0016：官方网页能力通过 Chrome Custom Tabs 承载

- 状态：已接受
- 日期：2026-12-12
- 关联：`docs/adr/0012`（A/B/C/D 分层）、`docs/AUTH_SPEC.md` 1.2、`docs/FORUM_SPEC.md` 6.1

## 背景

B 层需要把用户送到 Wikidot 官方页面完成登录、编辑、标签、发帖、举报等操作。
可选实现有：应用内 WebView、系统浏览器 Intent、Chrome Custom Tabs、抓包复刻接口。

约束：

- App 不得获取密码、Cookie 与会话令牌；
- 不得把浏览器登录态冒充原生认证；
- 不得注入脚本、代填表单或代提交；
- 未公开的 AJAX 接口不得作为实现基础（ADR 0015）。

## 决策

1. Android 使用 **Chrome Custom Tabs**（`androidx.browser`；Flutter 侧用 `flutter_custom_tabs`
   或等价封装）打开官方页面。
2. 无支持 Custom Tabs 的浏览器时，退回**系统浏览器 Intent**，行为与提示一致。
3. 只允许打开白名单 URL：`https://lostmedia.wikidot.com/*` 与 `https://www.wikidot.com/user:info/*`、
   `https://www.wikidot.com/account/*`。其他域名一律先确认再交给系统浏览器。
4. 打开前展示「将离开应用，操作在 Wikidot 官方页面完成」与完整域名。
5. 不读取浏览器数据：不调用 CookieManager、不注入 JS、不拦截请求、不读 DOM。
6. 返回 App 不假设操作成功；不使用「已发布 / 已保存」等状态。
7. 不使用应用内 WebView 承载需要登录的操作。

## 备选与取舍

| 方案 | 问题 |
| --- | --- |
| 应用内 WebView | 需处理登录态与 Cookie，容易被误认为原生支持；安全边界模糊 |
| 抓包复刻 AJAX | 未公开、需令牌、随时失效，违反「不把未公开接口当 API」 |
| 只用系统浏览器 Intent | 可用，但缺少 Custom Tabs 的会话共享与返回体验；作为回退保留 |
| **Custom Tabs + 回退（选定）** | 不接触凭据、体验接近原生、实现简单 |

## 影响

- 需要新增依赖与 Android 真机验证（返回栈、无浏览器回退、深链参数）。
- 需要为「离开应用」提供统一提示组件，避免各页面文案不一致。
- 不增加任何凭据存储与网络权限；不改变现有域名白名单以外的请求。
- 若未来平台提供官方 OAuth 类机制（D 层），本 ADR 不构成阻碍，届时新增 ADR 评估。
