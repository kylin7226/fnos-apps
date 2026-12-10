#!/bin/bash
# ==============================================================================
# build-app.sh — 本地一键构建
#
# 把「解析版本 -> 组装载荷 -> 打包 fpk -> 产物校验」串成一条命令，
# 行为与 CI 一致（CI 走的是同样的脚本，只是分段执行）。
#
# 用法:
#   ./scripts/build-app.sh <slug> [版本] [x86|arm]
#
# 示例:
#   ./scripts/build-app.sh syncthing                 # 最新版，当前机器架构
#   ./scripts/build-app.sh syncthing 1.27.10         # 指定版本
#   ./scripts/build-app.sh syncthing --arch x86      # 指定架构
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

GREEN=$'\033[0;32m'; RED=$'\033[0;31m'; NC=$'\033[0m'
step() { echo ""; echo "${GREEN}==> $*${NC}"; }
die()  { echo "${RED}$*${NC}" >&2; exit 1; }

SLUG="${1:-}"
[ -n "${SLUG}" ] || die "用法: $0 <slug> [版本] [x86|arm]"
shift || true

VERSION=""
ARCH=""
# 不认识的选项直接报错。以前会被当成版本号，一路走到下载阶段才失败，
# 报出来的是「下载失败」，看不出是参数写错了。
while [ $# -gt 0 ]; do
    case "$1" in
        --arch)    [ -n "${2:-}" ] || die "--arch 需要参数（x86 或 arm）"; ARCH="$2"; shift 2 ;;
        --arch=*)  ARCH="${1#--arch=}"; shift ;;
        --*)       die "未知参数: $1（用法: $0 <slug> [版本] [--arch x86|arm]）" ;;
        *)         [ -z "${VERSION}" ] || die "多余的参数: $1（用法: $0 <slug> [版本] [--arch x86|arm]）"
                   VERSION="$1"; shift ;;
    esac
done
case "${ARCH}" in
    ""|x86|arm) ;;
    *) die "架构只能是 x86 或 arm，当前: ${ARCH}" ;;
esac

CONTRACT="${REPO_ROOT}/scripts/apps/${SLUG}"
[ -d "${CONTRACT}" ] || die "找不到构建合约: scripts/apps/${SLUG}"
[ -d "${REPO_ROOT}/apps/${SLUG}" ] || die "找不到应用目录: apps/${SLUG}"

# 架构：未指定则跟随本机
if [ -z "${ARCH}" ]; then
    case "$(uname -m)" in
        x86_64|amd64)  ARCH=x86 ;;
        arm64|aarch64) ARCH=arm ;;
        *) die "无法识别本机架构 $(uname -m)，请用 --arch 指定" ;;
    esac
fi

# 版本：未指定则探测上游最新
if [ -z "${VERSION}" ]; then
    step "解析上游最新版本"
    VERSION="$(bash "${CONTRACT}/get-latest-version.sh" | sed -n 's/^VERSION=//p' | head -1)"
    [ -n "${VERSION}" ] || die "版本解析失败"
fi
export VERSION ARCH

step "构建 ${SLUG} ${VERSION} (${ARCH})"
rm -f "${REPO_ROOT}/app.tgz"
bash "${CONTRACT}/build.sh"
[ -f "${REPO_ROOT}/app.tgz" ] || die "build.sh 没有产出 app.tgz"

step "打包 .fpk"
OUTPUT_DIR="${REPO_ROOT}/dist" bash "${SCRIPT_DIR}/build-fpk.sh" "${SLUG}" app.tgz "${VERSION}" "${ARCH}"

step "校验产物"
FPK="$(ls -t "${REPO_ROOT}"/dist/"${SLUG}"_*_"${ARCH}".fpk 2>/dev/null | head -1)"
[ -n "${FPK}" ] || die "dist/ 下找不到刚生成的 fpk"
bash "${SCRIPT_DIR}/verify-fpk.sh" "${FPK}"

rm -f "${REPO_ROOT}/app.tgz"

step "完成"
echo "产物: ${FPK}"
echo "安装: fnOS 应用中心 → 手动安装 → 选择该文件"
