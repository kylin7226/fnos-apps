#!/bin/bash
# ==============================================================================
# verify-fpk.sh — L2 产物契约校验
#
# 不安装，只校验构建出来的 .fpk 本身是否合法：结构完整、校验和正确、
# 架构标注与实际二进制一致。装到设备上再发现这些问题就太晚了。
#
# 用法:
#   ./scripts/verify-fpk.sh dist/<app>_<ver>_x86.fpk
# ==============================================================================
set -uo pipefail

FPK="${1:-}"
RED=$'\033[0;31m'; GREEN=$'\033[0;32m'; YELLOW=$'\033[1;33m'; DIM=$'\033[2m'; NC=$'\033[0m'

FAILED=0
ok()   { echo "  ${GREEN}✓${NC} $*"; }
bad()  { echo "  ${RED}✗${NC} $*"; FAILED=$((FAILED + 1)); }
warn() { echo "  ${YELLOW}!${NC} $*"; }

[ -n "${FPK}" ] || { echo "用法: $0 <xxx.fpk>"; exit 1; }
[ -f "${FPK}" ] || { echo "${RED}文件不存在:${NC} ${FPK}"; exit 1; }

echo ""
echo "${DIM}── $(basename "${FPK}") ──${NC}"

# 1. 是不是合法的 tar.gz
tar -tzf "${FPK}" >/dev/null 2>&1 || { bad "不是合法的 tar.gz（文件可能被截断）"; exit 1; }
ok "tar.gz 结构完整"

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
tar -xzf "${FPK}" -C "${WORK}"

# 2. 必需成员
for member in manifest app.tgz cmd/main cmd/common \
              cmd/install_init cmd/install_callback \
              cmd/upgrade_init cmd/upgrade_callback \
              cmd/uninstall_init cmd/uninstall_callback \
              config/privilege config/resource ICON.PNG ICON_256.PNG ui/config; do
    if [ -e "${WORK}/${member}" ]; then
        :
    else
        bad "缺少成员: ${member}"
    fi
done
[ "${FAILED}" -eq 0 ] && ok "必需成员齐全（15 项）"

# 3. manifest 与校验和
manifest_get() { sed -n "s/^$2[[:space:]]*=[[:space:]]*//p" "$1" | head -1 | sed 's/[[:space:]]*$//'; }
APPNAME="$(manifest_get "${WORK}/manifest" appname)"
VERSION="$(manifest_get "${WORK}/manifest" version)"
PLATFORM="$(manifest_get "${WORK}/manifest" platform)"
CHECKSUM="$(manifest_get "${WORK}/manifest" checksum)"

if command -v md5sum >/dev/null 2>&1; then
    ACTUAL="$(md5sum "${WORK}/app.tgz" | cut -d' ' -f1)"
else
    ACTUAL="$(md5 -q "${WORK}/app.tgz")"
fi
[ "${CHECKSUM}" = "${ACTUAL}" ] && ok "checksum 与 app.tgz 一致 (${ACTUAL})" \
    || bad "checksum 不匹配: manifest=${CHECKSUM} 实际=${ACTUAL}"

# 4. 文件名与 manifest 自洽
BASE="$(basename "${FPK}" .fpk)"
EXPECTED="${APPNAME}_${VERSION}_${PLATFORM}"
[ "${BASE}" = "${EXPECTED}" ] && ok "文件名与 manifest 一致 (${EXPECTED})" \
    || bad "文件名与 manifest 不符: 文件名=${BASE} 期望=${EXPECTED}"

# 5. 载荷形态判定
mkdir -p "${WORK}/payload"
tar -xzf "${WORK}/app.tgz" -C "${WORK}/payload" 2>/dev/null
if [ -f "${WORK}/payload/docker/docker-compose.yaml" ]; then
    ok "Docker 模式载荷"
    grep -q '${VERSION}' "${WORK}/payload/docker/docker-compose.yaml" \
        && bad "compose 中的 \${VERSION} 未被替换"
    grep -q 'container_name' "${WORK}/payload/docker/docker-compose.yaml" \
        || bad "compose 缺少 container_name"
else
    # 原生模式：至少得有一个 ELF 可执行文件，且架构要对得上
    ELF="$(find "${WORK}/payload" -type f -size +100k -exec sh -c \
        'head -c4 "$1" | od -An -tx1 | tr -d " \n" | grep -q 7f454c46 && echo "$1"' _ {} \; 2>/dev/null | head -1)"
    if [ -z "${ELF}" ]; then
        bad "原生模式载荷中找不到 ELF 二进制（可能下载或解压失败）"
    else
        # e_machine: 偏移 18，2 字节小端。0x3E=x86-64，0xB7=aarch64
        MACHINE="$(od -An -tu1 -j18 -N2 "${ELF}" | tr -s ' ' | sed 's/^ //')"
        set -- ${MACHINE}
        CODE=$(( $1 + $2 * 256 ))
        case "${PLATFORM}:${CODE}" in
            x86:62) ok "原生二进制架构匹配 x86_64 ($(basename "${ELF}"))" ;;
            arm:183) ok "原生二进制架构匹配 aarch64 ($(basename "${ELF}"))" ;;
            *) bad "二进制架构 (e_machine=${CODE}) 与 platform=${PLATFORM} 不符" ;;
        esac
    fi
fi

# 6. 脚本可执行位
for f in "${WORK}"/cmd/*; do
    [ -f "${f}" ] || continue
    [ -x "${f}" ] || warn "$(basename "${f}") 没有执行权限"
done

echo ""
if [ "${FAILED}" -eq 0 ]; then
    echo "${GREEN}L2 通过${NC}: $(basename "${FPK}") ($(du -h "${FPK}" | cut -f1))"
    exit 0
else
    echo "${RED}L2 失败 ${FAILED} 项${NC}"
    exit 1
fi
