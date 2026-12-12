# Changelog

## 3.6.8

- 首次打包，基于上游 3.6.8
- **两个端口**：管理面板 **3066**（安装向导里可改，桌面图标走这个），API 网关 **63065**（固定）。
  上游默认把面板和 API 挤在 3065 一个端口上按路径区分，本包把 API 改成 63065 并拆出面板端口
- **修正：装完服务不起、桌面无图标**。中间走过两版弯路，根因记在这里免得再犯：
  - r1 把 `${wizard_panel_port}` 写进了 `manifest.service_port`。这个字段系统要拿来做启动前
    端口占用检查，**只认纯数字**，带变量就解析失败 → 服务起不来
  - 同时安装向导里用了 `type: "text"`。这个类型本身是支持的（Octop 就用它），但只有**全新安装**
    才会走 `wizard/install`，升级安装不弹窗 → 变量没值 → `ui/config` 的 `port` 替换不出来 →
    桌面入口不生成
  - r2 改成固定双端口，能跑，但把「面板端口可配置」这个需求丢了
  - 现在按 `langbot-app/LangBot` 的 fnOS 打包写法：`service_port` 固定 3066，`ui/config` 的
    `port` 用 `${wizard_panel_port}`，`service_postinst` 把选中的值落盘到
    `${TRIM_PKGVAR}/panel_port` 供启动脚本读取
- 关闭登录验证码（`AGENT2API_CAPTCHA_ENABLED=0`），避免 NAS 上取不到验证码图导致无法登录
- 关闭面板的一键更新入口（`AGENT2API_SELF_UPDATE=0`、`AGENT2API_SYSTEMD_UPDATE=0`），
  它走 systemd 或改写程序目录，fnOS 上必然失败
- 数据目录固定在 `${TRIM_PKGVAR}/data`，卸载不丢；日志显式指到
  `${TRIM_PKGVAR}/logs/server.log`，启动时把两个端口与路径打进 fnOS 日志
- 按官方 systemd 单元抬 `LimitNOFILE` 到 65535，避免并发上来后「打开的文件过多」
- **安装前请先卸载旧版**，否则不会弹安装向导，面板端口拿不到值
