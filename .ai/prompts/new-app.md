# 任务：新增一个应用

复制下面的提示词，替换尖括号内容。

---

我要在本仓库新增应用 **<应用名>**（slug: `<slug>`，端口 `<端口>`）。

上游信息：
- 项目地址：<https://github.com/owner/repo>
- 产物形态：<GitHub Release 的 tar.gz / .deb / 官方 Docker 镜像>
- 我判断的打包模式：<原生 / Docker / 你帮我判断>

请按以下步骤做，每步完成后简要说明你改了什么：

1. 判断打包模式并说明理由（参照 `docs/adding-an-app.md` 第 0 节的表格）
2. 运行 `./scripts/new-app.sh <slug> "<显示名>" <端口> [native|docker]`
3. 填写 `apps/<slug>/fnos/manifest`（`version` 保持 0.0.0，`checksum` 留空，`desc` 写成完整一句话）
4. 实现 `scripts/apps/<slug>/get-latest-version.sh`，用 `scripts/lib/gh-api.sh` 里的 `gh_latest_tag` 或 `dockerhub_latest_tag`
5. 实现 `scripts/apps/<slug>/build.sh`：用 `fnos_arch_vars` 处理双架构，用 `dl` 下载（不要用裸 curl），最后 `pack_app_tgz`
6. 原生模式补 `bin/<slug>-server`（**最后一行必须 `exec`**）；Docker 模式补 compose（**不能有 env_file，向导变量用 `${wizard_xxx:-默认值}`**）
7. 在 `docs/conventions.md` 的端口表里登记
8. 跑 `bash scripts/static-check.sh <slug>` 和 `bash scripts/build-app.sh <slug>`，把输出贴给我

约束：不要修改 `shared/cmd/`，不要在 `apps/<slug>/fnos/` 里放文档。遇到需要改共享框架才能实现的需求，先告诉我再动手。
