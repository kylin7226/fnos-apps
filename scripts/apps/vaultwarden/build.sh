#!/bin/bash
# Vaultwarden 构建（Docker 模式）：替换 compose 里的 ${VERSION}，连同 ui 打成 app.tgz。
# 载荷只有几十 KB，镜像在用户安装时由 fnOS 拉取。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
. "${REPO_ROOT}/scripts/lib/common.sh"

SLUG="vaultwarden"
VERSION="${VERSION:-}"
[ -n "${VERSION}" ] || die "VERSION 未设置"

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

mkdir -p "${WORK}/docker"
sed "s/\${VERSION}/${VERSION}/g" \
    "${REPO_ROOT}/apps/${SLUG}/fnos/docker/docker-compose.yaml" \
    > "${WORK}/docker/docker-compose.yaml"

# 构建后自检：占位符必须已被替换，否则用户会拉到 latest
grep -q '\${VERSION}' "${WORK}/docker/docker-compose.yaml" \
    && die "compose 中的 \${VERSION} 未被替换"

cp -a "${REPO_ROOT}/apps/${SLUG}/fnos/ui" "${WORK}/ui"

pack_app_tgz "${WORK}" "${REPO_ROOT}/app.tgz"
