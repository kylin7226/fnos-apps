# fnOS 应用平台规范

本文是本仓库实现所依据的平台契约摘要。修改 `shared/cmd/` 或 `scripts/build-fpk.sh` 前请先读这份文档。

原始资料：<https://developer.fnnas.com/docs/>

---

## 1. 一个 `.fpk` 里有什么

`.fpk` 就是一个 tar.gz，根目录下是：

```
manifest           应用身份证（Key = Value）
app.tgz            实际载荷，安装时解压到 TRIM_APPDEST
cmd/               生命周期脚本，由系统在对应时机调用
config/privilege   运行身份与附加用户组
config/resource    数据共享、端口转发、Docker 项目等扩展能力
wizard/            安装 / 配置 / 卸载向导（可选）
ui/config          桌面入口定义
ui/images/*.png    桌面图标
ICON.PNG           64×64 应用图标
ICON_256.PNG       256×256 应用图标
<App>.sc           防火墙端口转发规则
```

**只有 `app.tgz` 是「货」，其余都是说明书。** `manifest` 里的 `checksum` 必须等于 `md5(app.tgz)`，否则安装失败。

---

## 2. manifest 字段

格式是 `Key = Value`，等号两边可以有空格，惯用做法是把键补齐到同一列。

### 必填

| 字段 | 说明 |
|------|------|
| `appname` | 应用唯一标识，必须与目录名一致 |
| `version` | 版本号，形如 `1.2.3`、`2.1.3-beta` |
| `display_name` | 应用中心显示的名称 |
| `service_port` | 监听端口，只支持一个；系统启动前会检查占用 |
| `source` | 固定 `thirdparty` |
| `desc` | 详细介绍，支持 HTML |

### 常用可选

| 字段 | 默认 | 说明 |
|------|------|------|
| `platform` | `x86` | `x86` / `arm` / `all`。**不支持多值**，双架构靠打两个包 |
| `checkport` | `true` | 设为 `false` 时不检查端口占用；Docker 应用应保持 `true`，由系统在启动前检测映射端口 |

**多端口与向导变量**（fnOS ≥ 1.2.1200）：官方文档写的是 `service_port` 支持逗号分隔的多个端口，以及 `${wizard_xxx}` 向导变量，如 `service_port=${wizard_http_port},${wizard_https_port}`，并要求同时声明 `os_min_version=1.2.1200`。

**本仓库不用这套。** `agent2api` 三种写法都试过：

| 写法 | 结果 |
|------|------|
| `service_port = ${wizard_x},63065` | 装完服务起不来。这个字段只认纯数字，系统拿它做启动前端口占用检查 |
| `ui/config` 的 `port = ${wizard_x}` | 向导能弹出来（`type: "text"` 是支持的，Octop 就用它），但桌面图标不生成——`port` 没被替换成数字 |
| `ui/config` 的 `port = 固定数字` | 正常 |

公开应用里有反例：`langbot-app/LangBot` 的 `packaging/fnos/app/ui/config` 就写了 `${wizard_port}`，且向导字段是 `text`。所以这个能力**可能随系统版本而异**。本仓库的结论是：端口写固定数字，需要可配端口时先在真机上验证再上。

`shuangji66/buildbot`（Fndepot 应用市场的构建机器人）的 `fnpack/Agent2API` 模板是另一套可用组合：manifest **不写** `service_port`（配 `checkport=false`），`wizard/install` 与 `wizard/config` 各放一份「端口」输入框（字段 `port`，`initValue: "3065"`），`cmd/main` 直接 `export AGENT2API_PROXY_PORT="$port"` 读向导变量，`app/ui/config` 的 `port` 写 `${port}`。`wizard/config` 的作用是让应用中心的「设置」按钮弹出配置界面。`agent2api` 3.6.9-r2 保留原 `port`（Web/API 网关，3065），新增 `panel_port`（管理面板，3066，对应上游 `AGENT2API_PANEL_PORT`）；两个值写入 `ports.conf` 持久化，设置保存后立即重启，桌面入口跟随 `panel_port`。

多端口就写进 `.sc`：`service_port` 放主端口，额外监听的端口写进 `.sc` 的 `src.ports`/`dst.ports`。`agent2api` 默认两个端口相同，共用 3065；改成不同端口时需按实际端口补充防火墙规则。

**但本仓库实测不支持**：`agent2api` 曾在 `service_port` 与 `ui/config` 的 `port` 里用 `${wizard_panel_port}`，打出来的包里带的就是字面量（`tar -xzOf x.fpk manifest` 可见），fnOS 没有替换。后果是服务起不来、桌面图标不生成。

因此本仓库的约定是：**`service_port` 只放一个固定数字**（主端口，桌面入口与启动前端口检查都用它），应用额外监听的端口写进 `.sc` 的 `src.ports`/`dst.ports`。参考 `apps/agent2api/`。
| `install_type` | 空 | 空 = 用户选存储位置；`root` = 装到系统分区 |
| `install_dep_apps` | — | 依赖应用，格式 `app1>2.2.2:app2`，只支持一层 |
| `desktop_uidir` | `ui` | 桌面入口目录 |
| `desktop_applaunchname` | — | 必须等于 `ui/config` 里的入口 ID |
| `ctl_stop` | `true` | `false` 时隐藏启动/停止按钮 |
| `os_min_version` | — | 最低系统版本 |
| `os_max_version` | — | 最高系统版本，仅在有明确兼容上限时填写 |
| `changelog` | — | 升级时展示的更新说明 |
| `disable_authorization_path` | `false` | `true` 时隐藏应用设置里的授权目录配置；仅当应用完全不需要用户授权目录时使用 |
| `maintainer` / `maintainer_url` | — | 上游维护者 |
| `distributor` / `distributor_url` | — | 打包发布者 |

---

## 3. 安装后的目录布局

| 路径 | 环境变量 | 卸载时 |
|------|----------|--------|
| `target/` | `TRIM_APPDEST` | **删除** |
| `etc/` | `TRIM_PKGETC` | **删除** |
| `tmp/` | `TRIM_PKGTMP` | **删除** |
| `home/` | `TRIM_PKGHOME` | **删除** |
| `var/` | `TRIM_PKGVAR` | **保留**（用户数据） |
| `meta/` | `TRIM_PKGMETA` | — |
| `shares/` | — | **保留** |

关键推论：

- **用户数据必须放 `var/`**，否则卸载即丢失
- `app.tgz` 解开后落在 `target/`，所以启动脚本里用 `$TRIM_APPDEST/bin/xxx` 定位二进制
- 包内可以带一个 `var/` 目录做种子数据，安装时同步进 `TRIM_PKGVAR`，已存在的文件不覆盖（见 `shared/cmd/common` 的 `fnos_sync_seed_data`）

---

## 4. 环境变量

### 路径与身份

`TRIM_APPNAME`、`TRIM_APPVER`、`TRIM_OLD_APPVER`（仅升级时）、
`TRIM_APPDEST`、`TRIM_PKGETC`、`TRIM_PKGVAR`、`TRIM_PKGTMP`、`TRIM_PKGHOME`、`TRIM_PKGMETA`、
`TRIM_APPDEST_VOL`（应用安装所在存储空间路径）、
`TRIM_SERVICE_PORT`、
`TRIM_USERNAME`、`TRIM_GROUPNAME`、`TRIM_UID`、`TRIM_GID`、
`TRIM_RUN_USERNAME` / `TRIM_RUN_GROUPNAME` / `TRIM_RUN_UID` / `TRIM_RUN_GID`（当前执行脚本的身份，特权流程中可能与应用用户不同）

### 日志与状态

`TRIM_TEMP_LOGFILE` — 往这里写内容后 `exit 1`，前端会弹窗展示给用户。
`TRIM_APP_STATUS` — `INSTALL` / `START` / `STOP` / `UPGRADE` / `UNINSTALL` / `CONFIG`
`TRIM_TEMP_UPGRADE_FOLDER`（升级临时目录）、`TRIM_PKGINST_TEMP_DIR`（安装解压临时目录）、`TRIM_TEMP_TPKFILE`（包解压目录）
`TRIM_API_TOKEN` — 调用 fnOS 开放 API 时的认证 token
`TRIM_SYS_VERSION*`、`TRIM_SYS_ARCH`、`TRIM_KERNEL_VERSION`、`TRIM_SYS_LANGUAGE`、`TRIM_SYS_MACHINE_ID`、
`TRIM_SYS_TIMEZONE`（系统时区，如 `Asia/Shanghai`；≥ 1.2.1200，compose 里可用 `${TRIM_SYS_TIMEZONE}`）

**授权目录**：`TRIM_DATA_SHARE_PATHS`（资源声明的共享目录）与 `TRIM_DATA_ACCESSIBLE_PATHS`（用户授权的可访问路径），多个路径用 `:` 分隔；共享目录也可经 `/var/apps/<appname>/share/` 下的软链访问。读写前仍须自行校验权限。

### 向导变量

安装向导里定义的字段会变成同名环境变量，**没有 `TRIM_` 前缀**。例如字段 `wizard_signups` 对应 `$wizard_signups`。

> **`TRIM_` 前缀是系统保留的，自定义字段绝不能使用。**

### ⚠️ PATH 不在环境里

fnOS 启动应用时只给一组 `TRIM_*` 变量，**不含 `PATH`**。bash 会用自己的编译内置默认值继续解析命令，所以表面上看不出来；但从脚本里再启动的程序会继承一个没有 `PATH` 的环境，一调外部命令就挂。

`shared/cmd/common` 开头显式导出了固定 PATH。**不要从继承值派生**——bash 内置默认 PATH 末尾带 `.`，导出它等于把应用可写的数据目录放进守护进程的搜索路径。

如果应用需要额外的命令目录，在自己的 `cmd/service-setup` 里前置追加：

```bash
export PATH="/opt/myapp/bin:${PATH}"
```

---

## 5. 生命周期

### 调用顺序

```
安装:  install_init  →  [解压 app.tgz]  →  install_callback
升级:  upgrade_init  →  [替换 app.tgz]  →  upgrade_callback
卸载:  uninstall_init  →  [删除 target/etc/tmp/home]  →  uninstall_callback
配置:  config_init  →  [应用设置变更]  →  config_callback
运行:  cmd/main start | stop | status
```

系统调用的是 `cmd/` 下的同名脚本，脚本内部再调 `common` 里的实现。所以**应用只需要写 `cmd/service-setup`**，其余全部继承。

### 可用钩子

在 `cmd/service-setup` 里定义同名函数即可覆盖（默认为空实现）：

| 钩子 | 时机 | 典型用途 |
|------|------|----------|
| `service_preinst` | 安装前 | 环境预检、版本兼容性检查 |
| `service_postinst` | 安装后 | 建目录、初始化配置、设权限 |
| `service_preuninst` | 卸载前 | 强杀残留进程 |
| `service_postuninst` | 卸载后 | 清理外部资源 |
| `service_preupgrade` | 升级前 | 备份配置 |
| `service_save` | 升级前（preupgrade 之后） | 保存状态 |
| `service_restore` | 升级后（postupgrade 之前） | 恢复状态 |
| `service_postupgrade` | 升级后 | 数据迁移、配置补全 |
| `service_prestart` | 启动前 | 生成配置、等待依赖 |
| `service_poststop` | 停止后 | 清锁文件、杀残留子进程 |
| `service_preconfig` / `service_postconfig` | 配置变更前后 | 应用设置项 |

### 退出码约定

`cmd/main status` 用退出码表达状态：**0 = 运行中，3 = 未运行**。其它值会被前端当成异常。

---

## 6. config/privilege

```json
{
    "defaults": { "run-as": "package" },
    "username": "myapp",
    "groupname": "myapp",
    "join-groups": ["video", "render"]
}
```

- `run-as: package` — 以应用专用用户运行（第三方应用唯一可用选项）
- `run-as: root` — 仅官方合作企业开发者可用
- `join-groups` — 需要硬件转码的媒体应用加 `video`、`render`

---

## 7. config/resource

按需组合下列键：

```json
{
    "port-config": { "protocol-file": "myapp.sc" },
    "data-share": {
        "shares": [
            { "name": "MyApp", "permission": { "rw": ["myapp"] } }
        ]
    },
    "docker-project": {
        "projects": [{ "name": "myapp", "path": "docker" }]
    },
    "systemd-unit": {},
    "usr-local-linker": {
        "bin": ["bin/myapp-cli"]
    }
}
```

- `port-config` — 指向防火墙规则文件，**必须与 `*.sc` 文件名一致**
- `data-share` — 在「文件管理 → 应用文件」中暴露的共享目录。**`name` 是共享路径名**（建议 `<appname>/<用途>` 做顶级目录，避免撞名），不是展示名；系统会自动为应用用户配置 ACL，通常**不需要写 `permission`**，仅在需授权其他用户/应用访问时才写 `rw` / `ro`。路径可用 `TRIM_DATA_SHARE_PATHS` 或 `/var/apps/<appname>/share/<name>` 访问
- `docker-project` — **Docker 应用必须声明**，否则容器不会被创建；`path` 相对 `app/` 目录
- `usr-local-linker` — 把 `bin` / `lib` / `etc` 下的文件软链到 `/usr/local/` 对应目录；命令名应带应用前缀避免冲突
- `trim.file.userAccess` — 配合 `ui/config` 的 `fileTypes` 入口，声明后系统会自动完成用户个人文件授权（见官方 API 文档）
- **只声明应用实际用到的资源**；`systemd-unit` 为空时可省略整段

---

## 8. ui/config

```json
{
    ".url": {
        "myapp.Application": {
            "title": "MyApp",
            "desc": "一句话描述",
            "icon": "images/{0}.png",
            "type": "url",
            "port": "8080",
            "protocol": "http",
            "url": "/",
            "allUsers": true
        }
    }
}
```

- 键名必须等于 manifest 的 `desktop_applaunchname`；入口 ID 建议用 `<appname>.<用途>` 前缀，可注册多个入口
- `icon` 里的 `{0}` 由系统按尺寸替换，`images/64.png` 与 `images/256.png` 都要有
- `type` 取 `iframe`（在 fnOS 桌面窗口内打开）或 `url`（在浏览器标签页打开）
- `port` 与 `url` 官方文档说支持 `${wizard_xxx}` 向导变量，`langbot-app/LangBot` 也确实这么写，但本仓库实测在部分设备上不被替换（`port` 非法 → 桌面入口不生成）。**`port` 一律填固定数字**；`protocol` 可留空由系统自适应
- **例外：buildbot 的裸字段名 `${port}` 可用**。`shuangji66/buildbot` 的 `fnpack/Agent2API` 模板：wizard 字段名就叫 `port`，`ui/config` 写 `"port": "${port}"`，桌面入口跟随该字段。规律是 **`ui/config` 的 port 只认 wizard 里名为 `port` 的字段**（裸字段名，不带 `wizard_` 前缀）。所以若应用有多个端口、想让桌面入口跟随其中某一个，必须把那个端口放在名为 `port` 的 wizard 字段里。参考 `apps/agent2api-docker/`：`port`=管理面板端口（桌面入口跟随），`api_port`=网关端口。注意 compose 里是另一套通道——docker-project 用带前缀的 `${wizard_port}`，两者不冲突
- `allUsers: true` 允许非管理员访问；仅管理员入口用 `allUsers: false` + `control.accessPerm: readonly`
- 其它可选字段：`fileTypes` + `noDisplay`（注册文件打开方式）、`control.accessPerm`（`editable`/`readonly`/`hidden`）
- `feature.app`：飞牛 App ≥ 1.36.0 的 WebUI 容器样式（`navigationStyle`/`navigationBarTextStyle`/`backgroundColor`/`pageOrientation` 等），桌面端忽略。颜色值不带 `#`
- 需要复用系统域名、登录态或 WebSocket 时用统一网关（见官方「统一网关」文档），而非独立端口

---

## 9. wizard

飞牛支持**四种**向导文件，都是 JSON 数组、每个元素一步：

| 文件 | 时机 |
|------|------|
| `wizard/install` | 安装时 |
| `wizard/upgrade` | 升级时 |
| `wizard/uninstall` | 卸载时 |
| `wizard/config` | 安装后从应用设置打开，用户可继续修改 |

安装向导示例：

```json
[
    {
        "stepTitle": "安装说明",
        "items": [
            { "type": "tips", "helpText": "支持 HTML" },
            {
                "type": "radio",
                "field": "wizard_signups",
                "label": "是否允许注册",
                "initValue": "true",
                "options": [
                    { "label": "允许", "value": "true" },
                    { "label": "禁止", "value": "false" }
                ]
            }
        ]
    }
]
```

`field` 就是后续脚本里的变量名。卸载向导放 `wizard/uninstall`，共享版本已经提供了「是否删除数据」的选项，字段名 `wizard_delete_data`。

**字段类型**：`text`（短文本/端口/路径）、`password`（密钥，不回显）、`radio`、`checkbox`、`select`（长列表）、`switch`（布尔）、`tips`（只读提示，用 `helpText`）。带选项的类型用 `options: [{label, value}]`。

**校验规则**：字段里加 `rules: [{required: true, message: "..."}]`，还支持 `min` / `max` / `len` / `pattern`（正则）。密钥类用 `password` 且不要写进日志；脚本使用向导值前应再次校验。

自定义字段建议加 `wizard_` 前缀，且不要用 `TRIM_` 前缀（系统保留）；字段名发布后应保持稳定，改名会改变环境变量名。

---

## 10. 防火墙规则 `.sc`

```ini
[MyApp]
title="MyApp"
desc="MyApp Web UI"
port_forward="yes"
src.ports="8080/tcp"
dst.ports="8080/tcp"
```

端口必须与 `manifest.service_port` 一致。

---

## 11. Docker 模式的三条硬约束

fnOS **不通过 `docker compose` CLI 管理容器**，而是直接调 Docker API。由此产生：

1. **`env_file:` 被完全忽略**
2. **同目录的 `.env` 不会自动加载**
3. **容器在 `install_callback`（即 `service_postinst`）之前就已经创建**

所以「在 `service_postinst` 里写 `.env` 或 `sed` 改 compose」永远太晚——容器拿到的还是旧值。

**唯一可行做法**：向导变量直接在 compose 的 `environment` 里用 `${字段名:-默认值}` 引用（变量名 = wizard 的 `field` 名，`wizard_` 前缀不是自动加的——field 叫 `port` 就用 `${port}`，叫 `wizard_signups` 才用 `${wizard_signups}`）。fnOS 在创建容器前会对 compose 做变量替换。

```yaml
environment:
  - SIGNUPS_ALLOWED=${wizard_signups:-true}
```

其它约定：

- 镜像 tag 用 `${VERSION}` 占位，构建时替换
- 端口映射有两种写法：系统分配 `"${TRIM_SERVICE_PORT}:<容器端口>"`（vaultwarden），或内外一致的向导变量 `"${port:-3066}:${port:-3066}"`（agent2api-docker）。后者同样遵守「引用名 = field 名」，两部分用同一变量即可让宿主机与容器端口一起跟随配置
- 数据卷挂 `${TRIM_PKGVAR:?}/data:/data`（`:?` 保证变量为空时直接报错，而不是挂到根目录）
- 必须写 `container_name`，共享框架靠它查容器状态

---

## 12. 常见失败模式

| 现象 | 原因 | 处理 |
|------|------|------|
| 启动瞬间失败，前端报 `code 10500` | `cmd/main start` 返回了但进程已死 | 共享框架的就绪探测会拦住；检查日志里的真实报错 |
| 应用装好但点不开 | `ui/config` 的键名与 `desktop_applaunchname` 不一致，或端口不符 | 核对三处端口：manifest / ui/config / `.sc` |
| 安装报校验失败 | `manifest.checksum` 与 `app.tgz` 不匹配 | 用 `build-fpk.sh` 打包，它会自动计算 |
| 卸载后数据没了 | 数据写在了 `etc/` 或 `target/` | 改到 `TRIM_PKGVAR` |
| 应用调外部命令报「not found」 | PATH 缺失 | 见 §4 |
| 停止后进程还在 | 启动脚本没用 `exec`，PID 记成了包装脚本 | 启动包装脚本最后一行必须是 `exec` |
| 升级后配置被覆盖 | 用 `cp` 而非「仅当不存在才写」 | 用种子目录 `var/` 或显式判断 `[ -f ]` |
| 向导填的密码不生效 | 在 `service_postinst` 里改 compose | 改用 `${wizard_xxx:-默认值}` |
