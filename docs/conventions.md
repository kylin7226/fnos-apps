# 项目规范

写代码前先读这一页。它不是建议，是约束——`static-check.sh` 会检查其中大部分条目。

---

## 1. 命名

| 对象 | 规则 | 示例 |
|------|------|------|
| 应用 slug | 小写字母、数字、连字符；与 `appname` 完全一致 | `syncthing`、`actual-budget` |
| 应用目录 | `apps/<slug>/` | `apps/syncthing/` |
| 构建合约目录 | `scripts/apps/<slug>/` | `scripts/apps/syncthing/` |
| 启动脚本 | `apps/<slug>/fnos/bin/<slug>-server` | `bin/syncthing-server` |
| 防火墙规则 | `apps/<slug>/fnos/<slug>.sc` | `syncthing.sc` |
| 发布标签 | `<slug>/v<version>`，修订加 `-rN` | `syncthing/v1.27.10-r2` |
| 安装包 | `<appname>_<version>_<platform>.fpk` | `syncthing_1.27.10_x86.fpk` |

`appname` 在系统范围内唯一，**发布后不要再改**——改了等于换一个应用，用户无法升级。

---

## 2. 目录约定

```
apps/<slug>/
├── fnos/                 进 .fpk 的内容，一个文件都不多放
│   ├── manifest
│   ├── cmd/service-setup 唯一需要手写的生命周期文件
│   ├── bin/<slug>-server 仅原生模式
│   ├── docker/           仅 Docker 模式
│   ├── config/{privilege,resource}
│   ├── wizard/           可选
│   ├── ui/{config,images/}
│   ├── health.json
│   └── <slug>.sc
├── var/                  可选：种子数据，安装时灌进 TRIM_PKGVAR
├── CHANGELOG.md
└── README.md

scripts/apps/<slug>/
├── meta.env
├── get-latest-version.sh
├── build.sh
└── release-notes.tpl
```

**不要**在 `apps/<slug>/fnos/` 里放说明文档、测试脚本、临时文件——它们都会进安装包。

---

## 3. 端口分配

一个应用通常只占一个对外端口（`manifest.service_port`）。新应用**必须**先在下面的表里登记，避免撞车。

| 端口 | 应用 | 端口 | 应用 |
|------|------|------|------|
| 8384 | syncthing | 8880 | vaultwarden |
| 57701 | certimate | 3065 + 3066 | agent2api（Web/API 网关 3065，管理面板 3066，界面可配）；agent2api-docker 同端口复用（Docker 模式，二选一安装） |

规则：

- 优先用上游默认端口；与已有应用冲突时，在 10000–10999 区间取一个空闲端口
- `agent2api` 直接采用 buildbot 方案：原 `port` 配置不变（3065），新增上游已有的面板端口 `panel_port`（3066）
- **一个应用可以有多个端口**：`manifest.service_port` 只放**主端口**（桌面入口与启动前端口占用检查用它），
  额外监听的端口写进 `.sc` 的 `src.ports`/`dst.ports`
- **端口一律写固定数字，不要用 `${wizard_xxx}`**。`manifest.service_port` 只认纯数字（带变量会让
  端口检查解析失败、服务起不来）。`ui/config` 的 `port` 写变量在部分设备上也不被替换（桌面图标
  直接不生成）；`agent2api` 按 buildbot 使用 `${panel_port}` 作为桌面入口，需在目标设备验证。细节见 `AGENTS.md` 3.8
- 容器内部端口写在 compose 里，宿主机端口一律用 `${TRIM_SERVICE_PORT}`
- `checkport: false` 可用于端口由向导决定的 native 应用（如 `agent2api`）

---

## 4. manifest 规范

- 键名补齐对齐，等号两侧各一个空格
- `version` 由构建流程写入，仓库里保持 `0.0.0`
- `checksum` 由 `build-fpk.sh` 写入，仓库里留空
- `desc` 必须是完整的一句话，不能是 TODO
- `platform` 单个值，双架构靠矩阵构建两个包

---

## 5. 脚本风格

所有 shell 脚本：

```bash
#!/bin/bash
set -euo pipefail        # 构建脚本必须有；生命周期脚本按需（common 内部不加）
```

- 变量一律加引号：`"${VAR}"`
- 用 `$(...)` 而非反引号
- 路径用绝对路径或显式 `cd`
- 注释写**为什么**，不写**是什么**
- 面向用户的输出用中文，日志级别前缀统一（`[build]`、`[INFO]`、`[ERROR]`）

### 硬性禁止

| 禁止 | 原因 | 替代 |
|------|------|------|
| `pkill -f <pattern>` | 会匹配到命令行里含该字符串的任何进程，历史上误杀过应用中心 | `pkill -x <进程名>` |
| `sed -i` 不带备份后缀 | GNU 与 BSD 行为不同，macOS 上会报错 | `sed -i.bak ... && rm -f *.bak` |
| 启动脚本不用 `exec` | PID 记成包装脚本，停止时杀不掉真进程 | 最后一行 `exec ./binary ...` |
| 在 `service_postinst` 里改 compose | 容器此时已创建，改动无效 | compose 里用 `${wizard_xxx:-默认值}` |
| 数据写入 `target/` 或 `etc/` | 卸载会删掉 | 写 `TRIM_PKGVAR` |
| `rm -rf` 拼未校验的变量 | `TRIM_PKGVAR` 为空时会删根 | 先做前缀白名单校验 |

---

## 6. 版本与发布

- 上游有新版本 → CI 定时任务自动发现并构建
- 只改了打包逻辑（脚本、图标、配置）而上游版本没变 → 手动触发并指定 `revision=r2`
- 同一版本最多保留最近一次修订的 Release；历史版本只保留最近 3 个
- 修订版需要用户卸载后重装，发布说明里会自动带提示

---

## 7. CHANGELOG

```markdown
## 2026-12-09

- 首次发布
- 以非 root 用户运行

## 2026-11-20

- 修复停止后进程残留
```

- 日期格式 `## YYYY-MM-DD`，最新在最前
- CI 只取第一个 `##` 到第二个 `##` 之间的内容作为发布说明
- 写**用户能感知的变化**，不要写「更新 build.sh」

---

## 8. 提交信息

```
<类型>: <一句话>

类型: feat | fix | chore | docs | refactor
```

示例：

```
feat: 新增 navidrome 应用
fix: 修正 syncthing 停止后残留进程
chore: 更新应用目录
```

只改文档时用 `docs:`，CI 不会触发构建。

---

## 9. 图标

- `ICON.PNG` 64×64，`ICON_256.PNG` 256×256，均为 PNG
- `ui/images/64.png` 单独放一份；`256.png` 由打包器从 `ICON_256.PNG` 自动生成，仓库里不存
- 优先从 [Dashboard Icons](https://dashboardicons.com/) 取，风格统一

---

## 10. 合入前检查清单

```bash
bash scripts/static-check.sh <slug>     # 必须全绿
bash scripts/build-app.sh <slug>        # 必须能出包
bash scripts/verify-fpk.sh dist/*.fpk   # L2 必须通过
bash scripts/test-lifecycle.sh          # 改了 shared/cmd 就必须跑
bash scripts/test-verify-fpk.sh         # 改了 verify-fpk.sh 就必须跑
python3 scripts/ci/generate-moo-json.py  # 改了 manifest/meta.env/生成器就必须跑
```

- [ ] `static-check.sh` 无失败项
- [ ] 本地能构建出 `.fpk` 且 `verify-fpk.sh` 通过
- [ ] 应用目录里没有敏感文件、符号链接（L1 / L2 都会拦）
- [ ] 图标齐全且尺寸正确
- [ ] `CHANGELOG.md` 有对应条目
- [ ] 端口已在规范表里登记
- [ ] 卸载后数据是否保留符合预期
- [ ] 升级路径考虑过（第二个版本起）
