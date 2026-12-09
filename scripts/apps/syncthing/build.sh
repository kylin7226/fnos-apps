#!/bin/bash
# Syncthing 构建：下载官方 tar.gz -> 取二进制 + 启动脚本 + ui -> app.tgz
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
. "${REPO_ROOT}/scripts/lib/common.sh"

SLUG="syncthing"
VERSION="${VERSION:-}"
[ -n "${VERSION}" ] || die "VERSION 未设置"

fnos_arch_vars
require_cmd curl tar

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
cd "${WORK}"

URL="https://github.com/syncthing/syncthing/releases/download/v${VERSION}/syncthing-linux-${TARBALL_ARCH}-v${VERSION}.tar.gz"
dl "${URL}" src.tar.gz gzip
tar -xzf src.tar.gz

mkdir -p app_root/bin app_root/ui

# 二进制 >1MB 才算下载完整，防止半截解压产出空包
BIN_PATH="$(find . -path "./syncthing-linux-*/syncthing" -type f -size +1M -print -quit)"
[ -n "${BIN_PATH}" ] || die "解压后找不到 syncthing 二进制（>1MB）"

cp "${BIN_PATH}" app_root/syncthing
chmod +x app_root/syncthing

cp "${REPO_ROOT}/apps/${SLUG}/fnos/bin/${SLUG}-server" app_root/bin/
chmod +x app_root/bin/*
cp -a "${REPO_ROOT}/apps/${SLUG}/fnos/ui/." app_root/ui/

pack_app_tgz "${WORK}/app_root" "${REPO_ROOT}/app.tgz"
