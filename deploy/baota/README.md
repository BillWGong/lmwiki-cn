# LMWiki CN Admin 部署（宝塔）

> 只部署自有后台：Banner、公告、远程配置与匿名统计。
> 不代理 Wiki 正文、不接管 Wikidot 认证、不建立镜像站。
> 未获得负责人提供的服务器信息前，不得连接或修改生产环境。

## 1. 本地开发

服务端（Python 3.9+）：

```bash
cd services/lmwiki_server
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
export LMWIKI_DB_PATH="$PWD/lmwiki_admin.db"
export LMWIKI_ADMIN_TOKEN="$(openssl rand -hex 32)"
.venv/bin/uvicorn app.main:app --reload --port 8000
```

后台（Node 20+）：

```bash
cd apps/lmwiki_admin
npm install
npm run dev
```

浏览器打开 `http://localhost:5173`，输入上面的令牌。Vite 会把 `/api` 代理到
`http://127.0.0.1:8000`。

测试：

```bash
cd services/lmwiki_server && .venv/bin/python -m pytest -q
cd apps/lmwiki_admin && npm run build
```

## 2. 宝塔部署

1. 新建站点 `admin.example.com`，申请并启用 HTTPS。
2. 上传 `services/lmwiki_server` 到 `/www/wwwroot/lmwiki-admin/server`。
3. 创建虚拟环境并安装依赖：

```bash
cd /www/wwwroot/lmwiki-admin/server
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
mkdir -p /www/wwwroot/lmwiki-admin/data
```

4. 生成管理员令牌：

```bash
openssl rand -hex 32
```

写入 systemd 环境变量（不要提交到 Git）：

```bash
cp deploy/baota/lmwiki-server.service /etc/systemd/system/
# 编辑 CHANGEME：令牌、域名、路径、运行用户
systemctl daemon-reload
systemctl enable --now lmwiki-server
```

5. 构建后台并部署静态文件：

```bash
cd apps/lmwiki_admin
npm ci
npm run build
# 将 dist/ 上传到 /www/wwwroot/lmwiki-admin/admin/dist
```

6. 用 `deploy/baota/nginx.conf.example` 配置反向代理与 SPA 回退，
   在宝塔面板中启用 HTTPS 与 HTTP/2。

7. 验证：

```bash
curl -s https://admin.example.com/api/v1/health
curl -s -H "Authorization: Bearer <token>" https://admin.example.com/api/v1/admin/stats
```

## 3. 安全与运维

- `LMWIKI_ADMIN_TOKEN` 只放 systemd 环境变量或宝塔环境变量，不写仓库。
- 数据库 `lmwiki_admin.db` 与 WAL 文件不得放入网站根目录，只允许本机读取。
- 原始访问日志建议保留不超过 7 天；后台只做聚合请求计数，不保存正文或 Cookie。
- 每日备份 SQLite（含 `-wal`）到独立目录；恢复前停止服务。
- 不添加 Wiki 正文反向代理；不在 Nginx 中放开任意上游。
- 若后台不可用，客户端必须继续使用本地阅读、收藏与离线能力。

## 4. 客户端对接

客户端默认使用自有后台 `https://lmwikiapp.lz-s.cn/`：

- 读取 `GET /api/v1/config` 展示公告与首页 Banner（启动、回到前台 30 分钟节流、下拉刷新）；请求不携带设备标识或账号信息。
- 上报使用统计到 `/api/v1/events/batch`（需用户在首次启动时同意隐私说明，见 `docs/adr/0031-privacy-analytics.md`）。

如需改为自定义后台地址，可在构建时注入 HTTPS 构建参数：

```bash
flutter build apk --dart-define=LMWIKI_ADMIN_URL=https://admin.example.com
```

不传该参数时使用默认地址；传入非 HTTPS 或非法地址时关闭远程配置读取与统计上报。

Banner 跳转目标格式：`article` 填词条 slug（如 `phigros`），`forum` 填主题 id（如 `18542417`），`notice` 填通告编号（如 `56`），`external` 填完整 `https://` 地址。公告的 `once` / `daily` / `launch` 会在首页自动弹窗一次，`always` 只显示常驻公告条。
