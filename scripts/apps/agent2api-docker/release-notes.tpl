自动构建的 fnOS 安装包（Docker 模式，镜像来自 [Docker Hub](https://hub.docker.com/r/aimodcc/agent2api)）

- 基于 [Agent2API ${VERSION}](https://github.com/aimod-cc/Agent2API/releases/tag/v${VERSION})
- 默认端口: ${DEFAULT_PORT}${REVISION_NOTE}
- 安装引导与应用中心「设置」可配置两个端口：Web/API 共用网关端口（默认 3065）与管理面板端口（默认 3066）
- 上游为 **AGPL-3.0**，源码见[上游仓库](https://github.com/aimod-cc/Agent2API)
${CHANGELOG}

**下载**:
- [${FILE_PREFIX}_${FPK_VERSION}_x86.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_x86.fpk)
- [${FILE_PREFIX}_${FPK_VERSION}_arm.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_arm.fpk)
