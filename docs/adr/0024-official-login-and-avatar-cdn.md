# ADR 0024：官方登录入口与头像 CDN 重定向边界

- 状态：接受（Phase 5.2，2026-12-13）
- 关联：`docs/adr/0012`、`docs/adr/0014`、`docs/adr/0019`、`docs/AUTH_SPEC.md`、
  `docs/USER_PROFILE_SPEC.md`、`docs/ARCHITECTURE.md` 第 8 节

## 1. 背景

Android 真机反馈两个与「能否完成用户任务」直接相关的问题：

1. 点击「登录 Wikidot」打开的是 `https://www.wikidot.com/account/settings`。
   未登录时该页只是账号设置说明，没有登录表单，用户无法完成登录。
2. 公开用户头像全部无法加载，只剩首字母占位。

实验取证：

- 官方登录表单在 Wikidot 的 flow 页面：
  `https://www.wikidot.com/default--flow/login__LoginPopupScreen?originSiteId=4979479`。
  返回 200，`<form method="POST" action="/default--flow/login__LoginPopupScreen">`，
  字段 `login` / `password` / `bind_to_ip` 与 hidden `action=Login2Action`、`event=login`、
  `originSiteId=4979479`；页面是普通 HTML 表单，可在受控 WebView 中显示。
- 头像 `https://www.wikidot.com/avatar.php?userid=<id>&size=small` 返回 302 →
  `https://d2qhngyckgiutd.cloudfront.net/<hash>_small`（16×16 PNG）；
  `size` 缺省返回 100×100；`medium/large` 为 403。
- `MediaPolicy` 原先只允许 `www.wikidot.com` 的图片地址，跨域重定向一律拒绝，
  因此官方头像在 302 处被拦截。

## 2. 决策

1. **登录入口**改为官方 `login__LoginPopupScreen?originSiteId=4979479`；
   创建账号入口为 `login__CreateAccountScreen?originSiteId=4979479`；
   `/account/settings` 只作为「Wikidot 账号设置」保留在菜单中。
2. 登录仍在受控 `OfficialWebPage` WebView 中由官方页面自行完成：
   - 不注入 JS、不代填、不读取密码/验证码/Cookie；
   - 顶层导航只允许 `www.wikidot.com` 与 `lostmedia.wikidot.com`；
   - 第三方社交登录（如 `graph.facebook.com`）会被拦截，不绕过官方认证；
   - 不把网页登录态显示为 App 原生登录态。
3. **头像重定向**新增唯一例外：仅当来源是 `https://www.wikidot.com/avatar.php`
   且目标是 `https://d2qhngyckgiutd.cloudfront.net/*` 的 HTTPS 地址时允许；
   其他跨域仍拒绝。第三方头像（实测 Facebook）按策略降级为首字母，不算加载失败。
4. 正文图片白名单保持不变；不因头像修复而放开任意 CDN。

## 3. 取舍

| 方案 | 结论 |
| --- | --- |
| 继续用 `/account/settings` 作为登录入口 | 拒绝：用户无法完成任务 |
| 原生表单收集 Wikidot 密码 | 拒绝：违反 ADR 0012/0014，客户端不持有密码 |
| 用 API Key 代替网页登录 | 拒绝：Key 不是登录会话，也不能覆盖验证码/编辑 |
| 允许所有头像 302 目标 | 拒绝：会引入第三方追踪与任意域名 |
| 头像失败时永久显示首字母 | 拒绝：真实官方头像应正常加载；第三方源才降级 |
| 关闭 TLS 校验或放宽正文图片域名 | 拒绝：不能掩盖网络可达性问题 |

## 4. 后果

- 登录按钮进入真实官方表单；登录成功后的编辑/回复、验证码与重启后会话恢复
  仍需真实账号在 Android 真机验证，当前标记「未验证」。
- 官方头像可正常加载；Wikidot 默认头像（`default_avatar_small`）也走同一 CDN。
- 任何新增重定向目标必须更新本 ADR、`ARCHITECTURE.md` 第 8 节与
  `media_policy_test.dart`，不得只改代码。
