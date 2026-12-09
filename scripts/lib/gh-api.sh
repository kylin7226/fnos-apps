#!/bin/bash
# ==============================================================================
# scripts/lib/gh-api.sh — 解析上游最新版本
#
# 优先用 GitHub API（带 token 时限额 5000/h，匿名 60/h），
# 失败时回落到 gh CLI，再失败则返回非 0 让调用方决定是否中止。
# ==============================================================================

GH_API_TOKEN="${GITHUB_TOKEN:-${GH_TOKEN:-}}"

# 输出仓库最新 release 的 tag 名（原样，含 v 前缀）
# 用法: gh_latest_tag <owner/repo>
gh_latest_tag() {
    local repo="$1" tag=""

    if [ -n "${GH_API_TOKEN}" ]; then
        tag="$(curl -fsSL --retry 3 --retry-all-errors \
            -H "Authorization: Bearer ${GH_API_TOKEN}" \
            -H "Accept: application/vnd.github+json" \
            "https://api.github.com/repos/${repo}/releases/latest" 2>/dev/null \
            | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -1)"
    fi

    if [ -z "${tag}" ] && command -v gh >/dev/null 2>&1; then
        tag="$(gh release view --repo "${repo}" --json tagName -q .tagName 2>/dev/null || true)"
    fi

    if [ -z "${tag}" ]; then
        tag="$(curl -fsSL --retry 3 --retry-all-errors \
            "https://api.github.com/repos/${repo}/releases/latest" 2>/dev/null \
            | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -1)"
    fi

    # 兜底：走 releases/latest 的 302 跳转拿 tag。
    # 匿名 API 限额只有 60 次/小时，本地反复构建很容易打满（CI 里有 token 不受影响）。
    # 这条路径不经过 API，没有限额，也不需要认证。
    if [ -z "${tag}" ]; then
        local loc
        loc="$(curl -sI --max-time 20 "https://github.com/${repo}/releases/latest" 2>/dev/null \
            | tr -d '\r' | sed -n 's/^[Ll]ocation:[[:space:]]*//p' | head -1)"
        case "${loc}" in
            */releases/tag/*) tag="${loc##*/releases/tag/}" ;;
        esac
    fi

    [ -n "${tag}" ] && [ "${tag}" != "null" ] || return 1
    printf '%s\n' "${tag}"
}

# 输出 Docker Hub 镜像的最新 tag（仅限 library 或指定仓库）
# 用法: dockerhub_latest_tag <repo> [tag 过滤正则]
dockerhub_latest_tag() {
    local repo="$1" pattern="${2:-.}"
    curl -fsSL --retry 3 --retry-all-errors \
        "https://hub.docker.com/v2/repositories/${repo}/tags?page_size=100&ordering=last_updated" 2>/dev/null \
        | tr ',' '\n' \
        | sed -n 's/.*"name":"\([^"]*\)".*/\1/p' \
        | grep -E "${pattern}" \
        | head -1
}

# 把版本写进 GITHUB_OUTPUT（本地运行时只打印）
emit_version() {
    local version="$1" full="${2:-}" upstream="${3:-}"
    echo "VERSION=${version}"
    if [ -n "${GITHUB_OUTPUT:-}" ]; then
        echo "version=${version}" >> "${GITHUB_OUTPUT}"
        [ -n "${full}" ] && echo "full_version=${full}" >> "${GITHUB_OUTPUT}"
        [ -n "${upstream}" ] && echo "upstream_tag=${upstream}" >> "${GITHUB_OUTPUT}"
    fi
}
