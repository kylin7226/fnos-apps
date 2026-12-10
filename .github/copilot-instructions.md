# Copilot 指令

这是一个 fnOS 应用打包仓库：纯 Bash，把第三方应用重新打包成 `.fpk`。

修改代码前请阅读 [AGENTS.md](../AGENTS.md)，其中第 3 节列出的硬性约束不可违反。

最关键的五条：

1. `apps/<slug>/fnos/bin/*-server` 最后一行必须是 `exec`
2. 禁止 `pkill -f`，用 `pkill -x`
3. 用户数据只能写 `$TRIM_PKGVAR`（卸载时只有它和 `shares/` 会保留）
4. Docker 应用不要写 `cmd/main`，共享框架已自动识别；向导变量只能写在 compose 的 `environment` 里
5. `apps/<slug>/fnos/` 里不要放 `.env`、私钥、`*.pem`、`*.key`，也不要放符号链接——这些都会原样进安装包

修改 `shared/cmd/` 或 `scripts/build-fpk.sh` 后，务必运行 `bash scripts/test-lifecycle.sh`。
