# Changelog

## 3.6.9-r5

- **面板端口跟随修复**：真机验证 fnOS 对 compose 的变量替换带 `wizard_` 前缀（`${wizard_panel_port}` 生效、`${panel_port}` 回落默认）。容器侧端口恢复用 `${wizard_panel_port:-3066}`，设置页改管理面板端口后，容器内监听与宿主机绑定同步变化
- 保持 2 条映射：`${TRIM_SERVICE_PORT}:${wizard_panel_port:-3066}`（桌面入口 3066 → 面板）与 `${wizard_port:-3065}:${wizard_port:-3065}`（API 网关）

## 3.6.9-r4

- **端口映射精简为 2 条**：删除重复声明的面板映射（`${panel_port}:${panel_port}`），只保留 `${TRIM_SERVICE_PORT}:${panel_port}`（宿主机 3066 → 容器面板端口）与 `${port}:${port}`（网关）。此前容器出现 3 条映射（63065、3066→63066、63066）

## 3.6.9-r3

- **修复向导变量名**：对照上游官方 docker-compose.yml，compose 变量替换用的变量名就是 wizard 的 field 名（`port` / `panel_port`），不带 `wizard_` 前缀。此前写的 `${wizard_port}` / `${wizard_panel_port}` 取不到值、一直回落默认 3065/3066
- 对齐官方 compose：补 `stop_grace_period: 65s`（优雅停机宽限）

## 3.6.9-r2

- **内外端口一致**：容器内监听端口改为与宿主机映射端口相同（`AGENT2API_PROXY_PORT`/`AGENT2API_PANEL_PORT` 与 `ports` 取同一向导变量），界面上改端口后容器内监听同步变化
- 移除原生（native）版本 `agent2api`，本仓库只保留 Docker 模式

## 3.6.9-r1

- **修复管理面板端口不生效**：compose 的面板映射从 `${TRIM_SERVICE_PORT}`（来自 manifest 固定 3066，不随界面变化）改为 `${wizard_panel_port:-3066}`，设置页改面板端口后重建容器即生效
- `${TRIM_SERVICE_PORT}:3066` 保留为兜底条目（满足静态检查并保证桌面入口端口有映射）

## 3.6.9

- Docker 模式首发：载荷为 compose（镜像 `aimodcc/agent2api`），安装引导与设置页提供两个端口——Web/API 网关端口（默认 3065）与管理面板端口（默认 3066），经向导变量注入 compose 的 ports 映射
