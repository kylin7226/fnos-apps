#!/bin/bash
# 解析 Certimate 最新版本。
# 注意上游仓库已从 usual2970/certimate 迁移到 certimate-go/certimate，
# 老仓库停在 v0.3.19 且 release 无附件，不能再用。
# 上游 tag 形如 v0.4.39。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/../../lib/gh-api.sh"

INPUT_VERSION="${1:-}"
UPSTREAM_REPO="certimate-go/certimate"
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
