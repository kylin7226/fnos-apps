#!/bin/bash
# 解析 Ignis Docker 镜像的最新版本：Docker Hub nobbe/ignis
# 只取纯数字 X.Y.Z tag，跳过 latest / beta / hotfix 等滚动或特殊标签。
# （上游 GitHub release tag 形如 v0.9.1+obsidian.1.15.1，带 obsidian 后缀，
#   而镜像 tag 是干净的 0.9.1，故以 Docker Hub 为准。）
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/../../lib/gh-api.sh"

INPUT_VERSION="${1:-}"
TAG=""

if [ -n "${INPUT_VERSION}" ]; then
    VERSION="${INPUT_VERSION#v}"
else
    TAG="$(dockerhub_latest_tag nobbe/ignis '^[0-9]+\.[0-9]+\.[0-9]+$')" || {
        echo "无法解析 ignis 最新版本" >&2
        exit 1
    }
    VERSION="${TAG#v}"
fi

[ -n "${VERSION}" ] && [ "${VERSION}" != "null" ] || { echo "版本为空" >&2; exit 1; }

emit_version "${VERSION}" "" "${TAG}"
