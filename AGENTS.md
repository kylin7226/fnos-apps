# AGENTS.md — 项目知识库

给 AI 助手（以及三个月后的自己）的项目上下文。**动手改代码前必须读完第 3 节的硬性约束。**

---

## 1. 这个项目在做什么

把第三方自托管应用重新打包成 fnOS（飞牛 NAS）能安装的 `.fpk`。

纯 Bash。不编译、不构建上游源码，只下载上游官方产物，重新组织目录，补上 fnOS 需要的元数据和生命周期脚本。

```
上游 Release/Docker 镜像
      │  scripts/apps/<slug>/build.sh      下载 + 组装
      ▼
    app.tgz                               载荷
      │  scripts/build-fpk.sh              叠加共享框架 + 写 manifest
      ▼
    .fpk  →  GitHub Releases  →  apps.json  →  用户安装
```

---

## 2. 心智模型：每个应用由两半组成

这是理解全仓库最重要的一件事。一个应用 = **「装什么」+「怎么拿到」**，分别放在两个目录：

| 目录 | 回答的问题 | 谁读它 |
|------|-----------|--------|
| `apps/<slug>/fnos/` | 安装包里装什么（manifest、脚本、配置、图标） | fnOS 系统 |
| `scripts/apps/<slug>/` | 怎么从上游拿到产物（版本探测、下载、组装） | CI 与本地构建 |

**两者必须同时存在**，缺一个 CI 就不会构建它。

仓库根目录还有两个**自动生成**的清单，不要手改：

| 文件 | 消费者 | 生成脚本 |
|------|--------|----------|
| `apps.json` | 网页 / 脚本 / 外部目录 | `scripts/ci/generate-catalog.sh` |
| `moo.json` | Moo 应用中心（第三方应用源） | `scripts/ci/generate-moo-json.py` |

两者的数据源都是 manifest + meta.env + GitHub Releases。`moo.json` 遵循
[Moo 应用源协议](https://github.com/Blue-Mink/moo/blob/main/docs/Moo应用源协议.md)：分类只能取它的 13 类固定清单，
版本号必须与包内 manifest 一致，`releases` 的包直链/sha256 来自 Release 资产。

### 纳入外部 fpk：先判断走哪条路

本仓库是「工厂」，别人的 `.fpk` 是「成品」。纳入前先看对方**有没有可复用的构建配方**
（类似我们的 `apps/<slug>/` + `scripts/apps/<slug>/`），按结果走三条路之一：

| 对方情况 | 走哪条路 | 做法 |
|---------|---------|------|
| 有配方，许可证兼容（MIT / BSD / Apache） | **移植配方** | `new-app.sh` 建骨架，参考它的 manifest 字段与启动参数，但按我们的 `shared/cmd` 框架独立重写脚本 |
| 只有成品 `.fpk`，没有配方 | **拆包取原料** | 先 `verify-fpk.sh` 验成品，取出 `app.tgz` 当载荷；照它的 `cmd/service-setup` 重写我们的 `SERVICE_COMMAND`。这条路**没有自动版本跟进** |
| 上游自己把 fnOS 包做好了（如 `TencentCloud/Octop`、`madrays/trackferry`） | **登记成品** | 见下一小节 |

**不要直接把 `.fpk` 拷进仓库**：`dist/`、`*.fpk` 都在 `.gitignore`，且 CI 会按配方重建覆盖它。

**许可证红线**：本项目是 MIT。很多应用库（如 `conversun/fnos-apps`）是 GPL-3.0——
可以参考 manifest 字段、端口、启动参数这类**事实信息**，但不能复制它的 `cmd/` 脚本与打包器实现。
复制别人的实现 = 违反许可证。（Certimate 就是照这条从 GPL 项目独立重写过来的。）

### 登记成品：外部应用清单

上游自带 fnOS 包时**不要移植配方重打包**——会丢掉上游专门处理过的东西
（架构绑定的 site-packages、依赖声明、beta 版本号映射）。这类应用登记在根目录的 `external-apps.json`：

- 清单**只写元数据与资产匹配规则**（repo、tag 前缀、版本换算、包名模板 → 架构）；
  版本、直链、sha256、体积由 `generate-moo-json.py` 从上游 Release 自动读取，不手填。
- 外部应用**只进 `moo.json`，不进 `apps.json`**（后者只列本仓库自己打的包）。
- 从上游 Release **直链下载**，不镜像到自己的 Release（省空间、自动跟进）。
- `update-catalog.yml` 每天定时刷新以跟进上游发版；push 不会触发，所以定时是必须的。

### 共享框架是「叠加」不是「继承」

`build-fpk.sh` 先把 `shared/cmd/*` 全部复制进包，再用 `apps/<slug>/fnos/cmd/*` 覆盖同名文件。

推论：**应用目录里只写和默认不一样的东西。** 原生应用通常只写一个 `service-setup`；Docker 应用一个 `cmd/` 文件都不用写。

---

## 3. 硬性约束（违反会出线上事故）

### 3.1 启动脚本必须 `exec`

`apps/<slug>/fnos/bin/<slug>-server` 的最后一行必须是 `exec ./binary ...`。

否则 PID 文件记录的是包装脚本，`stop` 只能杀掉它，真正的服务进程变成孤儿继续占端口。

### 3.2 禁止 `pkill -f`

`pkill -f <pattern>` 会匹配任何命令行里含该字符串的进程，包括应用中心自己。用 `pkill -x <进程名>` 精确匹配。

`static-check.sh` 会拦截。

### 3.3 用户数据只能写 `TRIM_PKGVAR`

卸载时系统删除 `target/`、`etc/`、`tmp/`、`home/`，**只保留 `var/` 和 `shares/`**。写错位置 = 用户数据丢失。

### 3.4 不要从继承值派生 PATH

`shared/cmd/common` 里硬编码了 `export PATH="/usr/local/sbin:..."`。

**不能**改成 `export PATH="${PATH}:/xxx"` —— bash 内置默认 PATH 末尾带 `.`，导出它等于把应用可写的数据目录放进守护进程的搜索路径。

需要额外目录时，在应用自己的 `service-setup` 里前置追加：`export PATH="/opt/x/bin:${PATH}"`。

### 3.5 Docker 应用的三条死规矩

fnOS 直接调 Docker API，不走 `docker compose` CLI：

1. `env_file:` 被完全忽略
2. 同目录 `.env` 不会自动加载
3. **容器在 `install_callback` 之前就创建了**

所以向导变量只能写在 compose 的 `environment` 里，用 `${wizard_xxx:-默认值}`。在 `service_postinst` 里改 compose 永远太晚。

### 3.6 `manifest.checksum` 必须是 `md5(app.tgz)`

由 `build-fpk.sh` 自动写入，**不要手填**，也不要在仓库里提交真实值（保持空）。

### 3.7 `appname` 发布后不可改

它是系统内的唯一标识。改了等于换一个应用，老用户无法升级。

### 3.8 端口：`service_port` 写死，`ui/config` 可以跟向导走

三处端口的关系：

| 位置 | 写什么 |
|------|--------|
| `manifest.service_port` | **一个固定数字**（应用的主端口 / 默认端口）。系统拿它做启动前端口占用检查，必须是纯数字 |
| `ui/config` 的 `port` | 固定数字，**或** `${wizard_xxx}`（桌面入口跟安装向导里选的值走） |
| `<slug>.sc` 的 `src.ports`/`dst.ports` | 固定数字，把应用真实监听的端口都列上；**不支持变量** |

**绝不能往 `manifest.service_port` 里写 `${wizard_xxx}` 或逗号列表**：`agent2api` 试过 `service_port = ${wizard_panel_port},63065`，装完服务直接起不来——端口检查解析不了这个值。

要做「安装时可改端口」的应用，照 `langbot-app/LangBot` 的 `packaging/fnos/` 抄：`service_port` 填默认端口，`ui/config` 的 `port` 填 `${wizard_xxx}`，`service_postinst` 里把向导值落盘给启动脚本读（启动阶段不保证还有 `wizard_*` 变量）。

`ui/config` 引用的向导字段**必须**在 `wizard/` 里定义过，否则不会有任何报错，桌面图标直接不生成。`static-check.sh` 会校验字段名。`.sc` 多声明端口只会给提示，因为应用暴露第二个端口是合法的（如 `agent2api` 的 API 63065）。

### 3.9 改动 `shared/` 会触发全量重建

CI 检测到 `shared/**`、`scripts/build-fpk.sh`、`scripts/lib/**`、`scripts/ci/**` 变动时，会重建**所有**应用。改这些文件前先跑 `scripts/test-lifecycle.sh`。

两个目录生成器（`generate-catalog.sh`、`generate-moo-json.py`）和它的测试已在 `build-apps.yml` 的 `paths` 里排除：
它们只产出清单，不影响安装包。**别把新加的构建相关脚本也加进这个排除名单**，否则改了打包逻辑不会重建。

### 3.10 安装包里不能带敏感文件和外来二进制

`apps/<slug>/fnos/` 里的东西会原样进安装包，`app.tgz` 里的东西会被解压到用户设备。因此：

- 不要放 `.env`、私钥、`*.pem`、`*.key`、`credentials`、`.git`、`.DS_Store`
- 不要放符号链接，也不要放设备节点 / FIFO——链接目标一旦是绝对路径或含 `..`，解压时就能写到安装目录外面
- 原生应用的所有 ELF 必须与 `manifest.platform` 同架构（含几十 KB 的小辅助程序）；不能混入 macOS Mach-O 或 Windows PE

上游 Release 包由 `build.sh` 下载后解包，是这条链路上最不可信的输入。`verify-fpk.sh` 会在解压前检查外层 `.fpk` 和内层 `app.tgz`：绝对路径、`..`、反斜杠、控制字符、越界的符号/硬链接、设备节点、重复成员、成员数与解压体积上限；预检不过就不解压。解压后再扫一遍敏感文件与二进制类型作为兜底。

**`static-check.sh` 在 L1 就会拦 `apps/<slug>/fnos` 与 `apps/<slug>/var` 下的敏感文件和符号链接**，别等下载完才在 L2 发现。

---

## 4. 目录速查

| 想改什么 | 去哪里 |
|---------|--------|
| 应用元数据（名称、端口、描述） | `apps/<slug>/fnos/manifest` |
| 启动命令、钩子 | `apps/<slug>/fnos/cmd/service-setup` |
| 原生启动包装 | `apps/<slug>/fnos/bin/<slug>-server` |
| 容器编排 | `apps/<slug>/fnos/docker/docker-compose.yaml` |
| 运行用户 / 附加组 | `apps/<slug>/fnos/config/privilege` |
| 数据共享 / Docker 项目 | `apps/<slug>/fnos/config/resource` |
| 桌面入口 | `apps/<slug>/fnos/ui/config` |
| 防火墙 | `apps/<slug>/fnos/<slug>.sc` |
| 版本探测逻辑 | `scripts/apps/<slug>/get-latest-version.sh` |
| 下载与组装 | `scripts/apps/<slug>/build.sh` |
| 发布说明模板 | `scripts/apps/<slug>/release-notes.tpl` |
| 打包逻辑（全体应用） | `scripts/build-fpk.sh` |
| 生命周期框架（全体应用） | `shared/cmd/common` |
| 生命周期入口分发 | `shared/cmd/main` |
| 版本标签策略 | `scripts/ci/resolve-release-tag.sh` |
| 应用目录生成 | `scripts/ci/generate-catalog.sh` |
| Moo 应用源生成 | `scripts/ci/generate-moo-json.py` |
| 外部应用清单（只登记不打包） | `external-apps.json` |
| CI 触发与矩阵 | `.github/workflows/build-apps.yml` |
| 单应用发布流水线 | `.github/workflows/reusable-build-app.yml` |

平台契约（manifest 字段、环境变量、钩子表、目录布局）见 [`docs/fnos-platform.md`](docs/fnos-platform.md)。**改 manifest 或 cmd 脚本前先查它。**

---

## 5. 常见任务配方

### 新增一个应用

```bash
./scripts/new-app.sh <slug> "<显示名>" <端口> [native|docker]
```

然后：

1. 放图标（64 / 256 / ui 64）
2. 填 `manifest` 的 `desc`
3. 实现 `get-latest-version.sh` 的上游地址（用 `gh_latest_tag` 或 `dockerhub_latest_tag`）
4. 实现 `build.sh` 的下载与组装（三种模板见 `docs/adding-an-app.md`）
5. 在 `docs/conventions.md` 的端口表登记
6. 验证：`static-check.sh` → `build-app.sh`

Docker 模式**不需要**写 `cmd/main`，共享框架会识别载荷里的 compose。

### 纳入一个外部应用（上游自己打好了 .fpk）

先按第 2 节的三条路径判断确认该走「登记成品」路，然后：

1. 在 `external-apps.json` 加一项：slug、显示名、描述、平台、端口、图标直链、分类
   （分类必须是 Moo 固定的 13 类之一）。
2. `upstream` 里写 `repo`、`tag_prefix`、`version_transform`、资产文件名模板
   （用 `{tag_version}` 占位）与「模板 → arch」映射。
3. 图标直链指向上游仓库的 raw 文件，先确认能访问（如 `curl -I` 返回 200）。
4. 验证：`python3 scripts/ci/generate-moo-json.py` → `python3 scripts/test-moo-versions.py`。
5. 提交后 CI 会自动刷新 `moo.json`。

### 外部应用的商店版本映射（`store_version`）

外部应用的商店版本必须与包内 `manifest` 的 `version` **逐字一致**，否则飞牛商店认为版本没变、老用户升级不了。
目前有两种换算方式，按上游发版习惯选：

| `version_transform` | 适用 | 行为 |
|---|---|---|
| `strict_semver` | 上游只发 `X.Y.Z`（如 TrackFerry） | 原样使用，但**拒绝**带预发布后缀的 tag |
| `pep440_beta_to_store` | 上游用 PEP 440 beta 号（如 Octop） | 把 beta 编进 patch：`1.0.3b11 → 1.0.311`，正式版 `1.0.3 → 1.0.400` |

**不要自作主张放宽规则**——上游拒绝的版本我们也要拒绝：

- `strict_semver` 下 `1.22.0-rc1` / `1.22.0b1` / `1.22` 一律拒绝：上游真要发预发布版时，
  包内 manifest 的版本写法可能和我们拼出来的不同，版本一旦对不上，升级判断就错。
- `pep440_beta_to_store` 只接受 `X.Y.Z` 与 `X.Y.ZbN`；rc / alpha / dev / post 一律拒绝。上游不会为它们产出安装包，
  我们若放行，`moo.json` 就会列出指向不存在文件的版本。
- beta 序号限 1–99。`1.0.3b100 → 1.0.400` 会和正式版 `1.0.3` **编码撞车**，导致升级判断错乱。
- 前导零按十进制处理（`1.0.3b08 → 1.0.308`），与上游的 `10#` 等价。

改这里必须跑 `python3 scripts/test-moo-versions.py`（26 项，覆盖两种换算的合法边界与所有非法形态）。
上游若将来改了换算规则，测试会提醒我们同步——不要提前"兼容"上游还没发布的格式。

### 排查「装上了但起不来」

按这个顺序，别乱猜：

1. `cat ${TRIM_PKGVAR}/<appname>.log` —— 真实报错在这里
2. 检查 `bin/<slug>-server` 是否 `exec`
3. 检查 `service-setup` 里 `SERVICE_COMMAND` 的路径是否真实存在（`$TRIM_APPDEST/bin/...`）
4. 检查 `config/privilege` 是否缺组（媒体应用要 `video`、`render`）
5. Docker：`docker inspect <container_name>` + `docker logs <container_name>`
6. 端口冲突：`checkport: false` 只用于确实不监听端口的应用

### 上游版本没变但要重新打包

```bash
gh workflow run build-apps.yml -f app=<slug> -f revision=r2
```

`resolve-release-tag.sh` 会自动递增修订号。发布说明里会自动带「需卸载重装」提示。

### 修改打包器 / 生命周期框架

```bash
bash scripts/test-lifecycle.sh     # 12 项断言，必须全绿
bash scripts/build-app.sh vaultwarden 1.34.3   # Docker 链路
bash scripts/build-app.sh syncthing            # 原生链路（会真实下载）
```

`test-lifecycle.sh` 覆盖：启动、PID、状态码、HTTP 探活、幂等、停止、无残留、秒退判定、数据目录校验、Docker 模式判定。

### 修改 `verify-fpk.sh`

```bash
bash scripts/test-verify-fpk.sh      # 16 项，必须全绿
```

`verify-fpk.sh` 是用来拦恶意包的，它自己失效时**不会报错，只会静默放行**——少打印一行 ✗ 而已。所以每改一次都要跑回归测试，并给新加的检查项补一个「坏归档必须被拦住」的用例。新用例要断言两件事：退出码，以及报告里出现了预期的文字（预检类还要断言「已停止解压」，证明是在解压前拦住的）。

### 加一个新的生命周期钩子

1. 在 `shared/cmd/common` 里加空实现（`service_xxx() { :; }`）
2. 在对应的 `fnos_*` 入口函数里调用它
3. 更新 `docs/fnos-platform.md` 的钩子表
4. 跑 `test-lifecycle.sh`

---

## 6. 验证阶梯

按成本从低到高，**不要跳级**：

| 层 | 命令 | 耗时 | 覆盖 |
|----|------|------|------|
| L1 静态 | `bash scripts/static-check.sh [slug]` | ~1s | manifest 字段、图标尺寸、JSON 合法性、端口一致性、bash 语法、`pkill -f`、TODO 残留、敏感文件与符号链接 |
| 框架 | `bash scripts/test-lifecycle.sh` | ~15s | 生命周期框架本身的行为 |
| L2 产物 | `bash scripts/verify-fpk.sh dist/*.fpk` | ~1s | tar 完整性、必需成员、checksum、文件名自洽、归档安全预检、敏感文件、ELF 架构 |
| 校验器 | `bash scripts/test-verify-fpk.sh` | ~5s | `verify-fpk.sh` 自己：16 个已知好坏的归档，核对退出码与报告内容 |
| 版本映射 | `python3 scripts/test-moo-versions.py` | ~1s | 两种换算（`strict_semver` / `pep440_beta_to_store`）的合法边界，以及 rc/alpha/越界 beta 的拒绝 |
| L3 全链路 | `bash scripts/build-app.sh <slug>` | 视下载量 | 探版本 → 组装 → 打包 → L2 |

真机验证只能人工：装到 fnOS 上点开、看日志、卸载看数据。

---

## 7. 已知陷阱

| 陷阱 | 表现 | 根因 |
|------|------|------|
| 下载「完整但损坏」 | `app.tgz` 只有几 KB，或解压出空目录 | GitHub release CDN 偶发截断。`dl()` 已强制 HTTP/1.1 + gzip 校验 + 重试 |
| 启动秒退但报成功 | 前端 `code 10500` | `start` 返回时进程已死。`fnos_daemon_start` 的就绪探测会拦 |
| 停止后进程残留 | 端口仍被占用 | 启动脚本没用 `exec` |
| 向导填的密码无效 | 容器用的是默认值 | 在 `service_postinst` 里改 compose（太晚） |
| 版本号里混进 `\r` | 产物文件名诡异 | 上游 manifest 用 CRLF。`resolve-release-tag.sh` 会拒绝非法字符 |
| 定时任务重复发版 | 同一版本多个 Release | `gh release list` 有分页上限。用 `git ls-remote --tags` 作为权威来源 |
| macOS 上 `sed -i` 报错 | 构建脚本挂掉 | BSD sed 要求备份后缀。统一用 `sed -i.bak ... && rm -f *.bak` |
| 改了 `shared/` 但只重建了部分应用 | 行为不一致 | CI 全量重建逻辑依赖路径匹配，别绕开 |
| beta 序号越界导致版本撞车 | 老用户收不到升级提示 | `1.0.3b100` 与正式版 `1.0.3` 都编码成 `1.0.400`。`store_version()` 拒绝 100+ |
| 外部应用版本是 rc / alpha | `moo.json` 出现指向不存在安装包的版本 | 上游对这些版本打包失败、不发布。`store_version()` 拒绝并跳过整个 release |
| 外部应用改了版本但没刷新目录 | Moo 里看不到新版本 | 外部包在上游发布、push 不触发本仓库，靠 `update-catalog.yml` 的每日定时刷新 |
| 往 `manifest.service_port` 里写 `${wizard_xxx}` | 装完服务起不来 | 端口检查只认纯数字，解析不了变量。`ui/config` 的 `port` 可以写变量，`service_port` 不行（见 3.8） |
| `ui/config` 引用了没定义的向导字段 | 装完桌面没图标，且没有任何报错 | 字段名对不上就替换不出值，`port` 非法 → 入口被丢弃。`static-check.sh` 会比对 `wizard/` 里的 `field` |
| 原生应用数据目录用了上游默认值 | 卸载后账号密钥全丢 | 上游默认常是 `/var/lib/<app>` 或 `$HOME/.<app>`，不在 `TRIM_PKGVAR` 里。启动包装必须显式指到 `${TRIM_PKGVAR}/data` |
| 上游面板自带「一键更新」 | 点了报错 | 它走 `systemctl` 或改写程序目录，fnOS 不归 systemd 管。启动包装里关掉（`agent2api` 用 `AGENT2API_SELF_UPDATE=0` + `AGENT2API_SYSTEMD_UPDATE=0`） |

---

## 8. 写代码的约定

- **注释写「为什么」，不写「是什么」**。上面每条硬性约束的注释里都有事故背景，改动时保留它们
- 面向用户的输出用中文
- 构建脚本 `set -euo pipefail`；生命周期脚本不用（`common` 内部要容错）
- 变量一律加引号 `"${VAR}"`
- 路径操作前先校验（尤其是 `rm -rf`、`chown -R`）
- 新增文件后记得 `chmod +x`（`verify-fpk.sh` 会检查 `cmd/` 下的执行位）

---

## 9. 不要做的事

- ❌ 修改上游业务逻辑、给上游源码打补丁
- ❌ 引入需要 root 运行的应用（第三方包不支持）
- ❌ 在 `apps/<slug>/fnos/` 里放 README、测试脚本、临时文件——它们都会进安装包
- ❌ 手动编辑 `apps.json` 或 `moo.json`（分别由 `generate-catalog.sh` 与 `generate-moo-json.py` 生成）
- ❌ 手动填 `manifest.checksum` 或 `version`
- ❌ 把外部 `.fpk` 拷贝进仓库或镜像到自己的 Release——登记上游直链即可
- ❌ 自己发明外部应用的商店版本编码——必须与上游 `store_version.sh` 逐字一致
- ❌ 复制 GPL 项目（如 `conversun/fnos-apps`）的 `cmd/` 脚本与打包器实现到本 MIT 仓库
- ❌ 给 Docker 应用写 `cmd/main`（共享框架已覆盖，重复写会引入不一致）
- ❌ 用 `docker compose` 命令管理容器（平台不这么干）
- ❌ 提交 `dist/`、`app.tgz`、`*.fpk`

---

## 10. 一句话总结

**每个应用只写它和默认不一样的部分；所有让进程活下来、让数据不丢、让容器能起来的脏活，都在 `shared/cmd/common` 和 `scripts/build-fpk.sh` 里，改它们之前先跑测试。**
