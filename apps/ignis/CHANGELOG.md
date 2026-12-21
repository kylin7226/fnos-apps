# Changelog

## 0.9.1

- 首发：Docker 模式打包，镜像 `nobbe/ignis`，x86 + arm 双架构
- 访问端口 `port`（默认 59181），宿主机映射 / 容器监听 / 桌面入口三处同步
- `PUID`/`PGID` 固定 1000:1000；三个数据目录（vaults / data / obsidian-app）放在 `TRIM_PKGVAR` 并暴露为共享文件夹
- README 说明 Ignis 无内置认证且要求 HTTPS，附 Caddy / Nginx 反代 + 认证方案；`WS_ORIGINS` 保持 unset
