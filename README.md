# fnos-apps

把第三方自托管应用打包成 fnOS（飞牛 NAS）可以直接安装的 `.fpk`。

纯 Bash，无编译步骤。只下载并重新组织上游官方产物，**不修改任何上游业务逻辑**；所有应用以非 root 用户运行。

```
上游产物  →  构建合约 build.sh  →  app.tgz  →  build-fpk.sh  →  .fpk  →  GitHub Releases
```

## 安装

1. 打开 [Releases](../../releases) 页面，下载对应架构的 `.fpk`
   - `_x86` 用于 Intel / AMD（含 N100 等 x86 架构的迷你主机）
   - `_arm` 用于 ARM 架构的机型
2. fnOS 应用中心 → 右上角「手动安装」→ 选择下载的文件

> 安装包未上架官方应用中心，属于第三方包。安装时会提示来源，确认即可。

## 应用列表

| 应用 | 端口 | 模式 | 说明 |
|------|------|------|------|
| [Syncthing](apps/syncthing/) | 8384 | 原生 | 点对点文件同步，多设备加密同步 |
| [Vaultwarden](apps/vaultwarden/) | 8880 | Docker | 轻量级 Bitwarden 兼容密码管理服务端 |
| [Certimate](apps/certimate/) | 57701 | 原生 | SSL 证书申请、部署与自动续期的可视化编排 |
| [Agent2API](apps/agent2api/) | 3065 / 63065 | 原生 | 本地 AI 路由网关，复用各家客户端登录态，统一 OpenAI / Anthropic / 生图接口。管理面板 3065（向导可改），API 网关 63065（写死，上游默认 3065） |
| [Octop 本地版](https://github.com/TencentCloud/Octop) | 8089 | 原生（外部） | 腾讯开源的多用户多智能体 AI 助手，安装包由官方发布 |
| [TrackFerry](https://github.com/madrays/trackferry) | 18561 | 原生（外部） | 小爱点歌，NAS 曲库优先，找不到再查各音乐平台，安装包由官方发布 |

各应用的首次登录方式（含默认账号、端口）见对应应用目录的 README，例如 [Certimate](apps/certimate/README.md)、[Agent2API](apps/agent2api/README.md)。Octop 由上游维护，使用说明见[官方 fnOS 文档](https://github.com/TencentCloud/Octop/blob/main/fnos/README.md)；TrackFerry 见[官方仓库](https://github.com/madrays/trackferry)。

- 上表前四项由本仓库构建，完整机器可读清单见 [`apps.json`](apps.json)。
- Octop 与 TrackFerry 属于**外部应用**：包由官方发布、从官方 Release 直链下载，只在 [`moo.json`](moo.json) 中登记，不在 `apps.json` 中。清单规则见 [`external-apps.json`](external-apps.json)。

## 在 Moo 应用中心里使用

本仓库也是一个 [Moo](https://github.com/Blue-Mink/moo) 应用源：根目录的 [`moo.json`](moo.json) 按
[Moo 应用源协议](https://github.com/Blue-Mink/moo/blob/main/docs/Moo应用源协议.md) 生成。

- 在 Moo 中：设置 → 应用源 → 添加源，粘贴仓库地址 `https://github.com/kylin7226/fnos-apps`
- 或粘贴 `moo.json` 直链：`https://raw.githubusercontent.com/kylin7226/fnos-apps/main/moo.json`
- 也可直接在首页搜索框粘贴上述链接，不添加源就能预览

`moo.json` 由 CI 在每次 Release 后自动重新生成并提交（含包直链、sha256、体积、多版本），**不要手动编辑**。
首次发布前所有应用都没有可安装包，Moo 会跳过它们；发布后重新同步即可。

## 目录结构

```
fnos-apps/
├── apps/<slug>/               应用定义（决定 .fpk 里装什么）
│   ├── fnos/
│   │   ├── manifest           应用身份证：名称、版本、端口、校验和
│   │   ├── cmd/               生命周期脚本（覆盖 shared/cmd 同名文件）
│   │   ├── bin/               原生模式的启动包装脚本
│   │   ├── docker/            Docker 模式的 compose 定义
│   │   ├── config/            privilege（运行用户）+ resource（权限/资源）
│   │   ├── wizard/            安装向导表单（可选）
│   │   ├── ui/                桌面入口与图标
│   │   ├── health.json        探活配置
│   │   └── <App>.sc           防火墙端口转发规则
│   └── CHANGELOG.md
├── scripts/apps/<slug>/       构建合约（决定怎么从上游拿到产物）
│   ├── meta.env               静态元数据
│   ├── get-latest-version.sh  解析上游最新版本
│   ├── build.sh               下载组装，产出 app.tgz
│   └── release-notes.tpl      发布日志模板
├── shared/
│   ├── cmd/                   所有应用共用的生命周期框架
│   └── wizard/                默认卸载向导
├── scripts/
│   ├── build-fpk.sh           通用打包器
│   ├── build-app.sh           本地一键构建
│   ├── new-app.sh             新应用脚手架
│   ├── static-check.sh        L1 静态检查
│   ├── verify-fpk.sh          L2 产物校验（含归档安全审计）
│   ├── test-lifecycle.sh      生命周期冒烟测试
│   ├── test-verify-fpk.sh     产物校验器自身的回归测试
│   ├── lib/                   构建脚本共享库
│   └── ci/                    版本标签策略、目录生成
├── moo.json                   Moo 应用源索引（自动生成）
├── apps.json                  本仓库应用清单（自动生成）
└── .github/workflows/         构建与发布流水线
```

## 本地构建

```bash
# 一条命令：解析版本 → 组装 → 打包 → 校验
./scripts/build-app.sh syncthing

# 指定版本与架构
./scripts/build-app.sh syncthing 1.27.10 --arch x86

# 产物在 dist/
```

分步执行（与 CI 完全一致）：

```bash
VERSION=1.27.10 ARCH=x86 bash scripts/apps/syncthing/build.sh
bash scripts/build-fpk.sh syncthing app.tgz 1.27.10 x86
bash scripts/verify-fpk.sh dist/syncthing_1.27.10_x86.fpk
```

## 新增应用

```bash
./scripts/new-app.sh navidrome "Navidrome" 4533          # 原生模式
./scripts/new-app.sh memos "Memos" 5230 docker           # Docker 模式
```

然后按 [docs/adding-an-app.md](docs/adding-an-app.md) 填写上游地址与构建逻辑。
CI 会自动发现新应用，**不需要修改任何 workflow**。

## 自动化

| 触发 | 行为 |
|------|------|
| push 到 `main` | 只构建变更的应用；`shared/` 或打包器变动则全量重建 |
| 每天 08:00 UTC | 检查所有应用的上游版本，有新版本才构建 |
| 手动触发 | 指定应用、版本、修订号（`r2`、`r3`…） |

版本标签形如 `syncthing/v1.27.10`，同一版本重新打包时自动追加 `-r1`、`-r2`。

## 设计原则

- **透明重打包**：只下载并重新组织上游官方产物，不改业务逻辑，构建脚本全部公开
- **非 root 运行**：每个应用使用独立用户与用户组
- **双架构**：原生应用同时支持 `x86_64` 与 `aarch64`
- **可验证**：静态检查 + 产物契约校验 + 生命周期冒烟测试，三道关卡都在 CI 里；产物校验器自己也有回归测试

## 文档

- [fnOS 平台规范](docs/fnos-platform.md) — manifest 字段、环境变量、生命周期钩子、目录布局
- [项目规范](docs/conventions.md) — 命名、端口分配、脚本风格、提交约定
- [新增应用](docs/adding-an-app.md) — 从零到发布
- [AGENTS.md](AGENTS.md) — 给 AI 助手的项目知识库与硬性约束

## 致谢

打包思路参考了 [conversun/fnos-apps](https://github.com/conversun/fnos-apps)（GPL-3.0）。
本仓库的生命周期框架与打包器为独立实现，未复制其代码。
应用图标来自 [Dashboard Icons](https://dashboardicons.com/)（MIT）。

## 许可证

[MIT](LICENSE)
