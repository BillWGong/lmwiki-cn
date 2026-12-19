# ADR 0033：应用内更新、版本发布管理与清单独立签名

- 日期：2026-12-19
- 状态：已采纳（v0.2.0）
- 关联：`docs/ADMIN_SYSTEM.md`、`docs/PRIVACY.md`、`docs/PROJECT_STATE.md`、ADR 0034

## 背景

用户此前依赖 QQ 群手动分发 APK，无法在应用内发现版本、查看更新日志并完成覆盖安装。
需要在不引入 Shorebird、不做 Dart 热更新、不要求 Root 或静默安装的前提下，
提供自有后台版本管理、公开版本检查与客户端内更新流程。

同时客户端使用调试证书签名且配置了 HTTPS 后端，更新链路必须独立验证版本清单，
不能只依赖 TLS 或服务器返回内容；更新检查也不能与使用统计授权绑定。

## 决策

1. **后台版本管理（复用 `lmwikiapp.lz-s.cn`）**
   - SQLite 新增 `releases` 表：`version_name`、`version_code`、渠道（`stable`/`beta`）、
     状态（`draft`/`published`/`withdrawn`）、Markdown 更新日志、`apk_url`、`apk_size`、
     `sha256`、`abi`、`min_version_code`、包名、minSdk、上传文件名、清单签名与签名 key id、
     发布时间与审计时间。
   - 管理端新增「版本发布」页：支持上传 APK 或配置 HTTPS 下载地址；上传由服务端解析
     二进制 `AndroidManifest.xml` 与 ZIP 内 `lib/<abi>/` 自动得到包名、versionCode、
     versionName、minSdk、ABI、大小与 SHA-256，禁止手填与文件不一致。
   - 发布/撤回通过管理员 Bearer Token 鉴权；发布前校验无同版本或更高版本在线发布，
     撤回后公开接口不再返回。

2. **公开版本检查 API（无登录、无安装标识、不依赖统计授权）**
   - `GET /api/v1/releases/latest?channel=stable&abi=arm64-v8a&version_code=<当前>`：
     只返回对应渠道与 ABI 的最高 `published` 版本及 `update_available`；
     当前 versionCode 大于等于最新版时 `update_available=false`，不提供降级。
   - 不接收安装 ID、设备标识或 Cookie，不读写统计表。
   - `GET /api/v1/releases/files/<sha256>.apk` 提供已上传 APK 的公开下载。

3. **清单独立数字签名**
   - 使用 Ed25519：私钥只存服务器受保护文件（环境变量
     `LMWIKI_RELEASE_SIGNING_KEY_FILE`，权限 600，绝不入库）；客户端内置公钥
     （`AppInfo.releasePublicKey` / `releaseKeyId`）。
   - 签名覆盖规范化清单：版本名/版本码/渠道/ABI/下载地址/大小/SHA-256/最低兼容版本/
     包名/发布时间与更新日志 SHA-256。客户端验签失败时拒绝展示与下载。
   - 发行渠道切换密钥时需随客户端发版更新公钥；不信任未签名的清单字段。

4. **客户端更新流程**
   - 启动后非阻塞自动检查，24 小时内最多一次（`AppSettings.lastUpdateCheckAt`
     持久化节流；手动检查不受限）。
   - 显式 `await settingsProvider.future` 后再读写设置，避免统计模块出现过的
     异步 Provider 状态竞争；自动/手动/回前台触发会合并，不重复请求。
   - 使用 Android `versionCode` 与原生 `PackageManager` 比较版本，不比较版本字符串；
     客户端再次拒绝 `versionCode <= 当前`。
   - 弹窗与「设置 → 检查更新」页沿用 C+ 设计体系；支持稍后更新、跳过当前版本
     （仅抑制该版本自动弹窗，可恢复）、立即下载、进度、取消、失败重试。
   - 下载仅允许 HTTPS（含重定向逐跳校验），流式计算 SHA-256，校验大小、
     ZIP 内 `lib/<abi>/*.so`、原生归档元数据（包名、versionCode、签名证书摘要）
     与当前安装签名兼容性；失败立即删除文件。
   - 通过 Android `FileProvider` + `ACTION_VIEW` 调起系统安装器，声明
     `REQUEST_INSTALL_PACKAGES` 并处理 `canRequestPackageInstalls()`；不绕过系统确认、
     不静默安装、不请求 Root。
   - 覆盖安装沿用同包名与签名，不触碰数据库、收藏、历史、登录会话、草稿、设置与
     统计授权；启动/安装完成后清理 `updates/` 下旧安装包与临时文件。

5. **发布说明边界**
   - Release Notes 只陈述已验证事实；真机统计上报端到端与更新流程真机体验由负责人
     人工验收，未验收前不得宣称已通过真机验收。

## 备选方案与拒绝理由

- **Shorebird / Dart 热更新**：要求额外签名与代码热替换体系，超出本阶段目标；已拒绝。
- **仅依赖 HTTPS 校验版本清单**：服务器或 CDN 配置错误时缺少独立认证；已拒绝。
- **客户端直接从官网 HTML 抓版本号**：无签名、无渠道/ABI/哈希/最低版本字段；已拒绝。
- **安装前只校验 SHA-256**：无法阻止错误包名、降级或签名不兼容的 APK；已拒绝。
- **自动下载并后台静默安装**：违反 Android 安全模型与项目「不伪造成功」原则；已拒绝。

## 后果

- 后台与客户端协议新增签名与版本字段，后续修改任一签名字段必须同步两端
  `canonical` 实现与测试。
- 管理端发布需配置签名私钥；私钥丢失后需重新发版内置新公钥。
- 真机安装流程依赖系统安装器，自动化测试覆盖状态机与本地 HTTPS 下载/校验，
  真实安装器与权限交互仍需负责人真机验收。
