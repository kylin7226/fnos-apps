# 新增应用

从零到发布一共五步。全程只需要 Bash。

---

## 0. 先决定打包模式

| 情况 | 选择 | 理由 |
|------|------|------|
| Go / Rust / C 单二进制 | **原生** | 无运行时依赖，体积小，启动快 |
| 上游提供 `.deb` | **原生** | `ar x` 提取即可 |
| 自带 JRE / Node 运行时 | **原生** | 运行时可以打进 `app.tgz` |
| 需要 .NET / Python venv / PHP-FPM | **Docker** | 避免依赖地狱 |
| 上游有官方镜像且维护良好 | **Docker** | 直接复用，维护成本最低 |
| 多服务（应用 + 数据库 + 缓存） | **Docker** | compose 统一编排 |
| 需要特定版本的系统库 | **Docker** | 容器隔离 |

---

## 1. 生成骨架

```bash
./scripts/new-app.sh navidrome "Navidrome" 4533
./scripts/new-app.sh memos "Memos" 5230 docker
```

产物：

```
apps/<slug>/fnos/...        应用定义（模板里带 TODO 标记）
apps/<slug>/{README,CHANGELOG}.md
scripts/apps/<slug>/...     构建合约（同样带 TODO）
```

CI 会自动发现，不需要改 workflow。

---

## 2. 放图标

```bash
apps/<slug>/fnos/ICON.PNG          # 64x64
apps/<slug>/fnos/ICON_256.PNG      # 256x256
apps/<slug>/fnos/ui/images/64.png  # 桌面入口图标
```

从 <https://dashboardicons.com/> 下载后缩放。macOS 上：

```bash
sips -z 256 256 icon.png --out ICON_256.PNG
sips -z 64 64 icon.png --out ICON.PNG
cp ICON.PNG ui/images/64.png
```

---

## 3. 填写应用定义

### manifest

至少改这几项：`appname`（= 目录名）、`display_name`、`service_port`、`desc`。
`version` 保持 `0.0.0`，`checksum` 留空，构建时自动写入。

### 原生模式：service-setup + 启动脚本

`apps/<slug>/fnos/cmd/service-setup`：

```bash
#!/bin/bash
LOG_FILE="${TRIM_PKGVAR}/${TRIM_APPNAME}.log"
PID_FILE="${TRIM_PKGVAR}/${TRIM_APPNAME}.pid"

SERVICE_COMMAND="${TRIM_APPDEST}/bin/${TRIM_APPNAME}-server ${TRIM_PKGVAR}"
SVC_CWD="${TRIM_PKGVAR}"
SVC_WAIT_TIMEOUT=20
```

`apps/<slug>/fnos/bin/<slug>-server`：

```bash
#!/bin/sh
set -e
APP_DIR="${TRIM_APPDEST}"
DATA_DIR="${1:-${TRIM_PKGVAR}}"

export HOME="${DATA_DIR}"
cd "${APP_DIR}"
exec ./your-binary --data "${DATA_DIR}" --port "${TRIM_SERVICE_PORT}"
```

**最后一行必须是 `exec`。** 否则 PID 文件记录的是包装脚本，停止时杀不掉真正的进程。

### Docker 模式：compose

`apps/<slug>/fnos/docker/docker-compose.yaml`：

```yaml
services:
  myapp:
    image: docker.io/vendor/image:${VERSION}
    container_name: myapp
    ports:
      - "${TRIM_SERVICE_PORT}:80"
    volumes:
      - ${TRIM_PKGVAR:?}/data:/data
    environment:
      - TZ=Asia/Shanghai
      - APP_PASSWORD=${wizard_password:-changeme}
    restart: unless-stopped
```

三条不能违反的：

1. 不能有 `env_file` —— fnOS 直接调 Docker API，会忽略它
2. 不能靠 `.env` —— 不会自动加载
3. 向导变量只能写在 `environment` 里，用 `${wizard_xxx:-默认值}`

`config/resource` 里必须声明 `docker-project`：

```json
"docker-project": { "projects": [{ "name": "myapp", "path": "docker" }] }
```

**Docker 应用不需要写 `cmd/main`** —— 共享框架会自动识别载荷里的 compose 文件，把 start/stop 变成空操作、status 改用 `docker inspect`。

---

## 4. 实现构建合约

### get-latest-version.sh

```bash
#!/bin/bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/../../lib/gh-api.sh"

INPUT_VERSION="${1:-}"
if [ -n "${INPUT_VERSION}" ]; then
    VERSION="${INPUT_VERSION#v}"
else
    TAG="$(gh_latest_tag owner/repo)" || { echo "版本解析失败" >&2; exit 1; }
    VERSION="${TAG#v}"
fi
emit_version "${VERSION}"
```

其它上游形态：

- Docker Hub：`dockerhub_latest_tag "library/nginx" '^[0-9]+\.[0-9]+\.[0-9]+$'`
- 官网 JSON：`curl -fsSL <url> | jq -r '.version'`

### build.sh

三种常见形态，按需改写脚手架里的 TODO：

**A. 单二进制（tar.gz）**

```bash
fnos_arch_vars
dl "https://github.com/x/y/releases/download/v${VERSION}/y-linux-${TARBALL_ARCH}.tar.gz" src.tar.gz gzip
tar -xzf src.tar.gz
mkdir -p app_root/bin app_root/ui
cp "$(find . -name y -type f -size +1M -print -quit)" app_root/y
chmod +x app_root/y
cp "${REPO_ROOT}/apps/${SLUG}/fnos/bin/${SLUG}-server" app_root/bin/
cp -a "${REPO_ROOT}/apps/${SLUG}/fnos/ui/." app_root/ui/
pack_app_tgz "${WORK}/app_root" "${REPO_ROOT}/app.tgz"
```

**B. 从 .deb 提取**

```bash
dl "https://example.com/app_${VERSION}_${DEB_ARCH}.deb" app.deb
extract_deb app.deb extracted
mkdir -p app_root/bin app_root/ui
cp -a extracted/opt/app/. app_root/
```

**C. Docker（只替换版本占位符）**

```bash
sed "s/\${VERSION}/${VERSION}/g" \
    "${REPO_ROOT}/apps/${SLUG}/fnos/docker/docker-compose.yaml" > "${WORK}/docker/docker-compose.yaml"
cp -a "${REPO_ROOT}/apps/${SLUG}/fnos/ui" "${WORK}/ui"
pack_app_tgz "${WORK}" "${REPO_ROOT}/app.tgz"
```

### 关键细节

- `dl` 会校验 gzip 完整性并重试 5 次。GitHub Actions 的 release CDN 偶发「长度完整但内容损坏」，不要用裸 `curl`
- 二进制文件用 `-size +1M` 过滤，防止半截解压产出空包
- 所有下载都在 `mktemp -d` 里进行，`trap` 清理
- `app.tgz` 输出到仓库根目录（`${REPO_ROOT}/app.tgz`），CI 依赖这个约定
- 解包上游归档时不要加 `tar -P` / `--absolute-names`，默认行为会拒绝绝对路径和 `..`
- 进 `app.tgz` 的只能是普通文件和目录：不要有符号链接、`.env`、私钥、`*.pem`、`*.key`。L2 会在解压前后各查一遍并直接判失败

---

## 5. 验证

```bash
# L1 静态检查（几秒）
bash scripts/static-check.sh <slug>

# 完整构建（探版本 → 组装 → 打包 → L2 校验）
bash scripts/build-app.sh <slug>

# 改了 shared/cmd 时再跑
bash scripts/test-lifecycle.sh

# 改了 verify-fpk.sh 时再跑
bash scripts/test-verify-fpk.sh
```

全部通过后提交：

```bash
git add apps/<slug> scripts/apps/<slug>
git commit -m "feat: 新增 <display_name> 应用"
git push
```

CI 会自动构建双架构并创建 Release。

---

## 6. 第二个版本开始要验证升级

```bash
# 先构建旧版，再构建新版，用旧版装、新版升级
bash scripts/build-app.sh <slug> <旧版本>
```

重点确认：

- 用户数据（`TRIM_PKGVAR`）在升级后仍然存在
- `service_postupgrade` 里的迁移逻辑幂等（重复执行不出错）
- 升级后配置没被覆盖

---

## 常见问题

**构建出来 app.tgz 只有几 KB？**
下载失败或解压路径错误。`build-fpk.sh` 对原生应用有 >10KB 的检查，会直接报错。

**L2 报「敏感文件」或「链接目标越界」？**
`app.tgz` 里混进了不该分发的东西。上游包自带的证书、示例 `.env`、符号链接最常见——在 `build.sh` 里只拷贝需要的文件（像 certimate 的 `unzip pkg.zip certimate` 那样按名取），不要整个目录 `cp -a`。

**装上去点不开？**
三处端口必须一致：`manifest.service_port`、`ui/config` 的 `port`、`<slug>.sc` 的 `src.ports`。

**启动报错但日志是空的？**
日志路径是 `${TRIM_PKGVAR}/<appname>.log`。如果进程在写日志之前就死了，看 `TRIM_TEMP_LOGFILE`，或手动执行 `cmd/main start` 观察 stderr。

**Docker 应用向导填的密码没生效？**
见第 3 节的三条约束——容器在 `service_postinst` 之前就创建了。
