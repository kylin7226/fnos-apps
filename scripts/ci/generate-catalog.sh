#!/bin/bash
# ==============================================================================
# scripts/ci/generate-catalog.sh — 生成 apps.json
#
# apps.json 是应用目录，供外部（应用中心 / 网页 / 脚本）读取全部应用与下载地址。
# 数据来源：manifest（静态信息）+ GitHub Releases（版本与下载量）。
# 没有 gh 或没有发布记录时，回落到 manifest 里的版本，不会失败。
#
# 用法: ./scripts/ci/generate-catalog.sh [输出路径]
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
OUTPUT="${1:-${REPO_ROOT}/apps.json}"

REPO="kylin7226/fnos-apps"
REPO_URL="https://github.com/${REPO}"

command -v jq >/dev/null 2>&1 || { echo "需要 jq" >&2; exit 1; }

manifest_get() {
    sed -n "s/^$2[[:space:]]*=[[:space:]]*//p" "$1" | head -1 | sed 's/[[:space:]]*$//'
}

# 拉发布记录（失败不致命）
RELEASES="{}"
if command -v gh >/dev/null 2>&1; then
    RELEASES="$(gh release list --repo "${REPO}" --limit 1000 \
        --json tagName,publishedAt,createdAt 2>/dev/null || echo '[]')"
    echo "已获取 $(echo "${RELEASES}" | jq 'length') 条发布记录" >&2
fi

NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
APPS="[]"

for contract in "${REPO_ROOT}"/scripts/apps/*/; do
    [ -f "${contract}/meta.env" ] || continue
    slug="$(basename "${contract}")"
    manifest="${REPO_ROOT}/apps/${slug}/fnos/manifest"
    [ -f "${manifest}" ] || { echo "跳过 ${slug}: 缺少 manifest" >&2; continue; }

    # meta.env 提供展示用元数据
    FILE_PREFIX=""; RELEASE_TITLE=""; DEFAULT_PORT=""; HOMEPAGE_URL=""
    CATEGORY=""; SUPPORTED_ARCH="x86 arm"; POST_INSTALL_NOTE=""
    # shellcheck disable=SC1090
    . "${contract}/meta.env"

    appname="$(manifest_get "${manifest}" appname)"
    display_name="$(manifest_get "${manifest}" display_name)"
    desc="$(manifest_get "${manifest}" desc)"
    service_port="$(manifest_get "${manifest}" service_port)"
    manifest_version="$(manifest_get "${manifest}" version)"
    service_port="${service_port:-${DEFAULT_PORT:-0}}"

    # manifest 的 service_port 允许「逗号分隔多端口 + ${wizard_xxx} 向导变量」，
    # 而 apps.json 的 service_port 是数字字段。取列表里第一个纯数字端口；
    # 向导变量要到安装时才确定，静态拿不到，跳过。
    if ! echo "${service_port}" | grep -qE '^[0-9]+$'; then
        _first=""
        IFS=',' read -r -a _plist <<< "${service_port}"
        for _p in "${_plist[@]}"; do
            echo "${_p}" | grep -qE '^[0-9]+$' || continue
            _first="${_p}"
            break
        done
        service_port="${_first:-0}"
    fi

    [ -d "${REPO_ROOT}/apps/${slug}/fnos/docker" ] && app_type="docker" || app_type="native"

    # 取该应用最新一条发布记录
    release_tag=""
    updated_at=""
    download_count=0
    if [ "${RELEASES}" != "{}" ]; then
        read -r release_tag updated_at <<<"$(echo "${RELEASES}" | jq -r \
            --arg p "${slug}/v" \
            '[.[] | select(.tagName | startswith($p))] | sort_by(.publishedAt) | last
             | "\(.tagName // "") \(.publishedAt // "")"')"
    fi

    if [ -n "${release_tag}" ] && [ "${release_tag}" != "null" ]; then
        fpk_version="${release_tag#"${slug}/v"}"
        version="${fpk_version%%-r*}"
    else
        release_tag="${slug}/v${manifest_version}"
        fpk_version="${manifest_version}"
        version="${manifest_version}"
        updated_at=""
    fi

    platforms="$(echo "${SUPPORTED_ARCH}" | jq -R 'split(" ") | map(select(. != ""))')"

    entry="$(jq -n \
        --arg slug "${slug}" \
        --arg appname "${appname}" \
        --arg file_prefix "${FILE_PREFIX:-$slug}" \
        --arg display_name "${display_name}" \
        --arg description "${desc}" \
        --arg version "${version}" \
        --arg fpk_version "${fpk_version}" \
        --arg release_tag "${release_tag}" \
        --argjson service_port "${service_port}" \
        --arg homepage_url "${HOMEPAGE_URL}" \
        --arg icon_url "https://raw.githubusercontent.com/${REPO}/main/apps/${slug}/fnos/ICON_256.PNG" \
        --argjson platforms "${platforms}" \
        --arg updated_at "${updated_at}" \
        --argjson download_count "${download_count}" \
        --arg app_type "${app_type}" \
        --arg category "${CATEGORY:-system}" \
        '{
            slug: $slug,
            appname: $appname,
            file_prefix: $file_prefix,
            display_name: $display_name,
            description: $description,
            version: $version,
            fpk_version: $fpk_version,
            release_tag: $release_tag,
            service_port: $service_port,
            homepage_url: $homepage_url,
            icon_url: $icon_url,
            platforms: $platforms,
            updated_at: $updated_at,
            download_count: $download_count,
            app_type: $app_type,
            category: $category
        }')"

    APPS="$(echo "${APPS}" | jq --argjson e "${entry}" '. + [$e]')"
done

jq -n \
    --arg generated_at "${NOW}" \
    --arg name "${REPO}" \
    --arg url "${REPO_URL}" \
    --argjson apps "${APPS}" \
    '{
        schema_version: 1,
        generated_at: $generated_at,
        source: { name: $name, url: $url },
        apps: ($apps | sort_by(.slug))
    }' > "${OUTPUT}"

echo "已生成 ${OUTPUT}，共 $(jq '.apps | length' "${OUTPUT}") 个应用"
