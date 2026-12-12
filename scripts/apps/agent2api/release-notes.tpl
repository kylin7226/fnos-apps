自动构建的 fnOS 安装包

- 基于 [Agent2API ${VERSION}](https://github.com/aimod-cc/Agent2API/releases/tag/v${VERSION})
- 默认端口: ${DEFAULT_PORT}（**上游默认 3065，本包已改为 ${DEFAULT_PORT}**）${REVISION_NOTE}
- 装好后打开 `http://飞牛IP:${DEFAULT_PORT}` 进入面板，首次访问需注册管理员账号；之后在「网关密钥」页建 key
- 连通性自检: `curl http://127.0.0.1:${DEFAULT_PORT}/health`
- 上游为 **AGPL-3.0**，本包只重新组织目录、不修改代码，许可证原文随包附带（`LICENSE`），源码见[上游仓库](https://github.com/aimod-cc/Agent2API)
${CHANGELOG}

**下载**:
- [${FILE_PREFIX}_${FPK_VERSION}_x86.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_x86.fpk)
- [${FILE_PREFIX}_${FPK_VERSION}_arm.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_arm.fpk)
