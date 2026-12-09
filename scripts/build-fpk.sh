#!/bin/bash
# ==============================================================================
# build-fpk.sh — 通用 fnOS 应用打包器
#
# 把「已组装好的 app.tgz」+「应用元数据」+「共享生命周期框架」合并成一个 .fpk。
#
# 用法:
#   ./scripts/build-fpk.sh <app-slug> <app.tgz> [version] [platform]
#
#   app-slug   应用目录名（apps/<slug>/）
#   app.tgz    载荷包（由 scripts/apps/<slug>/build.sh 产出）
#   version    覆盖 manifest 中的 version（可选）
#   platform   覆盖 manifest 中的 platform，x86 / arm（可选）
#
# 环境变量:
#   OUTPUT_DIR  产物输出目录，默认 <repo>/dist
#   FPK_VERSION 额外写入 manifest 的 fpk_version 字段（用于 -rN 修订号）
#
# 产物: <OUTPUT_DIR>/<appname>_<version>_<platform>.fpk
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SHARED_DIR="${REPO_ROOT}/shared"

APP_SLUG="${1:-}"
APP_TGZ="${2:-}"
VERSION="${3:-}"
PLATFORM="${4:-}"

OUTPUT_DIR="${OUTPUT_DIR:-${REPO_ROOT}/dist}"

RED=$'\033[0;31m'
GREEN=$'\033[0;32m'
YELLOW=$'\033[1;33m'
NC=$'\033[0m'

info() { echo "${GREEN}[INFO]${NC} $*"; }
warn() { echo "${YELLOW}[WARN]${NC} $*" >&2; }
die()  { echo "${RED}[ERROR]${NC} $*" >&2; exit 1; }

usage() {
    sed -n '3,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
    exit 1
}

# ------------------------------------------------------------------------------
# 1. 参数与前置校验
# ------------------------------------------------------------------------------
[ -z "${APP_SLUG}" ] && usage
[ -z "${APP_TGZ}" ] && usage

APP_DIR="${REPO_ROOT}/apps/${APP_SLUG}"
MANIFEST_SRC="${APP_DIR}/fnos/manifest"

[ -d "${APP_DIR}/fnos" ] || die "应用目录不存在: apps/${APP_SLUG}/fnos"
[ -f "${MANIFEST_SRC}" ] || die "缺少 manifest: apps/${APP_SLUG}/fnos/manifest"
[ -f "${APP_TGZ}" ]      || die "app.tgz 不存在: ${APP_TGZ}"
[ -d "${APP_DIR}/fnos/cmd" ]    || die "缺少目录: apps/${APP_SLUG}/fnos/cmd"
[ -d "${APP_DIR}/fnos/config" ] || die "缺少目录: apps/${APP_SLUG}/fnos/config"
[ -d "${APP_DIR}/fnos/ui" ]     || die "缺少目录: apps/${APP_SLUG}/fnos/ui"
[ -f "${APP_DIR}/fnos/ICON.PNG" ]     || die "缺少图标: apps/${APP_SLUG}/fnos/ICON.PNG (64x64)"
[ -f "${APP_DIR}/fnos/ICON_256.PNG" ] || die "缺少图标: apps/${APP_SLUG}/fnos/ICON_256.PNG (256x256)"

# manifest 必填字段
for key in appname version display_name service_port source desc; do
    grep -qE "^${key}[[:space:]]*=" "${MANIFEST_SRC}" \
        || die "manifest 缺少必填字段: ${key}"
done

APPNAME="$(sed -n "s/^appname[[:space:]]*=[[:space:]]*//p" "${MANIFEST_SRC}" | head -1 | tr -d ' ')"
[ -n "${APPNAME}" ] || die "无法从 manifest 读取 appname"

IS_DOCKER=0
[ -d "${APP_DIR}/fnos/docker" ] && IS_DOCKER=1

# 原生应用的载荷必须像样；Docker 应用只有 compose + ui，体积天然很小
if [ "${IS_DOCKER}" -eq 0 ]; then
    TGZ_SIZE=$(wc -c < "${APP_TGZ}" | tr -d ' ')
    if [ "${TGZ_SIZE}" -lt 10240 ]; then
        die "app.tgz 仅 ${TGZ_SIZE} 字节，疑似下载失败或组装为空（原生应用要求 >10KB）"
    fi
fi

info "打包 ${APPNAME}（$([ "${IS_DOCKER}" -eq 1 ] && echo Docker 容器模式 || echo 原生二进制模式)）"

# ------------------------------------------------------------------------------
# 2. 计算载荷校验和（fnOS 靠它校验 app.tgz 完整性）
# ------------------------------------------------------------------------------
if command -v md5sum >/dev/null 2>&1; then
    CHECKSUM="$(md5sum "${APP_TGZ}" | cut -d' ' -f1)"
else
    CHECKSUM="$(md5 -q "${APP_TGZ}")"
fi

# ------------------------------------------------------------------------------
# 3. 组装包目录
# ------------------------------------------------------------------------------
WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/fnos-fpk.XXXXXX")"
trap 'rm -rf "${WORK_DIR}"' EXIT
PKG="${WORK_DIR}/package"
mkdir -p "${PKG}/cmd"

# 3.1 载荷
cp "${APP_TGZ}" "${PKG}/app.tgz"

# 3.2 共享生命周期框架（.md 等文档不进包）
for f in "${SHARED_DIR}"/cmd/*; do
    [ -f "${f}" ] || continue
    case "${f}" in
        *.md|*.MD|*.txt) continue ;;
    esac
    cp "${f}" "${PKG}/cmd/"
done

# 3.3 应用自有脚本覆盖同名共享脚本（overlay：只写差异）
if [ -n "$(ls -A "${APP_DIR}/fnos/cmd" 2>/dev/null)" ]; then
    cp -a "${APP_DIR}/fnos/cmd/." "${PKG}/cmd/"
fi
chmod +x "${PKG}"/cmd/* 2>/dev/null || true

# 3.4 权限与资源配置
cp -a "${APP_DIR}/fnos/config" "${PKG}/"

# 3.5 种子数据：安装时同步进 TRIM_PKGVAR，升级时绝不覆盖用户数据
if [ -d "${APP_DIR}/var" ] && [ -n "$(ls -A "${APP_DIR}/var" 2>/dev/null)" ]; then
    cp -a "${APP_DIR}/var" "${PKG}/"
fi

# 3.6 向导：应用优先，回落共享（共享的卸载向导提供「是否删除数据」选项）
if [ -d "${APP_DIR}/fnos/wizard" ]; then
    cp -a "${APP_DIR}/fnos/wizard" "${PKG}/"
elif [ -d "${SHARED_DIR}/wizard" ]; then
    cp -a "${SHARED_DIR}/wizard" "${PKG}/"
fi

# 3.7 防火墙端口转发规则
for sc in "${APP_DIR}"/fnos/*.sc; do
    [ -f "${sc}" ] || continue
    cp "${sc}" "${PKG}/"
done

# 3.8 图标
cp "${APP_DIR}"/fnos/ICON*.PNG "${PKG}/"

# 3.9 桌面入口
cp -a "${APP_DIR}/fnos/ui" "${PKG}/"

# 3.10 256 图标由 ICON_256.PNG 派生，仓库里不重复存一份
if [ -d "${PKG}/ui/images" ] && [ -f "${PKG}/ICON_256.PNG" ]; then
    cp "${PKG}/ICON_256.PNG" "${PKG}/ui/images/256.png"
fi

# ------------------------------------------------------------------------------
# 4. 生成 manifest
# ------------------------------------------------------------------------------
cp "${MANIFEST_SRC}" "${PKG}/manifest"

set_key() {
    local key="$1" value="$2" file="${PKG}/manifest"
    if grep -qE "^${key}[[:space:]]*=" "${file}"; then
        # 只替换等号右边，保留原有的键名与对齐空格
        sed -i.bak "s|^\(${key}[[:space:]]*=\).*|\1 ${value}|" "${file}"
        rm -f "${file}.bak"
    else
        printf '%s%*s= %s\n' "${key}" $((22 - ${#key})) "" "${value}" >> "${file}"
    fi
}

[ -n "${VERSION}" ]  && set_key version  "${VERSION}"
[ -n "${PLATFORM}" ] && set_key platform "${PLATFORM}"
set_key checksum "${CHECKSUM}"
[ -n "${FPK_VERSION:-}" ] && set_key fpk_version "${FPK_VERSION}"

# ------------------------------------------------------------------------------
# 5. 定名并打包
# ------------------------------------------------------------------------------
MANIFEST_VERSION="$(sed -n 's/^version[[:space:]]*=[[:space:]]*//p' "${PKG}/manifest" | head -1 | tr -d ' ')"
MANIFEST_PLATFORM="$(sed -n 's/^platform[[:space:]]*=[[:space:]]*//p' "${PKG}/manifest" | head -1 | tr -d ' ')"
MANIFEST_PLATFORM="${MANIFEST_PLATFORM:-x86}"

[ -n "${MANIFEST_VERSION}" ] || die "manifest 的 version 为空"

FPK_NAME="${APPNAME}_${MANIFEST_VERSION}_${MANIFEST_PLATFORM}.fpk"
mkdir -p "${OUTPUT_DIR}"
FPK_PATH="$(cd "${OUTPUT_DIR}" && pwd)/${FPK_NAME}"

# 打包前最后一道自检：缺任何一个都装不上
for required in app.tgz manifest cmd config ICON.PNG ICON_256.PNG; do
    [ -e "${PKG}/${required}" ] || die "打包校验失败：缺少 ${required}"
done

( cd "${PKG}" && tar -czf "${FPK_PATH}" * )

info "已生成: ${FPK_PATH} ($(du -h "${FPK_PATH}" | cut -f1))"
echo "${FPK_NAME}"
