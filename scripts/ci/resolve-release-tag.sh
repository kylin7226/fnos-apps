#!/bin/bash
# ==============================================================================
# scripts/ci/resolve-release-tag.sh — 决定本次发布用哪个 tag
#
# 标签规范: <slug>/v<version>，同一版本重发时追加 -r1 / -r2 ...
# 例: syncthing/v1.27.10、syncthing/v1.27.10-r1
#
# 用法: resolve-release-tag.sh <app> <version> <event_name> [revision]
#   输出（写 GITHUB_OUTPUT，本地运行时打印）:
#     release_tag   最终标签
#     should_build  true / false（已存在则跳过，保证幂等）
#     fpk_version   写进文件名与 manifest 的版本（含 -rN）
# ==============================================================================
set -euo pipefail

APP="${1:-}"
VERSION="${2:-}"
EVENT="${3:-workflow_dispatch}"
REVISION="${4:-}"

die() { echo "[tag] $*" >&2; exit 1; }

emit() {
    if [ -n "${GITHUB_OUTPUT:-}" ]; then
        echo "$1=$2" >> "${GITHUB_OUTPUT}"
    fi
    echo "$1=$2"
}

[ -n "${APP}" ] || die "缺少 app"
[ -n "${VERSION}" ] || die "缺少 version"

# 上游查询失败时 jq/sed 可能吐出字面量 "null"，绝不能拿它发版
[ "${VERSION}" != "null" ] || die "版本解析为 null，上游查询可能失败，拒绝发布"

# 版本里混进 \r 等控制字符会污染文件名（上游 manifest 用 CRLF 时真会这样）
case "${VERSION}" in
    *[!A-Za-z0-9._+-]*) die "版本号含非法字符: ${VERSION}" ;;
esac

BASE_TAG="${APP}/v${VERSION}"

# 查已有 tag。git ls-remote 没有分页上限，比 gh release list 可靠；
# gh 只作为补充，不能拿它「没查到」当作不存在。
GIT_TAGS=""
if GIT_OK=1; GIT_TAGS="$(git ls-remote --tags origin \
        "refs/tags/${BASE_TAG}" "refs/tags/${BASE_TAG}-r*" 2>/dev/null \
        | awk '{print $2}' | sed 's|^refs/tags/||; s|\^{}$||')"; then
    :
else
    GIT_OK=0
fi

RELEASE_TAGS=""
if command -v gh >/dev/null 2>&1; then
    RELEASE_TAGS="$(gh release list --limit 1000 --json tagName \
        -q ".[] | .tagName | select(startswith(\"${BASE_TAG}\"))" 2>/dev/null || true)"
fi

EXISTING="$(printf '%s\n%s\n' "${GIT_TAGS}" "${RELEASE_TAGS}" \
    | awk -v b="${BASE_TAG}" 'NF && ($0==b || index($0, b"-r")==1)' | sort -u)"

if [ -n "${REVISION}" ]; then
    TAG="${BASE_TAG}-${REVISION}"
elif [ "${EVENT}" = "schedule" ]; then
    # 定时任务只负责发现新上游版本，已发布过的直接跳过
    if [ -n "${EXISTING}" ]; then
        emit release_tag "${BASE_TAG}"
        emit should_build false
        emit fpk_version "${VERSION}"
        exit 0
    fi
    TAG="${BASE_TAG}"
else
    if [ -n "${EXISTING}" ]; then
        HIGHEST="$(printf '%s\n' "${EXISTING}" | awk -v b="${BASE_TAG}" '
            index($0, b"-r")==1 { r = substr($0, length(b) + 3); if (r ~ /^[0-9]+$/) print r + 0 }
        ' | sort -n | tail -1)"
        TAG="${BASE_TAG}-r$(( ${HIGHEST:-0} + 1 ))"
    else
        TAG="${BASE_TAG}"
    fi
fi

if [ "${GIT_OK}" -eq 0 ] && [ "${EVENT}" != "schedule" ]; then
    die "无法查询远程标签，状态未知，拒绝发布（避免重复发版）"
fi

if command -v gh >/dev/null 2>&1 && gh release view "${TAG}" >/dev/null 2>&1; then
    emit release_tag "${TAG}"
    emit should_build false
    emit fpk_version "${TAG#"${APP}/v"}"
    exit 0
fi

emit release_tag "${TAG}"
emit should_build true
emit fpk_version "${TAG#"${APP}/v"}"
