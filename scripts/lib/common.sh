#!/bin/bash
# ==============================================================================
# scripts/lib/common.sh — 构建脚本共享库
#
# 在 scripts/apps/<slug>/build.sh 中 source 本文件，可拿到：
#   - 统一日志
#   - 架构变量映射（ARCH -> DEB_ARCH / TARBALL_ARCH / GO_ARCH / MANIFEST_PLATFORM）
#   - 带重试与完整性校验的下载
#   - app.tgz 打包
#
# 约定：build.sh 由 CI 以 `bash scripts/apps/<slug>/build.sh` 调用，
# 工作目录为仓库根目录，VERSION / ARCH 通过环境变量传入。
# ==============================================================================

RED=$'\033[0;31m'
GREEN=$'\033[0;32m'
YELLOW=$'\033[1;33m'
NC=$'\033[0m'

log_info()  { echo "${GREEN}[build]${NC} $*" >&2; }
log_warn()  { echo "${YELLOW}[build]${NC} $*" >&2; }
log_error() { echo "${RED}[build]${NC} $*" >&2; }
die()       { log_error "$*"; exit 1; }

require_cmd() {
    local c
    for c in "$@"; do
        command -v "${c}" >/dev/null 2>&1 || die "缺少命令: ${c}"
    done
}

# 把通用的 ARCH（x86 / arm）映射成各生态使用的架构名
fnos_arch_vars() {
    ARCH="${ARCH:-${DEB_ARCH:-amd64}}"
    case "${ARCH}" in
        x86|amd64|x86_64)
            MANIFEST_PLATFORM=x86
            DEB_ARCH=amd64
            TARBALL_ARCH=amd64
            GO_ARCH=amd64
            JRE_ARCH=x64
            ZIP_ARCH=x86_64
            ;;
        arm|arm64|aarch64)
            MANIFEST_PLATFORM=arm
            DEB_ARCH=arm64
            TARBALL_ARCH=arm64
            GO_ARCH=arm64
            JRE_ARCH=aarch64
            ZIP_ARCH=aarch64
            ;;
        *)
            die "不支持的架构: ${ARCH}（只支持 x86 / arm）"
            ;;
    esac
    export MANIFEST_PLATFORM DEB_ARCH TARBALL_ARCH GO_ARCH JRE_ARCH ZIP_ARCH
}

# 下载并校验。用法: dl <url> <输出文件> [gzip|zip|none]
# GitHub Actions 的 release CDN 偶发「长度完整但内容损坏」，因此默认走 HTTP/1.1
# 并重试；校验失败就重下，绝不让坏包进入打包环节。
dl() {
    local url="$1" out="$2" check="${3:-none}"
    local attempt
    for attempt in 1 2 3 4 5; do
        log_info "下载 ($attempt/5): ${url}"
        if curl -fL --http1.1 --retry 3 --retry-delay 2 --retry-all-errors \
                --connect-timeout 30 -o "${out}" "${url}"; then
            case "${check}" in
                gzip) gzip -t "${out}" 2>/dev/null && return 0 ;;
                zip)  unzip -tqq "${out}" >/dev/null 2>&1 && return 0 ;;
                *)    [ -s "${out}" ] && return 0 ;;
            esac
            log_warn "内容校验失败（$(wc -c < "${out}" | tr -d ' ') 字节），重试"
        else
            log_warn "下载失败，重试"
        fi
        rm -f "${out}"
        [ "${attempt}" -eq 5 ] && die "下载失败（已重试 5 次）: ${url}"
        sleep 3
    done
}

# 在指定目录内打包成 app.tgz
# 用法: pack_app_tgz <源目录> <输出路径>
pack_app_tgz() {
    local src="$1" out="$2"
    [ -d "${src}" ] || die "打包源目录不存在: ${src}"
    [ -n "$(ls -A "${src}" 2>/dev/null)" ] || die "打包源目录为空: ${src}"
    out="$(cd "$(dirname "${out}")" && pwd)/$(basename "${out}")"
    ( cd "${src}" && tar -czf "${out}" . )
    log_info "已生成载荷: ${out} ($(du -h "${out}" | cut -f1))"
}

# 从 .deb 中提取文件到目标目录（无 dpkg 依赖，用 ar + tar）
# 用法: extract_deb <deb 文件> <目标目录>
extract_deb() {
    local deb="$1" dest="$2" tmp
    tmp="$(mktemp -d)"
    ( cd "${tmp}" && ar x "$(cd "$(dirname "${deb}")" && pwd)/$(basename "${deb}")" ) \
        || die "ar 解包失败: ${deb}"
    local data
    data="$(ls "${tmp}"/data.tar.* 2>/dev/null | head -1)"
    [ -n "${data}" ] || die "deb 内未找到 data.tar.*: ${deb}"
    mkdir -p "${dest}"
    tar -xf "${data}" -C "${dest}"
    rm -rf "${tmp}"
}
