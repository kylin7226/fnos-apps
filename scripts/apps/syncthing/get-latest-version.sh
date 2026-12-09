#!/bin/bash
# 解析 Syncthing 最新版本：上游 tag 形如 v1.27.10
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "${SCRIPT_DIR}/../../lib/gh-api.sh"

INPUT_VERSION="${1:-}"
TAG=""

if [ -n "${INPUT_VERSION}" ]; then
    VERSION="${INPUT_VERSION#v}"
else
    TAG="$(gh_latest_tag syncthing/syncthing)" || {
        echo "无法解析 syncthing 最新版本" >&2
        exit 1
    }
    VERSION="${TAG#v}"
fi

[ -n "${VERSION}" ] && [ "${VERSION}" != "null" ] || { echo "版本为空" >&2; exit 1; }

emit_version "${VERSION}" "" "${TAG}"
