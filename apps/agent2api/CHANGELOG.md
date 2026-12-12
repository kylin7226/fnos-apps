# Changelog

## 3.6.8-r5

- **打包参照 [shuangji66/buildbot](https://github.com/shuangji66/buildbot) 的 Agent2API 模板**：
  恢复安装向导（`wizard/install` + `wizard/config` 两份，字段 `port`，默认 63065），
  应用中心「设置」按钮可弹出配置界面修改 API 端口
- **只改 API 端口**：上游默认 3065，本包改为 **63065**。面板与 API 共用这一个端口，
  按路径区分（`/` 面板、`/v1` API、`/m` 手机版、`/health` 健康检查），其余与上游一致
- 启动脚本按 `${port}`（向导变量，与 buildbot 的 `cmd/main` 同构）→
  `${TRIM_SERVICE_PORT}`（manifest）→ 63065 的顺序取端口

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
