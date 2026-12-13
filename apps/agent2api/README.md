# Agent2API

本地 AI 路由网关：复用各家 AI 客户端的登录态，用一个 `base_url` 调用 50+ 家模型额度，统一 OpenAI / Anthropic / 生图接口，多账号选路、签到、余额与请求报表一体管理。

- 上游项目：[aimod-cc/Agent2API](https://github.com/aimod-cc/Agent2API)（AGPL-3.0）
- 本包：原生二进制 + 前端静态文件，不依赖 Docker
- 打包方案：直接基于 [shuangji66/buildbot](https://github.com/shuangji66/buildbot) 的 `fnpack/Agent2API`

## 配置界面

安装引导（`wizard/install`）和应用中心「设置」（`wizard/config`）均包含两个端口输入框：

| 字段 | 界面标签 | 默认值 | 用途 |
|---|---|---|---|
| `port` | 端口 | `3065` | buildbot 原有配置项不变，管理面板/桌面入口 |
| `api_port` | API 端口 | `3065` | 新增配置项，OpenAI 兼容 API 网关 |

- 两个值**相同**时：不设置 `AGENT2API_PANEL_PORT`，保持 buildbot/上游的单端口行为，面板与 `/v1` 共用端口。
- 两个值**不同**时：`port` 导出为 `AGENT2API_PANEL_PORT`，`api_port` 导出为 `AGENT2API_PROXY_PORT`；面板走原端口，API 走新端口。

## API 端口如何生效

1. 安装引导或设置页提交 `port`、`api_port`，fnOS 将向导变量注入 cmd 脚本环境（buildbot 的 `cmd/main` 同样直接读 `$port`）。
2. `cmd/service-setup` 的 `service_postinst`（安装）与 `service_postconfig`（修改设置）把两个值写入 **`${TRIM_PKGVAR}/ports.conf`**。
3. 设置保存后，`service_postconfig` **立即重启服务**，新端口开始监听。
4. 每次启动时，`bin/agent2api-server` 按 **当前向导变量 → `ports.conf` → 默认 `3065`** 的优先级取值，再导出给二进制。
5. 二进制读取 `AGENT2API_PROXY_PORT` / `AGENT2API_PANEL_PORT` 监听；启动日志中的 `[Config] API 端口: <值>` 可用于核对。

因此即使 fnOS 重启服务时没有重新注入向导变量，`ports.conf` 也会保证端口配置继续生效。

## 首次使用

1. 打开 `http://<飞牛IP>:3065`（或配置的 `port`），注册管理员账号。
2. 进「插件」页安装需要的 provider 插件，再在「账号」页登录各家客户端。
3. 在「网关密钥」页创建一个 key。
4. 客户端把 `base_url` 填成 `http://<飞牛IP>:3065/v1`（或配置的 `api_port`），key 填上一步生成的。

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
- `.sc` 默认只放行 `3065/tcp`；若把某个端口改成其他值，需在 fnOS 防火墙中放行对应端口。
- 上游为 AGPL-3.0，本包只重新组织目录、不修改代码，许可证原文随包附带在 `LICENSE`。

## 排障

```bash
cat /vol1/@appdata/agent2api/agent2api.log      # 启动日志与退出原因
cat /vol1/@appdata/agent2api/ports.conf         # 实际持久化的端口
curl -s http://127.0.0.1:3065/health            # 就绪检查（改成你的端口）
```

想验证二进制与端口配置，可手动触发仓库里的 `Debug Agent2API` 工作流：它会在 Ubuntu 中按安装包环境启动，并检查实际监听端口。
