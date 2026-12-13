#!/bin/bash
# 解析 Agent2API Docker 镜像的最新版本：Docker Hub aimodcc/agent2api
# 只取纯数字 X.Y.Z tag，跳过 latest / beta 等滚动标签。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/../../lib/gh-api.sh"

INPUT_VERSION="${1:-}"
TAG=""

if [ -n "${INPUT_VERSION}" ]; then
    VERSION="${INPUT_VERSION#v}"
else
    TAG="$(dockerhub_latest_tag aimodcc/agent2api '^[0-9]+\.[0-9]+\.[0-9]+$')" || {
        echo "无法解析 agent2api-docker 最新版本" >&2
        exit 1
    }
    VERSION="${TAG#v}"
fi

[ -n "${VERSION}" ] && [ "${VERSION}" != "null" ] || { echo "版本为空" >&2; exit 1; }

emit_version "${VERSION}" "" "${TAG}"
