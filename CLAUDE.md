# CLAUDE.md

本文件给 Claude Code 使用。完整项目知识库在 [AGENTS.md](AGENTS.md)，**开工前先读它**，尤其是第 3 节「硬性约束」。

## 常用命令

```bash
# 本地一键构建（探版本 → 组装 → 打包 → 校验）
./scripts/build-app.sh <slug> [版本] [--arch x86|arm]

# 新增应用
./scripts/new-app.sh <slug> "<显示名>" <端口> [native|docker]

# 校验阶梯
bash scripts/static-check.sh [slug]     # L1 静态，~1s
bash scripts/test-lifecycle.sh          # 框架行为，~15s
bash scripts/verify-fpk.sh dist/*.fpk   # L2 产物
bash scripts/test-verify-fpk.sh        # 校验器自身的回归（改 verify-fpk.sh 后必跑）

# 生成应用目录
bash scripts/ci/generate-catalog.sh
```

## 改代码前必须知道的五件事

1. 应用分两半：`apps/<slug>/fnos/`（装什么）+ `scripts/apps/<slug>/`（怎么拿到）
2. `shared/cmd/*` 会被 `apps/<slug>/fnos/cmd/*` **覆盖**，应用只写差异
3. 启动脚本必须 `exec`；禁止 `pkill -f`；用户数据只能写 `TRIM_PKGVAR`
4. `apps/<slug>/fnos/` 里的东西原样进安装包：不放敏感文件、不放符号链接
5. 改动 `shared/`、`scripts/build-fpk.sh`、`scripts/lib/`、`scripts/ci/` 会触发**全量**重建

## 提交

```
<类型>: <一句话>     # feat | fix | chore | docs | refactor
```
