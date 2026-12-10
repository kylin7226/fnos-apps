#!/bin/bash
# ==============================================================================
# verify-fpk.sh — L2 产物契约校验
#
# 不安装，只校验构建出来的 .fpk 本身是否合法：结构完整、校验和正确、
# 架构标注与实际二进制一致、归档里没有路径穿越 / 越界链接 / 敏感文件。
# 装到设备上再发现这些问题就太晚了。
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

# 2. 归档安全预检：必须在解压前完成，避免恶意成员写到暂存区之外。
#    检查项参考社区 FPK 构建 skill 的安全审计清单，但这里独立实现。
#    外层 .fpk 和内层 app.tgz 都要查——后者来自上游产物，风险更高。
# 路径里任一分量是 .. 就返回 0（`a/../b` 这种藏在中间的也算）
has_parent_ref() {
    local old_ifs="${IFS}" part
    IFS='/'
    for part in $1; do
        if [ "${part}" = ".." ]; then
            IFS="${old_ifs}"
            return 0
        fi
    done
    IFS="${old_ifs}"
    return 1
}

audit_archive() {
    local archive="$1" label="$2"
    local tmpdir raw meta norm count unpacked dup member normalized mtype mtarget
    tmpdir="$(mktemp -d)"

    if ! tar -tzf "${archive}" > "${tmpdir}/raw" 2>/dev/null; then
        bad "${label}: 无法列出归档成员"
        rm -rf "${tmpdir}"
        return 1
    fi
    raw="${tmpdir}/raw"
    meta="${tmpdir}/meta"
    norm="${tmpdir}/norm"

    count="$(wc -l < "${raw}" | tr -d ' ')"
    [ "${count}" -le 20000 ] || bad "${label}: 成员数过多 (${count})"

    # 流式统计解压后体积，不落盘；防止压缩炸弹把暂存区撑爆
    unpacked="$(gzip -dc "${archive}" 2>/dev/null | wc -c | tr -d ' ')"
    unpacked="${unpacked:-0}"
    [ "${unpacked}" -le 2147483648 ] || bad "${label}: 解压后体积超过 2 GiB (${unpacked} 字节)"

    # tar -t 只给成员名，看不到类型和链接目标。tar -tv 与 tar -t 逐行一一对应：
    # 首字符是类型位（- 普通文件 d 目录 l 符号链接 h 硬链接 c/b/p 设备与 FIFO），
    # 符号链接行末尾是 " -> <目标>"，硬链接是 " link to <目标>"（两种写法不同）。
    # 两份列表按行号配对，文件名里有空格也不会解析错。
    tar -tvzf "${archive}" > "${tmpdir}/tv" 2>/dev/null || true
    awk '{
        t = substr($0, 1, 1)
        i = index($0, " -> ")
        if (i > 0) { printf "%s\t%s\n", t, substr($0, i + 4); next }
        i = index($0, " link to ")
        if (i > 0) { printf "%s\t%s\n", t, substr($0, i + 9); next }
        printf "%s\t\n", t
    }' "${tmpdir}/tv" > "${meta}"

    : > "${norm}"
    while IFS= read -r member && IFS=$'\t' read -r mtype mtarget <&3; do
        [ -n "${member}" ] || continue

        case "${mtype}" in
            c|b|p|s) bad "${label}: 含设备节点或 FIFO 等特殊文件 ${member}" ;;
        esac

        case "${member}" in
            /*) bad "${label}: 绝对路径成员 ${member}"; continue ;;
            *'\'*) bad "${label}: 成员含反斜杠 ${member}"; continue ;;
        esac
        printf '%s' "${member}" | LC_ALL=C grep -q '[[:cntrl:]]' \
            && bad "${label}: 成员含控制字符 ${member}"
        case "/${member}/" in
            */../*) bad "${label}: 父级路径成员 ${member}" ;;
        esac

        # 链接目标若为绝对路径或指向归档根之外，解压后就能写到暂存区外面
        if [ "${mtype}" = "l" ] || [ "${mtype}" = "h" ]; then
            case "${mtarget}" in
                /*) bad "${label}: 链接目标是绝对路径 ${member} -> ${mtarget}" ;;
            esac
            has_parent_ref "${mtarget}" \
                && bad "${label}: 链接目标越界 ${member} -> ${mtarget}"
        fi

        normalized="${member#./}"
        while printf '%s' "${normalized}" | grep -q '//'; do
            normalized="${normalized//\/\//\/}"
        done
        normalized="${normalized%/}"
        [ -n "${normalized}" ] || normalized="."
        printf '%s\n' "${normalized}" >> "${norm}"
    done <"${raw}" 3<"${meta}"

    # 两份列表行数不等说明成员名含特殊字符，按行配对不可信，直接判失败
    if IFS= read -r _ <&3; then
        bad "${label}: 成员名与类型列表无法一一对应（成员名可能含特殊字符）"
    fi

    dup="$(sort "${norm}" | uniq -d | head -1)"
    [ -z "${dup}" ] || bad "${label}: 重复成员 ${dup}"
    rm -rf "${tmpdir}"
    return 0
}

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

audit_archive "${FPK}" "外层 .fpk"
# 预检不通过就不解压，防止 ../ 成员或越界链接在解压阶段落盘到暂存区外
[ "${FAILED}" -eq 0 ] || { echo "${RED}归档安全预检失败，已停止解压${NC}"; exit 1; }
ok "外层归档安全预检通过"
# tar 自己也会拒绝部分恶意成员，但退出码必须看到，不能让"解压了一半"继续往下走
tar -xzf "${FPK}" -C "${WORK}" || bad "外层解压过程中报错（成员可能被 tar 拒绝）"

# 3. 必需成员（先列出，稍后再做包内安全扫描）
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

# 4. manifest 与校验和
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

# 5. 文件名与 manifest 自洽
BASE="$(basename "${FPK}" .fpk)"
EXPECTED="${APPNAME}_${VERSION}_${PLATFORM}"
[ "${BASE}" = "${EXPECTED}" ] && ok "文件名与 manifest 一致 (${EXPECTED})" \
    || bad "文件名与 manifest 不符: 文件名=${BASE} 期望=${EXPECTED}"

# 6. 载荷形态判定
mkdir -p "${WORK}/payload"
FAILED_BEFORE="${FAILED}"
audit_archive "${WORK}/app.tgz" "内层 app.tgz" || true
PAYLOAD_OK=1
if [ "${FAILED}" -gt "${FAILED_BEFORE}" ]; then
    bad "app.tgz 安全预检失败，已停止解压载荷"
    PAYLOAD_OK=0
else
    ok "app.tgz 安全预检通过"
    tar -xzf "${WORK}/app.tgz" -C "${WORK}/payload" 2>/dev/null \
        || bad "app.tgz 解压过程中报错（成员可能被 tar 拒绝）"
fi

if [ "${PAYLOAD_OK}" -eq 1 ] && [ -f "${WORK}/payload/docker/docker-compose.yaml" ]; then
    ok "Docker 模式载荷"
    grep -q '${VERSION}' "${WORK}/payload/docker/docker-compose.yaml" \
        && bad "compose 中的 \${VERSION} 未被替换"
    grep -q 'container_name' "${WORK}/payload/docker/docker-compose.yaml" \
        || bad "compose 缺少 container_name"
elif [ "${PAYLOAD_OK}" -eq 1 ]; then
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

# 7. 脚本可执行位
for f in "${WORK}"/cmd/*; do
    [ -f "${f}" ] || continue
    [ -x "${f}" ] || warn "$(basename "${f}") 没有执行权限"
done

# 8. 包内安全扫描：符号链接逃逸、敏感文件、混入的错误架构二进制。
#    扫描范围覆盖外层 cmd/ 和内层 payload/——生命周期脚本也可能是 ELF。
#    这是解压前的预检（第 2 步）之外的兜底：预检依赖 tar 的列表输出格式，
#    这里看的是磁盘上真实落下来的东西。
SEC_BEFORE="${FAILED}"

while IFS= read -r -d '' link; do
    target="$(readlink "${link}" 2>/dev/null || true)"
    [ -n "${target}" ] || continue
    case "${target}" in
        /*) bad "包内符号链接指向绝对路径: ${link#"${WORK}"/} -> ${target}" ;;
    esac
    has_parent_ref "${target}" \
        && bad "包内符号链接目标越界: ${link#"${WORK}"/} -> ${target}"
done < <(find "${WORK}" -type l -print0 2>/dev/null)

# .git 是目录，不能套在 -type f 里，否则永远匹配不到
secrets="$(find "${WORK}" \( \
      -type f \( \
          -name '.env' -o -name '.env.*' \
          -o -name 'id_rsa*' -o -name 'id_ed25519*' -o -name 'id_ecdsa*' \
          -o -name '*.pem' -o -name '*.key' -o -name '*.p12' -o -name '*.pfx' -o -name '*.jks' \
          -o -name 'credentials' -o -name '.npmrc' -o -name '.netrc' -o -name '.DS_Store' \
      \) -o -name '.git' \
    \) -print 2>/dev/null | head -10 | sed "s|^${WORK}/||")"
[ -z "${secrets}" ] || bad "包内疑似敏感文件（不应随安装包分发）: $(echo "${secrets}" | tr '\n' ' ')"

# 小于 64KB 的可执行文件也要查：几十 KB 的辅助二进制同样是 ELF，装错架构照样起不来
while IFS= read -r -d '' f; do
    magic="$(head -c4 "${f}" | od -An -tx1 | tr -d ' \n')"
    case "${magic}" in
        7f454c46)
            # e_machine: 偏移 18，2 字节小端。0x3E=x86-64，0xB7=aarch64
            MACHINE="$(od -An -tu1 -j18 -N2 "${f}" | tr -s ' ' | sed 's/^ //')"
            set -- ${MACHINE}
            CODE=$(( $1 + $2 * 256 ))
            case "${PLATFORM}:${CODE}" in
                x86:62|arm:183) ;;
                *) bad "二进制架构 (e_machine=${CODE}) 与 platform=${PLATFORM} 不符: ${f#"${WORK}"/}" ;;
            esac
            ;;
        cafebabe|cafebabf|cefaedfe|cffaedfe)
            bad "包内含 macOS Mach-O 二进制，无法在 fnOS 运行: ${f#"${WORK}"/}"
            ;;
        4d5a*)
            bad "包内含 Windows PE 可执行文件: ${f#"${WORK}"/}"
            ;;
    esac
done < <(find "${WORK}" -type f \( -size +64k -o -perm -u+x \) -print0 2>/dev/null)

[ "${FAILED}" -eq "${SEC_BEFORE}" ] && ok "包内安全扫描通过（无越界链接 / 敏感文件 / 异构二进制）"

echo ""
if [ "${FAILED}" -eq 0 ]; then
    echo "${GREEN}L2 通过${NC}: $(basename "${FPK}") ($(du -h "${FPK}" | cut -f1))"
    exit 0
else
    echo "${RED}L2 失败 ${FAILED} 项${NC}"
    exit 1
fi
