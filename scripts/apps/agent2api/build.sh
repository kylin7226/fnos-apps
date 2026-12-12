#!/bin/bash
# Agent2API 构建：上游是 tar.gz，内含单个动态链接二进制 + 前端静态文件 ui/。
# 资产名不带版本号（agent2api-server-linux-<arch>.tar.gz），版本只体现在 tag 上。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
. "${REPO_ROOT}/scripts/lib/common.sh"

SLUG="agent2api"
VERSION="${VERSION:-}"
[ -n "${VERSION}" ] || die "VERSION 未设置"

fnos_arch_vars
require_cmd curl tar

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
cd "${WORK}"

URL="https://github.com/aimod-cc/Agent2API/releases/download/v${VERSION}/agent2api-server-linux-${TARBALL_ARCH}.tar.gz"
dl "${URL}" pkg.tar.gz gzip

# 上游同时发布 .sha256。dl 只做 gzip 完整性校验，拦不住「完整但内容不对」的包，
# 所以这里再对一次官方摘要——供应链这一环不该省。
EXPECTED="$(curl -fsSL --retry 3 --retry-all-errors "${URL}.sha256" 2>/dev/null \
    | awk '{print $1}' | head -1 || true)"
if [ -n "${EXPECTED}" ]; then
    ACTUAL="$(shasum -a 256 pkg.tar.gz 2>/dev/null | awk '{print $1}' \
        || sha256sum pkg.tar.gz | awk '{print $1}')"
    [ "${ACTUAL}" = "${EXPECTED}" ] \
        || die "sha256 不匹配：官方 ${EXPECTED}，实际 ${ACTUAL}"
    log_info "sha256 校验通过"
else
    log_warn "取不到官方 .sha256，跳过摘要校验"
fi

mkdir -p src
tar -xzf pkg.tar.gz -C src

# 上游当前是扁平布局（二进制与 ui/ 都在根），但 README 里出现过
# 「解压后 cd 进子目录」的写法，所以两种布局都要认。
BIN="$(find src -maxdepth 3 -type f -name 'agent2api-server' | head -1)"
UI_DIR="$(find src -maxdepth 3 -type d -name 'ui' | head -1)"
[ -n "${BIN}" ] || die "包内找不到 agent2api-server"
[ -n "${UI_DIR}" ] || die "包内找不到 ui/ 目录（面板静态文件）"

# 二进制约 55MB，明显偏小说明下载被截断或包结构变了
BIN_SIZE=$(wc -c < "${BIN}" | tr -d ' ')
[ "${BIN_SIZE}" -gt 20971520 ] || die "agent2api-server 仅 ${BIN_SIZE} 字节，疑似下载或解压失败"

mkdir -p app_root/bin
cp "${BIN}" app_root/agent2api-server
chmod +x app_root/agent2api-server
cp -a "${UI_DIR}" app_root/ui

cp "${REPO_ROOT}/apps/${SLUG}/fnos/bin/${SLUG}-server" app_root/bin/
chmod +x app_root/bin/*

# 上游是 AGPL-3.0。我们只重新组织目录、不改代码，属于「转分发」，
# 所以许可证原文必须随包一起走。
cp "${REPO_ROOT}/apps/${SLUG}/THIRD-PARTY/LICENSE" app_root/LICENSE

pack_app_tgz "${WORK}/app_root" "${REPO_ROOT}/app.tgz"
