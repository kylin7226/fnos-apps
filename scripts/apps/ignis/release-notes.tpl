自动构建的 fnOS 安装包（Docker 模式，镜像来自 [Docker Hub](https://hub.docker.com/r/nobbe/ignis)）

- 基于 Ignis ${VERSION}（[上游仓库](https://github.com/Nystik-gh/ignis) / [发布记录](https://github.com/Nystik-gh/ignis/releases)）
- 默认端口: ${DEFAULT_PORT}${REVISION_NOTE}
- 安装引导与应用中心「设置」可配置访问端口（默认 59181）；PUID/PGID 固定 1000:1000
- 首次启动会从 Obsidian 官方源下载程序，约 1-2 分钟
- **安全**：Ignis 无内置认证且要求 HTTPS；请经反向代理开启 HTTPS 并前置认证后访问
- 上游为 **AGPL-3.0**
${CHANGELOG}

**下载**:
- [${FILE_PREFIX}_${FPK_VERSION}_x86.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_x86.fpk)
- [${FILE_PREFIX}_${FPK_VERSION}_arm.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_arm.fpk)
