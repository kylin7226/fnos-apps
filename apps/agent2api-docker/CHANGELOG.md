# Changelog

## 3.6.9-r1

- **修复管理面板端口不生效**：compose 的面板映射从 `${TRIM_SERVICE_PORT}`（来自 manifest 固定 3066，不随界面变化）改为 `${wizard_panel_port:-3066}`，设置页改面板端口后重建容器即生效
- `${TRIM_SERVICE_PORT}:3066` 保留为兜底条目（满足静态检查并保证桌面入口端口有映射）

## 3.6.9

- Docker 模式首发：载荷为 compose（镜像 `aimodcc/agent2api`），安装引导与设置页提供两个端口——Web/API 网关端口（默认 3065）与管理面板端口（默认 3066），经向导变量注入 compose 的 ports 映射
