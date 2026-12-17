# 网络架构与端点

> 关联：`SYNC_SPEC.md`、`CONTENT_POLICY.md`、`adr/0005`、`adr/0009`。
> 原则：克制抓取、统一调度、可取消、可诊断、端点白名单。

## 1. 分层

| 层 | 职责 |
| --- | --- |
| `HttpTransport` | 实际 HTTP、超时、响应字节 |
| `RequestScheduler` | 串行、间隔、合并、优先级、重试、429/Retry-After |
| `RequestBudget` | 每日总量（可关闭）、真实计数 |
| `SyncCoordinator` | 索引、按需正文、增量、缓存验证 |
| `CommunityService` | 论坛/成员/用户资料只读（内存 TTL） |
| `MediaLoader` | 头像/正文图片独立并发与缓存 |
| 官方 WebView | 登录/编辑/回复；不读取 Cookie，不注入 Bridge |

## 2. 请求保护

- 全局并发 1，请求间隔 ≥1.2s。
- 同 URL single-flight 合并；取消只影响自己的等待者。
- 429 按 `Retry-After` 退避；5xx 有界指数退避；明确断网不重试。
- 日志只记录资源类型、域名、状态码、耗时；不记录路径、正文、标题。
- 关闭每日总量限制后，上述保护仍然生效。

## 3. 当前端点（EndpointRegistry 初始集合）

| 服务 | 域名 | 用途 | 策略 |
| --- | --- | --- | --- |
| Wiki 主站 | `lostmedia.wikidot.com` | 首页、索引、词条、论坛、成员 | 调度器 + 预算 |
| Wikidot 账号 | `www.wikidot.com` | 登录、账号页、头像、用户资料 | 调度器（资料）/ WebView（协作） |
| 头像 CDN | `d2qhngyckgiutd.cloudfront.net` | `avatar.php` 302 目标 | 仅允许来自 avatar.php 的重定向 |
| 附件/图片 | `lostmedia.wdfiles.com`、`*.wdfiles.com` | 正文图片、附件 | `local--files` / `local--resized-images` 白名单 |
| B 站播放器 | `player.bilibili.com`、`www.bilibili.com/blackboard/*` | 官方站外播放器 | 受控 WebView，不承载正文 |
| 外部链接 | 用户点击的 https 站点 | 浏览器打开 | 不内嵌、不预取 |
| 后台服务 | `lmwikiapp.lz-s.cn` | Banner/公告/远程配置读取（`/api/v1/config`）与使用统计（`/api/v1/events/batch`） | HTTPS、独立域名、离线可降级；不代理正文 |

不探测词条正文中出现的任意外部链接。

## 4. EndpointRegistry（Phase 5.4.1 实现）

统一注册表至少包含：

- `id`、显示名称、域名、用途、是否需要 HTTPS、是否允许重定向。
- 探测路径（轻量、官方允许）、超时、是否可跳过。
- 归属：官方站点 / 官方 CDN / 第三方播放器 / 自有后台。
- 是否暴露给普通用户诊断。

禁止把注册表变成任意 URL 探测器；只允许预置端点。

## 5. 网络诊断

设置 → 网络与同步 → 网络诊断：

- 一键全部 / 单个节点。
- DNS 解析、TCP 连接、TLS 握手、HTTP 状态、TTFB、总耗时。
- 有限重复次数与平均延迟、成功率、最近检测时间。
- 复制脱敏报告（不含 Cookie、账号、正文）。
- 只在用户主动操作时执行；有超时、并发限制与取消。
- ICMP Ping 仅作辅助，不作为唯一连通性判断。
- 默认只显示名称、域名、状态、延迟；技术细节展开。

## 6. 延迟与效率排查

区分客户端等待与上游响应：

- 连接复用（keep-alive）、重复请求合并、不必要的串行。
- 页面切换是否重复请求同一数据。
- 首页与社区是否重复获取同一首页模块。
- 图片优先级、可取消请求、排队时间 vs 实际网络时间。

不通过无限提高并发来“优化”速度。

## 7. 镜像预留

- 仅预留端点抽象与诊断；不实现镜像站、内容代理、自动线路切换。
- 认证、编辑等写操作永远直连官方服务；镜像不接触凭据。
- 任何镜像上线必须获得授权并新增 ADR。
