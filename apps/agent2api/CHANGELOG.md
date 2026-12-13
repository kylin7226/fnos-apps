# Changelog

## 3.6.9-r3

- **修复桌面图标不显示**：`ui/config` 的 `port` 从 `${panel_port}` 改回固定数字 `3066`（与 `manifest.service_port` 一致）。部分设备上 fnOS 不替换 `ui/config` 里的向导变量，`port` 非法导致桌面入口不生成
- 端口配置不受影响：安装引导/设置页仍可改 `port` 与 `panel_port`，经 `ports.conf` 持久化生效；桌面入口固定打开 3066（改过面板端口后桌面图标打开的是默认 3066，需按新端口访问）
- README 新增 HTTPS 方案：上游不内置 TLS，推荐 Nginx 反代终结 TLS（含 SSE `/api/panel/events` 关缓冲与 gzip 的参考配置）

## 3.6.9-r2

- **管理面板与 Web/API 端口均可配置**：保留原 `port`（标签「端口」，默认 3065）作为 Web/API 共用网关；新增 `panel_port`（标签「管理面板端口」，默认 3066）对应上游 `AGENT2API_PANEL_PORT`
- 默认拆分为 API 3065 + 面板 3066；两者改成相同值时自动共用，保持 buildbot/上游单端口行为
- 桌面图标跟随 `panel_port`；`.sc` 默认放行 3065/3066
- 两个端口写入 `ports.conf`，设置保存后立即重启，启动时读取并导出 `AGENT2API_PROXY_PORT` / `AGENT2API_PANEL_PORT`

## 3.6.9

- **按最新原始需求重置**：打包方案直接基于 `shuangji66/buildbot` 的 `fnpack/Agent2API`
- **原有配置界面不变**：保留 `port`（标签「端口」，`initValue: "3065"`）
- **新增 API 端口配置**：`api_port`（标签「API 端口」，`initValue: "3065"`），安装引导与设置页均有
- 两个端口相同时保持 buildbot/上游单端口行为；不同时分别导出 `AGENT2API_PANEL_PORT` 与 `AGENT2API_PROXY_PORT`
- **端口生效方式**：向导变量 → `ports.conf` 持久化 → 启动包装读取并导出；设置保存后立即重启
- 移除此前 63065 相关设定，全部恢复为 3065

## 3.6.8-r7

- **两个端口都进配置界面**：安装引导（`wizard/install`）与应用中心「设置」（`wizard/config`）
  各提供两个输入框——管理面板端口（默认 3065，字段 `port`）与 API 端口（默认 63065，字段 `api_port`）
- 启动包装按向导变量取值：`AGENT2API_PANEL_PORT=${port}`、`AGENT2API_PROXY_PORT=${api_port}`，
  取不到时回退 3065 / 63065
- 其余与 r6 一致：`manifest.service_port=3065` + `checkport=false`、`ui/config` 的 `port=${port}`、
  `.sc` 声明 `3065/tcp,63065/tcp`

## 3.6.8-r6

- **双端口**（照 [shuangji66/buildbot](https://github.com/shuangji66/buildbot) 的 `fnpack/Agent2API` 模板）：
  API 网关 `AGENT2API_PROXY_PORT` **写死 63065**（上游默认 3065，本包只改这个端口号）；
  管理面板 `AGENT2API_PANEL_PORT` 走安装向导（`wizard/install` + `wizard/config`，字段 `port`，默认 3065），
  应用中心「设置」按钮弹出配置界面改面板端口
- 面板设独立端口后，主端口 63065 只服务 `/v1/*`，面板在面板端口提供 `/` 与 `/api/*`（上游行为）
- `manifest.service_port=3065` + `checkport=false`、`ui/config` 的 `port=${port}`、
  `.sc` 声明 `3065/tcp,63065/tcp` —— 与 buildbot 模板一致
- 其余配置（数据目录、验证码、UI 目录等）与上游一致，不改

## 3.6.8

- 首次打包，基于上游 3.6.8
- **只改端口**：上游默认 3065，本包改为 **63065**。单端口，面板 `/`、API `/v1`、
  手机版 `/m`、健康检查 `/health` 都在这个端口上按路径区分，与上游形态完全一致
- **修正：装完服务不起、桌面无图标**。走过三版弯路，根因记录在此：
  - r1 把 `${wizard_panel_port}` 写进了 `manifest.service_port`。这个字段系统要拿来做
    启动前端口占用检查，**只认纯数字**，带变量直接解析失败 → 服务起不来
  - r2 改成固定双端口，能跑，但把「面板端口可配」这个需求丢了一半
  - r3 照 `langbot-app/LangBot` 的写法把 `ui/config` 的 `port` 改成 `${wizard_panel_port}`，
    向导确实弹出来了，但桌面图标仍然没生成——说明 `ui/config` 的向导变量在部分设备上
    同样不被替换
  - 现在回到**只改端口号**：三处端口都是固定数字 63065，无向导、无第二个端口，
    结构与 `apps/certimate` 完全同构
- 已用 `Debug Agent2API` 工作流在 Ubuntu 24.04（与 fnOS 的 Debian 12 同代）实测：
  二进制按安装包的完整环境变量启动，2 秒后 `/health` 返回 200。所以起不来不是二进制的问题
- 关闭登录验证码（`AGENT2API_CAPTCHA_ENABLED=0`），避免 NAS 上取不到验证码图导致无法登录
- 数据目录固定在 `${TRIM_PKGVAR}/data`，卸载不丢
