# 任务：排查应用启动失败

---

应用 **<slug>** 装上了但起不来。现象：<一句话描述，例如「点图标转圈后提示服务未响应」/「应用中心显示已停止」>。

请按以下顺序排查，每步告诉我你的判断依据：

1. 读 `apps/<slug>/fnos/cmd/service-setup`，确认 `SERVICE_COMMAND` 指向的路径在载荷里真实存在（载荷解压后落在 `$TRIM_APPDEST`）
2. 读 `apps/<slug>/fnos/bin/<slug>-server`，确认最后一行是 `exec`。不是的话 PID 会记成包装脚本，停止时杀不掉真进程
3. 检查启动脚本有没有依赖不在标准 PATH 里的命令（fnOS 启动进程时不传 PATH，`common` 只导出 `/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin`）
4. 检查 `config/privilege`：媒体类应用是否缺 `video`、`render` 组
5. 检查三处端口是否一致：`manifest.service_port` / `ui/config` 的 `port` / `<slug>.sc` 的 `src.ports`
6. Docker 模式额外检查：
   - compose 是否声明了 `container_name`（共享框架靠它查状态）
   - `config/resource` 里有没有 `docker-project`
   - 是否误用了 `env_file` 或 `.env`
7. 用 `bash scripts/static-check.sh <slug>` 兜一遍低级错误

如果需要我提供日志，请明确告诉我日志路径（原生是 `${TRIM_PKGVAR}/<appname>.log`，Docker 是 `docker logs <container_name>`）。

最后给出结论：是打包问题、配置问题还是上游本身的问题，以及最小修复方案。
