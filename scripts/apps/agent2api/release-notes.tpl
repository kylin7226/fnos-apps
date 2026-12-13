自动构建的 fnOS 安装包

- 基于 [Agent2API ${VERSION}](https://github.com/aimod-cc/Agent2API/releases/tag/v${VERSION})
- 打包方案直接基于 [shuangji66/buildbot](https://github.com/shuangji66/buildbot) 的 Agent2API 模板
- **两个端口都可在界面配置**：原「端口」`port` 默认 `${DEFAULT_PORT}`（Web/API 共用网关）；新增「管理面板端口」`panel_port` 默认 3066（上游 `AGENT2API_PANEL_PORT`）${REVISION_NOTE}
- 默认 API `http://飞牛IP:${DEFAULT_PORT}/v1`，管理面板 `http://飞牛IP:3066`；两者相同则共用
- 安装引导与应用中心「设置」均可修改；保存后写入 `ports.conf` 并立即重启生效
- 上游为 **AGPL-3.0**，本包只重新组织目录、不修改代码，许可证原文随包附带（`LICENSE`），源码见[上游仓库](https://github.com/aimod-cc/Agent2API)
${CHANGELOG}

**下载**:
- [${FILE_PREFIX}_${FPK_VERSION}_x86.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_x86.fpk)
- [${FILE_PREFIX}_${FPK_VERSION}_arm.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_arm.fpk)
