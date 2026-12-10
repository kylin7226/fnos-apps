# 任务：审查一个应用的打包质量

---

请对照 `docs/conventions.md` 与 `AGENTS.md` 第 3 节，审查应用 **<slug>**，逐项给出「通过 / 有问题 + 怎么改」。

检查项：

**结构与元数据**
- [ ] `apps/<slug>/fnos/` 里没有多余文件（文档、测试、临时文件都会进安装包）
- [ ] 没有敏感文件（`.env`、私钥、`*.pem`、`*.key`）、符号链接、`.DS_Store`
- [ ] `manifest` 的 `appname` 与目录名一致；`version` 是 `0.0.0`；`checksum` 为空；`desc` 不是 TODO
- [ ] `desktop_applaunchname` 与 `ui/config` 的键名一致
- [ ] 三处端口一致（manifest / ui/config / .sc）
- [ ] 图标：`ICON.PNG` 64×64、`ICON_256.PNG` 256×256、`ui/images/64.png` 存在

**生命周期**
- [ ] 启动脚本最后一行是 `exec`
- [ ] `SERVICE_COMMAND` 路径与载荷实际布局一致
- [ ] 没有 `pkill -f`
- [ ] 用户数据写在 `TRIM_PKGVAR`，没写到 `target/` 或 `etc/`
- [ ] 若重写了 `service_postupgrade`，逻辑是否幂等

**Docker 专属**
- [ ] 没有 `env_file`
- [ ] 向导变量用 `${wizard_xxx:-默认值}` 写在 `environment` 里
- [ ] 镜像 tag 用 `${VERSION}`
- [ ] 端口用 `${TRIM_SERVICE_PORT}`
- [ ] 数据卷用 `${TRIM_PKGVAR:?}/...`（`:?` 防止变量为空时挂到根目录）
- [ ] `config/resource` 有 `docker-project`
- [ ] 没有多余的 `cmd/main` 覆盖

**构建合约**
- [ ] `get-latest-version.sh` 有错误处理，失败时非 0 退出
- [ ] `build.sh` 用 `dl` 而非裸 curl
- [ ] 双架构变量用 `fnos_arch_vars`，没有硬编码 amd64
- [ ] 有「二进制是否存在且够大」的校验
- [ ] `build.sh` 解包上游归档时没有加 `tar -P` / `--absolute-names` 这类放宽选项（默认行为会拒绝绝对路径与 `..`，别关掉）
- [ ] 最终 `.fpk` 通过了 `scripts/verify-fpk.sh`（含归档安全审计）

**收尾**
- [ ] `CHANGELOG.md` 有对应条目
- [ ] 端口已在 `docs/conventions.md` 登记

最后按严重程度排序输出问题清单：会导致装不上 / 会导致数据丢失 / 会导致行为异常 / 风格问题。
