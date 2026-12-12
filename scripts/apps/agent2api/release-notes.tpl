自动构建的 fnOS 安装包

- 基于 [Agent2API ${VERSION}](https://github.com/aimod-cc/Agent2API/releases/tag/v${VERSION})
- **两个端口**：API 网关固定 `${DEFAULT_PORT}`（上游默认 3065），管理面板在安装时自选（默认 3066）${REVISION_NOTE}
- 客户端 base_url 填 `http://飞牛IP:${DEFAULT_PORT}/v1`；面板在 `http://飞牛IP:<安装时选的面板端口>`
- 连通性自检: `curl http://127.0.0.1:${DEFAULT_PORT}/health`
- 上游为 **AGPL-3.0**，本包只重新组织目录、不修改代码，许可证原文随包附带（`LICENSE`），源码见[上游仓库](https://github.com/aimod-cc/Agent2API)
${CHANGELOG}

**下载**:
- [${FILE_PREFIX}_${FPK_VERSION}_x86.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_x86.fpk)
- [${FILE_PREFIX}_${FPK_VERSION}_arm.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_arm.fpk)
