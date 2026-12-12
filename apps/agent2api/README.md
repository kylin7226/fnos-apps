# Agent2API

本地 AI 路由网关：复用各家 AI 客户端的登录态，用一个 `base_url` 调用 50+ 家模型额度，统一 OpenAI / Anthropic / 生图接口，多账号选路、签到、余额与请求报表一体管理。

- 上游项目：[aimod-cc/Agent2API](https://github.com/aimod-cc/Agent2API)（AGPL-3.0）
- 本包：原生二进制 + 前端静态文件，不依赖 Docker

## 端口（重要）

这个应用有**两个**端口，别混：

| 端口 | 用途 | 怎么定 |
|---|---|---|
| **面板端口** | 管理界面、`/api/*`、手机版 `/m` | **安装时在向导里选**，默认 3066。桌面图标走这个端口 |
| **API 网关端口** | `/v1/*`（OpenAI 兼容）、`/health` | **固定 63065**，不给改 |

对应上游的两个环境变量：`AGENT2API_PANEL_PORT`（面板）和 `AGENT2API_PROXY_PORT`（主端口，默认 3065）。
本包把主端口改成 63065 当 API 用，面板拆到向导选的端口——这样管理面和 API 分开，方便只对局域网开面板、对外只放 API。

常用地址（面板端口以安装时填的为准，下面按默认 3066 举例）：

| 用途 | 地址 |
|---|---|
| 面板 | `http://<飞牛IP>:3066` |
| 手机版 | `http://<飞牛IP>:3066/m` |
| OpenAI 兼容入口 | `http://<飞牛IP>:63065/v1` |
| 健康检查 | `http://<飞牛IP>:63065/health` |

桌面入口点击后会自动带上安装时选的面板端口，不用手输。

> 面板端口改了之后，`agent2api.sc` 里的防火墙端口不会跟着变（默认写的是 3066）。
> 如果开了这个应用的防火墙规则，记得把 `.sc` 里的面板端口一起改掉。

## 首次使用

1. 打开 `http://<飞牛IP>:3066`（或安装时选的面板端口），注册管理员账号。
2. 进「插件」页安装需要的 provider 插件，再在「账号」页登录各家客户端。
3. 在「网关密钥」页创建一个 key。
4. 客户端里把 `base_url` 填成 `http://<飞牛IP>:63065/v1`，key 填上一步生成的。

## 数据与日志

| 内容 | 位置 |
|---|---|
| 数据库、账号、密钥 | `${TRIM_PKGVAR}/data`（卸载保留） |
| 服务日志 | `${TRIM_PKGVAR}/agent2api.log` |
| 应用文件共享目录 | `应用文件/agent2api` |

## 打包说明

- 载荷来自上游 `agent2api-server-linux-<arch>.tar.gz`，下载后按官方 `.sha256` 校验
- 启动包装脚本 `bin/agent2api-server` 负责设 `AGENT2API_HOST` / `PROXY_PORT` / `PROXY_HOME` / `UI_DIR`，最后 `exec` 真正的二进制
- 登录验证码（`AGENT2API_CAPTCHA_ENABLED`）默认关闭：它依赖外部服务，NAS 上多半出不来图，会卡住登录
- 上游为 AGPL-3.0，本包只重新组织目录、不修改代码，许可证原文随包附带在 `LICENSE`

## 排障

```bash
cat /vol1/@appdata/agent2api/agent2api.log      # 真实报错
curl -s http://127.0.0.1:63065/health           # 就绪检查
```

面板打不开先看日志里有没有端口占用；`63065` 被别的服务占了就改 `manifest` 的 `service_port`、`ui/config` 的 `port`、`agent2api.sc` 的 `src.ports` 三处（必须一致）。
