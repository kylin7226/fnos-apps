#!/bin/bash
# 解析 Agent2API 最新版本。
# 上游 tag 形如 v3.6.8；发布资产名不带版本号（agent2api-server-linux-amd64.tar.gz），
# 所以版本只能从 tag 取，不能从文件名推。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/../../lib/gh-api.sh"

INPUT_VERSION="${1:-}"
UPSTREAM_REPO="aimod-cc/Agent2API"
TAG=""

if [ -n "${INPUT_VERSION}" ]; then
    VERSION="${INPUT_VERSION#v}"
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

emit_version "${VERSION}" "" "${TAG}"
