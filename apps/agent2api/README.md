# Agent2API

本地 AI 路由网关：复用各家 AI 客户端的登录态，用一个 `base_url` 调用 50+ 家模型额度，统一 OpenAI / Anthropic / 生图接口，多账号选路、签到、余额与请求报表一体管理。

- 上游项目：[aimod-cc/Agent2API](https://github.com/aimod-cc/Agent2API)（AGPL-3.0）
- 本包：原生二进制 + 前端静态文件，不依赖 Docker
- 打包方案：基于 [shuangji66/buildbot](https://github.com/shuangji66/buildbot) 的 `fnpack/Agent2API`，并接入上游已有的面板分端口能力

## 配置界面

安装引导（`wizard/install`）和应用中心「设置」（`wizard/config`）均包含两个端口输入框：

| 字段 | 界面标签 | 默认值 | 上游环境变量 | 用途 |
|---|---|---|---|---|
| `port` | 端口 | `3065` | `AGENT2API_PROXY_PORT` | Web/API 共用网关端口，客户端 `base_url` 使用此端口 |
| `panel_port` | 管理面板端口 | `3066` | `AGENT2API_PANEL_PORT` | Web 管理界面，桌面图标指向此端口 |

- 两个值**不同**时（默认）：`3065` 提供 `/v1` API，`3066` 提供管理面板和 `/api/*`。
- 两个值**相同**时：不设置 `AGENT2API_PANEL_PORT`，保持上游/buildbot 的单端口行为，面板与 `/v1` 共用。
- `3066` 来自上游 `docker-compose.yml` 的可选面板端口示例；它不是上游默认值，但确实是上游已有的 `AGENT2API_PANEL_PORT` 能力。

## 端口如何生效

1. 安装引导或设置页提交 `port`、`panel_port`，fnOS 将向导变量注入 cmd 脚本环境。
2. `cmd/service-setup` 的 `service_postinst`（安装）与 `service_postconfig`（修改设置）把两个值写入 **`${TRIM_PKGVAR}/ports.conf`**。
3. 设置保存后，`service_postconfig` **立即重启服务**，新端口开始监听。
4. 每次启动时，`bin/agent2api-server` 按 **当前向导变量 → `ports.conf` → 默认值（3065 / 3066）** 的优先级取值。
5. 启动包装导出 `AGENT2API_PROXY_PORT=$port`、`AGENT2API_PANEL_PORT=$panel_port`（同端口时不设置后者），二进制据此监听。

即使 fnOS 重启服务时没有重新注入向导变量，`ports.conf` 也会保证端口配置继续生效。

## 首次使用

1. 打开 `http://<飞牛IP>:3066`（或配置的 `panel_port`），注册管理员账号。
2. 进「插件」页安装需要的 provider 插件，再在「账号」页登录各家客户端。
3. 在「网关密钥」页创建一个 key。
4. 客户端把 `base_url` 填成 `http://<飞牛IP>:3065/v1`（或配置的 `port`），key 填上一步生成的。

## HTTPS 方案

上游 Agent2API 二进制**不内置 TLS**（监听纯 HTTP），官方推荐用**反向代理终结 TLS**后转发（见上游 [Installation & deployment](https://github.com/aimod-cc/Agent2API/blob/main/docs/install.en.md) 的 Reverse proxy 章节）。在 fnOS 上有两种做法：

1. **fnOS 自带网关（最简单）**：应用中心打开应用时走系统桌面入口，桌面入口的 `protocol` 留空由系统自适应；局域网内一般用 `http://<飞牛IP>:3066` 即可，无需 HTTPS。
2. **自建反向代理（对外网/域名访问）**：在 NAS 上跑一个 Nginx（Docker 或 fnOS 应用中心安装），监听 443 配好证书后反代到 3065/3066。上游对代理有两个要求：
   - `/api/panel/events` 是 SSE 长连接（每 15s 心跳），需关闭代理缓冲与 gzip（`proxy_buffering off; proxy_cache off; gzip off;`），并设 `proxy_read_timeout 3600s`；
   - `/health` 需原样转发（3.6.3+ 面板端口也提供 `/health`，分端口部署时两个端口都可代理）。

   参考配置（单入口代理网关端口，面板经 `/v1` 同源访问时）：

   ```nginx
   location / {
       proxy_pass http://127.0.0.1:3065;
       proxy_http_version 1.1;
       proxy_set_header Host $host;
       proxy_set_header X-Real-IP $remote_addr;
       proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
       proxy_set_header X-Forwarded-Proto $scheme;
       proxy_set_header Upgrade $http_upgrade;
       proxy_set_header Connection $http_connection;
       proxy_read_timeout 3600s;
       proxy_send_timeout 3600s;
   }
   location = /api/panel/events {
       proxy_pass http://127.0.0.1:3065;
       proxy_http_version 1.1;
       proxy_set_header Connection "";
       proxy_set_header Host $host;
       proxy_set_header X-Real-IP $remote_addr;
       proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
       proxy_set_header X-Forwarded-Proto $scheme;
       proxy_buffering off;
       proxy_cache off;
       gzip off;
       proxy_read_timeout 3600s;
       proxy_send_timeout 3600s;
   }
   ```

   拆端口部署（3065 + 3066）时，为两个端口各配一个 `server`（如 `https://nas:443` → 3066 面板、`https://nas:8443` → 3065 API），客户端 `base_url` 填 HTTPS 的 API 入口。

## 数据与日志

| 内容 | 位置 |
|---|---|
| 数据库、账号、密钥 | `${TRIM_PKGVAR}/data`（卸载保留） |
| 端口配置 | `${TRIM_PKGVAR}/ports.conf` |
| 服务日志 | `${TRIM_PKGVAR}/agent2api.log` |
| 应用文件共享目录 | `应用文件/agent2api` |

## 打包说明

- 载荷来自上游 `agent2api-server-linux-<arch>.tar.gz`，下载后按官方 `.sha256` 校验。
- 启动包装只负责设置环境变量、创建数据目录并 `exec` 二进制；不修改上游代码。
- 登录验证码（`AGENT2API_CAPTCHA_ENABLED`）默认关闭：它依赖外部服务，NAS 上多半出不来图，会卡住登录。
- `.sc` 默认放行 `3065/tcp` 与 `3066/tcp`；自定义其他端口时需在 fnOS 防火墙中放行对应端口。
- 上游为 AGPL-3.0，本包只重新组织目录、不修改代码，许可证原文随包附带在 `LICENSE`。

## 排障

```bash
cat /vol1/@appdata/agent2api/agent2api.log      # 启动日志与退出原因
cat /vol1/@appdata/agent2api/ports.conf         # 实际持久化的端口
curl -s http://127.0.0.1:3065/health            # 网关健康检查
curl -s http://127.0.0.1:3066/health            # 面板健康检查
```

想验证二进制与端口配置，可手动触发仓库里的 `Debug Agent2API` 工作流：它会在 Ubuntu 中按安装包环境启动，并检查实际监听端口。
