#!/bin/bash
# ==============================================================================
# test-verify-fpk.sh — verify-fpk.sh 自身的回归测试
#
# verify-fpk.sh 负责拦住恶意或损坏的安装包，但它自己出错时是「静默放行」——
# 检查逻辑失效不会报错，只会少打印一行 ✗。所以用一批已知「好 / 坏」的归档
# 喂给它，核对退出码是否与预期一致。
#
# 夹具里的符号链接、硬链接、FIFO、重复成员都是 tar 中真实存在的条目类型，
# 由 python3 现场生成，不依赖网络，不依赖任何已构建的应用。
#
# 用法:
#   ./scripts/test-verify-fpk.sh
#
# 退出码: 0 全部符合预期；1 有用例不符合
# ==============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
VERIFY="${SCRIPT_DIR}/verify-fpk.sh"

RED=$'\033[0;31m'; GREEN=$'\033[0;32m'; DIM=$'\033[2m'; NC=$'\033[0m'

[ -f "${VERIFY}" ] || { echo "找不到 verify-fpk.sh"; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "需要 python3 来生成测试夹具"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT
FX="${TMP}/fx"
mkdir -p "${FX}"

python3 - "${FX}" <<'PY'
import hashlib
import io
import os
import sys
import tarfile

BASE = sys.argv[1]
APPNAME = "safeapp"
CMDS = ["main", "common", "install_init", "install_callback", "upgrade_init",
        "upgrade_callback", "uninstall_init", "uninstall_callback",
        "config_init", "config_callback"]


def add(t, name, data, mode=0o644):
    ti = tarfile.TarInfo(name)
    ti.size = len(data)
    ti.mode = mode
    ti.mtime = 0
    t.addfile(ti, io.BytesIO(data))


def symlink(t, name, target):
    ti = tarfile.TarInfo(name)
    ti.type = tarfile.SYMTYPE
    ti.linkname = target
    ti.mode = 0o777
    t.addfile(ti)


def hardlink(t, name, target):
    ti = tarfile.TarInfo(name)
    ti.type = tarfile.LNKTYPE
    ti.linkname = target
    ti.mode = 0o644
    t.addfile(ti)


def fifo(t, name):
    ti = tarfile.TarInfo(name)
    ti.type = tarfile.FIFOTYPE
    t.addfile(ti)


def elf(machine, size=128 * 1024):
    body = bytearray(b"\x7fELF" + b"\0" * 14 + machine.to_bytes(2, "little"))
    body += b"\0" * (size - len(body))
    return bytes(body)


def macho(size=128 * 1024):
    return b"\xca\xfe\xba\xbe" + b"\0" * (size - 4)


def good_inner(t):
    # 带上 "./" 前缀和目录条目，模拟 pack_app_tgz 的真实产出形态
    add(t, "./", b"", 0o755)
    add(t, "./bin/", b"", 0o755)
    add(t, "./bin/fake", elf(62), 0o755)


def make_fpk(path, inner, extra=(), platform="x86", cmds=CMDS, checksum=None):
    if checksum is None:
        checksum = hashlib.md5(open(inner, "rb").read()).hexdigest()
    manifest = (f"appname = {APPNAME}\nversion = 1.0.0\ndisplay_name = Safe App\n"
                f"service_port = 12345\nsource = https://example.com\ndesc = test\n"
                f"checksum = {checksum}\nplatform = {platform}\n")
    with tarfile.open(path, "w:gz") as t:
        add(t, "manifest", manifest.encode())
        t.add(inner, arcname="app.tgz")
        for cmd in cmds:
            add(t, "cmd/" + cmd, b"#!/bin/sh\nexit 0\n", 0o755)
        add(t, "config/privilege", b"{}")
        add(t, "config/resource", b"{}")
        add(t, "ICON.PNG", b"x")
        add(t, "ICON_256.PNG", b"x")
        add(t, "ui/config", b"{}")
        for fn in extra:
            fn(t)


def build(name, inner_entries, extra=(), platform="x86", **kw):
    case_dir = f"{BASE}/{name}"
    os.makedirs(case_dir)
    inner = f"{case_dir}/app.tgz"
    with tarfile.open(inner, "w:gz") as t:
        for fn in inner_entries:
            fn(t)
    make_fpk(f"{case_dir}/{APPNAME}_1.0.0_{platform}.fpk", inner, extra, platform, **kw)


# ---- 应当通过 ----
build("good", [good_inner,
               # 包内相对符号链接是合法的；文件名里带 " -> " 的普通文件不能被误判成链接
               lambda t: symlink(t, "ui/64.png", "images/64.png"),
               lambda t: add(t, "notes -> readme.txt", b"ordinary file whose name has an arrow"),
               lambda t: add(t, "with space/and (parens)/file.txt", b"x")])
build("good_arm", [lambda t: add(t, "bin/fake", elf(183), 0o755)], platform="arm")

# ---- 归档安全：必须在解压前拦住 ----
build("sym_abs_inner", [good_inner, lambda t: symlink(t, "evil", "/etc")])
build("sym_parent_inner", [good_inner, lambda t: symlink(t, "a/b/link", "../../escape")])
build("sym_abs_outer", [good_inner], [lambda t: symlink(t, "cmd/evil", "/bin")])
build("sym_parent_outer", [good_inner], [lambda t: symlink(t, "x", "a/../../y")])
build("hardlink_escape", [good_inner], [lambda t: hardlink(t, "cmd/leak", "../../etc/shadow")])
build("fifo_inner", [good_inner, lambda t: fifo(t, "pipe")])
build("parent_inner", [good_inner, lambda t: add(t, "../escape", b"pwned")])
build("parent_outer", [good_inner], [lambda t: add(t, "cmd/../escape", b"pwned")])
build("dup_inner", [good_inner, lambda t: add(t, "bin/fake", elf(62), 0o755)])

# ---- 包内安全：解压后扫描 ----
build("secret_inner", [good_inner, lambda t: add(t, ".env", b"SECRET=1"),
                       lambda t: add(t, ".git/config", b"[core]")])
build("small_elf_arm", [good_inner, lambda t: add(t, "bin/helper", elf(183, 4096), 0o755)])
build("macho_inner", [good_inner, lambda t: add(t, "bin/mac", macho(), 0o755)])

# ---- 产物契约（原有检查的回归） ----
build("bad_checksum", [good_inner], checksum="0" * 32)
build("missing_member", [good_inner], cmds=[c for c in CMDS if c != "main"])
PY
[ -d "${FX}/good" ] || { echo "${RED}测试夹具生成失败${NC}"; exit 1; }

# 用例名 => 期望退出码 + 报告里必须出现的关键内容。
# 只核对退出码不够严：用例可能因为别的原因失败而碰巧符合预期。
# 预检类用例额外断言「已停止解压」，证明是在解压前拦住的，而不是解压后才报错。
PASS=0
FAIL=0
run_case() {
    local name="$1" want="$2" pattern="${3:-}" out flat rc
    out="$(bash "${VERIFY}" "${FX}/${name}/safeapp_1.0.0_"*.fpk 2>&1)"
    rc=$?
    # 报告里的 ✗ 与「已停止解压」分属不同行，压成一行后再做跨行匹配
    flat="$(printf '%s\n' "${out}" | tr '\n' ' ')"
    if [ "${rc}" = "${want}" ] && { [ -z "${pattern}" ] || printf '%s' "${flat}" | grep -Eq "${pattern}"; }; then
        PASS=$((PASS + 1))
        echo "  ${GREEN}✓${NC} ${name}（exit=${rc}）"
    else
        FAIL=$((FAIL + 1))
        echo "  ${RED}✗${NC} ${name}：期望 exit=${want} 且报告匹配「${pattern}」，实际 exit=${rc}"
        printf '%s\n' "${out}" | grep -E '✗|不是合法' | head -3 | sed 's/^/      /'
    fi
}

echo ""
echo "${DIM}── verify-fpk.sh 回归测试 ──${NC}"
echo ""
echo "应当通过："
run_case good 0 'L2 通过'
run_case good_arm 0 'L2 通过'
echo "归档安全（解压前预检）："
run_case sym_abs_inner   1 '链接目标是绝对路径.*evil -> /etc.*已停止解压'
run_case sym_parent_inner 1 '链接目标越界.*\.\./\.\./escape.*已停止解压'
run_case sym_abs_outer    1 '链接目标是绝对路径.*cmd/evil.*已停止解压'
run_case sym_parent_outer 1 '链接目标越界.*a/\.\./\.\./y.*已停止解压'
run_case hardlink_escape  1 '链接目标越界.*cmd/leak.*已停止解压'
run_case fifo_inner       1 'FIFO.*pipe.*已停止解压'
run_case parent_inner     1 '父级路径成员.*已停止解压'
run_case parent_outer     1 '父级路径成员.*已停止解压'
run_case dup_inner        1 '重复成员 bin/fake.*已停止解压'
echo "包内安全（解压后扫描）："
run_case secret_inner   1 '敏感文件.*\.env.*\.git'
run_case small_elf_arm  1 'e_machine=183.*bin/helper'
run_case macho_inner    1 'Mach-O.*bin/mac'
echo "产物契约："
run_case bad_checksum   1 'checksum 不匹配'
run_case missing_member 1 '缺少成员: cmd/main'

TOTAL=$((PASS + FAIL))
echo ""
if [ "${FAIL}" -eq 0 ]; then
    echo "${GREEN}全部通过（${TOTAL} 项）${NC}"
    exit 0
fi
echo "${RED}${FAIL} / ${TOTAL} 项不符合预期${NC}"
exit 1
