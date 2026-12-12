自动构建的 fnOS 安装包

- 基于 [Agent2API ${VERSION}](https://github.com/aimod-cc/Agent2API/releases/tag/v${VERSION})
- **API 端口 `${DEFAULT_PORT}`**（上游默认 3065，本包只改端口号，其余与上游一致）${REVISION_NOTE}
- 打包参照 [shuangji66/buildbot](https://github.com/shuangji66/buildbot)：安装向导与应用中心「设置」均可修改 API 端口
- 面板 `http://飞牛IP:${DEFAULT_PORT}`；客户端 base_url 填 `http://飞牛IP:${DEFAULT_PORT}/v1`
- 连通性自检: `curl http://127.0.0.1:${DEFAULT_PORT}/health`
- 上游为 **AGPL-3.0**，本包只重新组织目录、不修改代码，许可证原文随包附带（`LICENSE`），源码见[上游仓库](https://github.com/aimod-cc/Agent2API)
${CHANGELOG}

**下载**:
- [${FILE_PREFIX}_${FPK_VERSION}_x86.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_x86.fpk)
- [${FILE_PREFIX}_${FPK_VERSION}_arm.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_arm.fpk)
