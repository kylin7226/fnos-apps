#!/bin/bash
# Certimate 构建：上游是 zip，内含单个静态二进制 + 文档。
# 资产命名 certimate_v<版本>_linux_<arch>.zip，arch 为 amd64 / arm64。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
. "${REPO_ROOT}/scripts/lib/common.sh"

SLUG="certimate"
VERSION="${VERSION:-}"
[ -n "${VERSION}" ] || die "VERSION 未设置"

fnos_arch_vars
require_cmd curl unzip

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
cd "${WORK}"

URL="https://github.com/certimate-go/certimate/releases/download/v${VERSION}/certimate_v${VERSION}_linux_${TARBALL_ARCH}.zip"
dl "${URL}" pkg.zip zip

# 只取二进制，zip 里的 README/LICENSE 不需要进安装包
unzip -q -o pkg.zip certimate

# 二进制约 120MB，低于 50MB 说明解压异常或下载被截断
BIN_SIZE=$(wc -c < certimate | tr -d ' ')
[ "${BIN_SIZE}" -gt 52428800 ] || die "certimate 二进制仅 ${BIN_SIZE} 字节，疑似下载或解压失败"

mkdir -p app_root/bin app_root/ui
cp certimate app_root/certimate
chmod +x app_root/certimate

cp "${REPO_ROOT}/apps/${SLUG}/fnos/bin/${SLUG}-server" app_root/bin/
chmod +x app_root/bin/*
cp -a "${REPO_ROOT}/apps/${SLUG}/fnos/ui/." app_root/ui/

pack_app_tgz "${WORK}/app_root" "${REPO_ROOT}/app.tgz"
