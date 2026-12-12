# Changelog

## 3.6.8

- 首次打包，基于上游 3.6.8
- **端口拆成两个**：管理面板 3066（桌面图标走这个），API 网关 63065（上游默认 3065）。
  上游用 `AGENT2API_PANEL_PORT` 把管理面拆到独立端口，主端口只服务 `/v1/*`
- **修正：装完服务不起、桌面无图标**。上一版在 `manifest.service_port` 与 `ui/config` 的
  `port` 里用了 `${wizard_panel_port}` 想让用户装的时候选面板端口，但 fnOS 不替换这两处的
  向导变量，包里带的就是字面量——`service_port` 解析失败导致服务起不来，`ui/config` 的
  `port` 非法导致桌面入口不生成。改为固定端口，面板端口从 `TRIM_SERVICE_PORT` 取，
  保证「端口检查 / 实际监听 / 桌面入口」三处同源
- 关闭登录验证码（`AGENT2API_CAPTCHA_ENABLED=0`），避免 NAS 上取不到验证码图导致无法登录
- 关闭面板的一键更新入口（`AGENT2API_SELF_UPDATE=0`、`AGENT2API_SYSTEMD_UPDATE=0`），
  它走 systemd 或改写程序目录，fnOS 上必然失败
- 数据目录固定在 `${TRIM_PKGVAR}/data`，卸载不丢；日志显式指到
  `${TRIM_PKGVAR}/logs/server.log`，启动时把端口与路径打进 fnOS 日志
- 按官方 systemd 单元抬 `LimitNOFILE` 到 65535，避免并发上来后「打开的文件过多」
