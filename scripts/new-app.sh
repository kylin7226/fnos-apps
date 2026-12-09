#!/bin/bash
# ==============================================================================
# new-app.sh — 新应用脚手架
#
# 用法:
#   ./scripts/new-app.sh <slug> "<显示名称>" <端口> [native|docker]
#
# 示例:
#   ./scripts/new-app.sh navidrome "Navidrome" 4533
#   ./scripts/new-app.sh vaultwarden "Vaultwarden" 8880 docker
#
# 生成:
#   apps/<slug>/fnos/...        应用定义（进 .fpk 的内容）
#   apps/<slug>/{README,CHANGELOG}.md
#   scripts/apps/<slug>/...     构建合约（CI 与本地构建的接口）
#
# 生成后 CI 会自动发现该应用，无需修改任何 workflow。
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

SLUG="${1:-}"
DISPLAY_NAME="${2:-}"
PORT="${3:-}"
MODE="${4:-native}"

RED=$'\033[0;31m'; GREEN=$'\033[0;32m'; YELLOW=$'\033[1;33m'; NC=$'\033[0m'
info() { echo "${GREEN}[new-app]${NC} $*"; }
warn() { echo "${YELLOW}[new-app]${NC} $*" >&2; }
die()  { echo "${RED}[new-app]${NC} $*" >&2; exit 1; }

[ -n "${SLUG}" ] || die "用法: $0 <slug> \"<显示名称>\" <端口> [native|docker]"
[ -n "${DISPLAY_NAME}" ] || die "缺少显示名称"
[ -n "${PORT}" ] || die "缺少端口"
case "${MODE}" in native|docker) ;; *) die "模式只能是 native 或 docker" ;; esac
echo "${SLUG}" | grep -qE '^[a-z0-9][a-z0-9-]*$' || die "slug 只能用小写字母、数字和连字符"
echo "${PORT}" | grep -qE '^[0-9]+$' || die "端口必须是数字"

APP_DIR="${REPO_ROOT}/apps/${SLUG}"
CONTRACT_DIR="${REPO_ROOT}/scripts/apps/${SLUG}"
[ -e "${APP_DIR}" ] && die "应用已存在: apps/${SLUG}"
[ -e "${CONTRACT_DIR}" ] && die "构建合约已存在: scripts/apps/${SLUG}"

info "创建 ${SLUG}（${DISPLAY_NAME}，端口 ${PORT}，模式 ${MODE}）"

mkdir -p "${APP_DIR}/fnos/"{cmd,config,ui/images} "${CONTRACT_DIR}"
[ "${MODE}" = "docker" ] && mkdir -p "${APP_DIR}/fnos/docker"

# ------------------------------------------------------------------------------
# manifest
# ------------------------------------------------------------------------------
cat > "${APP_DIR}/fnos/manifest" <<EOF
appname               = ${SLUG}
version               = 0.0.0
display_name          = ${DISPLAY_NAME}
platform              = x86
maintainer            = kylin7226
maintainer_url        = https://github.com/kylin7226
distributor           = kylin7226
distributor_url       = https://github.com/kylin7226/fnos-apps
desktop_uidir         = ui
desktop_applaunchname = ${SLUG}.Application
service_port          = ${PORT}
desc                  = TODO: 一句话说明这个应用做什么
source                = thirdparty
checksum              =
EOF

# ------------------------------------------------------------------------------
# cmd/service-setup — 原生模式声明启动命令，Docker 模式只留钩子
# ------------------------------------------------------------------------------
if [ "${MODE}" = "native" ]; then
cat > "${APP_DIR}/fnos/cmd/service-setup" <<'EOF'
#!/bin/bash
# 原生模式启动声明。build-fpk.sh 会把 bin/ 下的启动脚本放进载荷，
# 这里只需指明怎么调用它。必须用 exec 启动真正的二进制，否则 PID 记错。
LOG_FILE="${TRIM_PKGVAR}/${TRIM_APPNAME}.log"
PID_FILE="${TRIM_PKGVAR}/${TRIM_APPNAME}.pid"

SERVICE_COMMAND="${TRIM_APPDEST}/bin/APP_SLUG-server ${TRIM_PKGVAR}"
SVC_CWD="${TRIM_PKGVAR}"
SVC_WAIT_TIMEOUT=20
EOF
sed -i.bak "s/APP_SLUG/${SLUG}/g" "${APP_DIR}/fnos/cmd/service-setup"
rm -f "${APP_DIR}/fnos/cmd/service-setup.bak"

mkdir -p "${APP_DIR}/fnos/bin"
cat > "${APP_DIR}/fnos/bin/${SLUG}-server" <<'EOF'
#!/bin/sh
# 启动包装脚本：设置环境变量后 exec 真正的二进制。
# $1 = 数据目录（TRIM_PKGVAR）
set -e
APP_DIR="${TRIM_APPDEST}"
DATA_DIR="${1:-${TRIM_PKGVAR}}"
PORT="${TRIM_SERVICE_PORT}"

export HOME="${DATA_DIR}"
export TZ="${TZ:-Asia/Shanghai}"

cd "${APP_DIR}"
# TODO: 换成真实的启动命令，注意必须用 exec
exec ./APP_SLUG --data "${DATA_DIR}" --port "${PORT}"
EOF
sed -i.bak "s/APP_SLUG/${SLUG}/g" "${APP_DIR}/fnos/bin/${SLUG}-server"
rm -f "${APP_DIR}/fnos/bin/${SLUG}-server.bak"
chmod +x "${APP_DIR}/fnos/bin/${SLUG}-server"
else
cat > "${APP_DIR}/fnos/cmd/service-setup" <<'EOF'
#!/bin/bash
# Docker 模式：容器启停由 fnOS 平台管理（config/resource 的 docker-project），
# 这里只做安装期的一次性准备。
service_postinst() {
    mkdir -p "${TRIM_PKGVAR}/data" 2>/dev/null || true
}
EOF

cat > "${APP_DIR}/fnos/docker/docker-compose.yaml" <<'EOF'
# ${VERSION} 在构建时被 build.sh 替换成真实版本号。
# 端口必须用 ${TRIM_SERVICE_PORT}，否则用户在向导里改端口不会生效。
services:
  APP_SLUG:
    image: docker.io/CHANGE_ME:${VERSION}
    container_name: APP_SLUG
    ports:
      - "${TRIM_SERVICE_PORT}:CHANGE_ME_PORT"
    volumes:
      - ${TRIM_PKGVAR:?}/data:/data
    environment:
      - TZ=Asia/Shanghai
    restart: unless-stopped
EOF
sed -i.bak "s/APP_SLUG/${SLUG}/g" "${APP_DIR}/fnos/docker/docker-compose.yaml"
rm -f "${APP_DIR}/fnos/docker/docker-compose.yaml.bak"
fi

# ------------------------------------------------------------------------------
# config/privilege + config/resource
# ------------------------------------------------------------------------------
cat > "${APP_DIR}/fnos/config/privilege" <<EOF
{
    "defaults": {
        "run-as": "package"
    },
    "username": "${SLUG}",
    "groupname": "${SLUG}"
}
EOF

if [ "${MODE}" = "docker" ]; then
cat > "${APP_DIR}/fnos/config/resource" <<EOF
{
    "port-config": {
        "protocol-file": "${SLUG}.sc"
    },
    "docker-project": {
        "projects": [
            {
                "name": "${SLUG}",
                "path": "docker"
            }
        ]
    }
}
EOF
else
cat > "${APP_DIR}/fnos/config/resource" <<EOF
{
    "port-config": {
        "protocol-file": "${SLUG}.sc"
    },
    "data-share": {
        "shares": [
            {
                "name": "${DISPLAY_NAME}",
                "permission": {
                    "rw": ["${SLUG}"]
                }
            }
        ]
    },
    "systemd-unit": {}
}
EOF
fi

# ------------------------------------------------------------------------------
# ui/config + 防火墙规则
# ------------------------------------------------------------------------------
cat > "${APP_DIR}/fnos/ui/config" <<EOF
{
    ".url": {
        "${SLUG}.Application": {
            "title": "${DISPLAY_NAME}",
            "desc": "${DISPLAY_NAME}",
            "icon": "images/{0}.png",
            "type": "url",
            "port": "${PORT}",
            "protocol": "http",
            "url": "/",
            "allUsers": true
        }
    }
}
EOF

cat > "${APP_DIR}/fnos/${SLUG}.sc" <<EOF
[${DISPLAY_NAME}]
title="${DISPLAY_NAME}"
desc="${DISPLAY_NAME}"
port_forward="yes"
src.ports="${PORT}/tcp"
dst.ports="${PORT}/tcp"
EOF

# ------------------------------------------------------------------------------
# health.json — 安装后探活配置（供 L3 测试与人工排查）
# ------------------------------------------------------------------------------
cat > "${APP_DIR}/fnos/health.json" <<EOF
{
    "type": "http",
    "path": "/",
    "expect_status": [200, 301, 302, 401, 403],
    "startup_timeout_seconds": 60,
    "note": "TODO: 换成能代表服务已就绪的路径"
}
EOF

# ------------------------------------------------------------------------------
# 图标：先放占位图，必须替换
# ------------------------------------------------------------------------------
for pair in "ICON.PNG:64" "ICON_256.PNG:256"; do
    name="${pair%%:*}"; size="${pair##*:}"
    if [ -f "${REPO_ROOT}/shared/template/ICON_${size}.PNG" ]; then
        cp "${REPO_ROOT}/shared/template/ICON_${size}.PNG" "${APP_DIR}/fnos/${name}"
    fi
done
if [ -f "${REPO_ROOT}/shared/template/64.png" ]; then
    cp "${REPO_ROOT}/shared/template/64.png" "${APP_DIR}/fnos/ui/images/64.png"
fi

# ------------------------------------------------------------------------------
# CHANGELOG / README
# ------------------------------------------------------------------------------
cat > "${APP_DIR}/CHANGELOG.md" <<EOF
## $(date +%Y-%m-%d)

- 首次发布
EOF

cat > "${APP_DIR}/README.md" <<EOF
# ${DISPLAY_NAME} for fnOS

TODO: 说明这个应用做什么、数据存在哪、默认端口是什么。

- 上游项目: TODO
- 默认端口: ${PORT}
- 打包模式: ${MODE}

## 本地构建

\`\`\`bash
bash scripts/apps/${SLUG}/build.sh
bash scripts/build-fpk.sh ${SLUG} app.tgz
\`\`\`
EOF

# ------------------------------------------------------------------------------
# 构建合约
# ------------------------------------------------------------------------------
cat > "${CONTRACT_DIR}/meta.env" <<EOF
FILE_PREFIX=${SLUG}
RELEASE_TITLE="${DISPLAY_NAME}"
DEFAULT_PORT=${PORT}
HOMEPAGE_URL="TODO"
CATEGORY=system
SUPPORTED_ARCH="x86 arm"
EOF

cat > "${CONTRACT_DIR}/get-latest-version.sh" <<'EOF'
#!/bin/bash
# 解析上游最新版本。输出 VERSION=<版本>（必须），可选 FULL_VERSION / UPSTREAM_TAG。
# $1 为用户指定的版本覆盖值，为空时自动探测。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/../../lib/gh-api.sh"

INPUT_VERSION="${1:-}"

# TODO: 换成真实的上游仓库或镜像
UPSTREAM_REPO="owner/repo"

if [ -n "${INPUT_VERSION}" ]; then
    VERSION="${INPUT_VERSION}"
else
    TAG="$(gh_latest_tag "${UPSTREAM_REPO}")" || {
        echo "无法解析 ${UPSTREAM_REPO} 的最新版本" >&2
        exit 1
    }
    VERSION="${TAG#v}"
fi

[ -n "${VERSION}" ] && [ "${VERSION}" != "null" ] || {
    echo "版本解析结果为空" >&2
    exit 1
}

emit_version "${VERSION}" "" "${TAG:-}"
EOF
chmod +x "${CONTRACT_DIR}/get-latest-version.sh"

if [ "${MODE}" = "docker" ]; then
cat > "${CONTRACT_DIR}/build.sh" <<'EOF'
#!/bin/bash
# Docker 模式：只需把 compose 里的 ${VERSION} 替换掉，连同 ui 一起打成 app.tgz。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
. "${REPO_ROOT}/scripts/lib/common.sh"

SLUG="$(basename "${SCRIPT_DIR}")"
VERSION="${VERSION:-}"
[ -n "${VERSION}" ] || die "VERSION 未设置"

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

mkdir -p "${WORK}/docker"
sed "s/\${VERSION}/${VERSION}/g" \
    "${REPO_ROOT}/apps/${SLUG}/fnos/docker/docker-compose.yaml" \
    > "${WORK}/docker/docker-compose.yaml"

cp -a "${REPO_ROOT}/apps/${SLUG}/fnos/ui" "${WORK}/ui"

pack_app_tgz "${WORK}" "${REPO_ROOT}/app.tgz"
EOF
else
cat > "${CONTRACT_DIR}/build.sh" <<'EOF'
#!/bin/bash
# 原生模式：下载上游产物 -> 组装 -> 打成 app.tgz。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
. "${REPO_ROOT}/scripts/lib/common.sh"

SLUG="$(basename "${SCRIPT_DIR}")"
VERSION="${VERSION:-}"
[ -n "${VERSION}" ] || die "VERSION 未设置"

fnos_arch_vars
require_cmd curl tar

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
cd "${WORK}"

# TODO: 换成真实下载地址（注意用 ${TARBALL_ARCH} 支持双架构）
URL="https://example.com/${SLUG}-${VERSION}-linux-${TARBALL_ARCH}.tar.gz"
dl "${URL}" pkg.tar.gz gzip
tar -xzf pkg.tar.gz

mkdir -p app_root/bin app_root/ui
# TODO: 把二进制放进 app_root/，启动包装脚本放进 app_root/bin/
cp -a "${REPO_ROOT}/apps/${SLUG}/fnos/bin/." app_root/bin/
cp -a "${REPO_ROOT}/apps/${SLUG}/fnos/ui/." app_root/ui/
chmod +x app_root/bin/*

pack_app_tgz "${WORK}/app_root" "${REPO_ROOT}/app.tgz"
EOF
fi
chmod +x "${CONTRACT_DIR}/build.sh"

cat > "${CONTRACT_DIR}/release-notes.tpl" <<'EOF'
自动构建的 fnOS 安装包

- 基于 ${RELEASE_TITLE} ${VERSION}
- 默认端口: ${DEFAULT_PORT}${REVISION_NOTE}
${CHANGELOG}

**下载**:
- [${FILE_PREFIX}_${FPK_VERSION}_x86.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_x86.fpk)
- [${FILE_PREFIX}_${FPK_VERSION}_arm.fpk](https://github.com/kylin7226/fnos-apps/releases/download/${RELEASE_TAG}/${FILE_PREFIX}_${FPK_VERSION}_arm.fpk)
EOF

info "已生成 apps/${SLUG}/ 与 scripts/apps/${SLUG}/"
cat <<EOF

下一步：
  1. 放入真实图标（64x64 与 256x256 PNG）
     apps/${SLUG}/fnos/ICON.PNG
     apps/${SLUG}/fnos/ICON_256.PNG
     apps/${SLUG}/fnos/ui/images/64.png
  2. 填写 manifest 的 desc
  3. 实现 scripts/apps/${SLUG}/get-latest-version.sh 的上游地址
  4. 实现 scripts/apps/${SLUG}/build.sh 的下载与组装
  5. 校验: bash scripts/static-check.sh ${SLUG}
EOF
