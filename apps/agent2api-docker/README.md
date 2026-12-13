# Agent2API (Docker)

本地 AI 路由网关的 Docker 模式打包：载荷为 `docker-compose.yaml`（仅几十 KB），容器镜像由 fnOS 在安装时从 Docker Hub 拉取（`aimodcc/agent2api`）。

- 上游项目：[aimod-cc/Agent2API](https://github.com/aimod-cc/Agent2API)（AGPL-3.0）
- 与原生版 `agent2api` 是**两个独立应用**（`appname` 不同），可同时安装

## 配置界面（两个端口）

安装引导（`wizard/install`）和应用中心「设置」（`wizard/config`）均包含两个端口输入框：

| 字段 | 界面标签 | 默认值 | 宿主机:容器映射 | 上游环境变量 |
|---|---|---|---|---|
| `port` | 端口 | `3065` | `${port}:${port}` | `AGENT2API_PROXY_PORT`（Web/API 网关） |
| `panel_port` | 管理面板端口 | `3066` | `${panel_port}:${panel_port}` | `AGENT2API_PANEL_PORT`（管理面板） |

- **内外端口一致**：容器内监听端口与宿主机映射端口取同一个向导变量，界面上填多少，容器内就监听多少。
- 两个值**不同**时（默认）：`3065` 提供 `/v1` API，`3066` 提供管理面板和 `/api/*`。
- 两个值**相同**时：两条 `ports` 映射到同一宿主机端口，Docker 接受重复绑定，面板与 `/v1` 共用该端口。
- 修改设置保存后 fnOS 重建容器，新端口立即生效（向导变量在容器创建前注入 compose，无需 `ports.conf`）。
- compose 变量替换用的变量名就是 wizard 的 field 名（`port` / `panel_port`，不带 `wizard_` 前缀，与上游官方 compose 一致）。
- compose 里保留 `${TRIM_SERVICE_PORT}:${panel_port:-3066}` 兜底条目（`manifest.service_port` 固定 3066，供桌面入口与启动前端口检查使用）。

## 首次使用

1. 打开 `http://<飞牛IP>:3066`（或配置的 `panel_port`），注册管理员账号。
2. 进「插件」页安装需要的 provider 插件，再在「账号」页登录各家客户端。
3. 在「网关密钥」页创建一个 key。
4. 客户端把 `base_url` 填成 `http://<飞牛IP>:3065/v1`（或配置的 `port`），key 填上一步生成的。

## 数据与日志

| 内容 | 位置 |
|---|---|
| 数据库、账号、密钥 | 容器卷 `${TRIM_PKGVAR}/data`（卸载保留） |
| 应用文件共享目录 | `应用文件/agent2api-docker` |

## 打包说明

- 版本探测走 Docker Hub tag API（只取 `X.Y.Z`，跳过 `latest`/`beta`），compose 里的 `${VERSION}` 构建时替换。
- 登录验证码（`AGENT2API_CAPTCHA_ENABLED=0`）默认关闭：它依赖外部服务，NAS 上多半出不来图，会卡住登录。
- `.sc` 默认放行 `3065/tcp` 与 `3066/tcp`；自定义其他端口时需在 fnOS 防火墙中放行对应端口。
- 上游为 AGPL-3.0。

## 排障

```bash
docker ps --filter name=agent2api-docker          # 容器状态
docker logs agent2api-docker                      # 容器日志
curl -s http://127.0.0.1:3065/health              # 网关健康检查
curl -s http://127.0.0.1:3066/health              # 面板健康检查
```
