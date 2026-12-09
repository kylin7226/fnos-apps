#!/bin/bash
# ==============================================================================
# test-lifecycle.sh — 生命周期框架冒烟测试（不需要 fnOS，也不需要 Docker）
#
# 用合成服务验证 shared/cmd 的核心行为：
#   1. start 能拉起进程并写入 PID
#   2. status 用退出码表达状态（0 运行 / 3 未运行）
#   3. 就绪探测能识别「启动即退出」并返回失败，而不是谎报成功
#   4. stop 能终止进程并清理 PID 文件
#   5. 数据目录安全校验能拒绝非法 TRIM_PKGVAR
#
# 用法: ./scripts/test-lifecycle.sh
# ==============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

GREEN=$'\033[0;32m'; RED=$'\033[0;31m'; DIM=$'\033[2m'; NC=$'\033[0m'
PASS=0; FAIL=0
pass() { echo "  ${GREEN}✓${NC} $*"; PASS=$((PASS + 1)); }
fail() { echo "  ${RED}✗${NC} $*"; FAIL=$((FAIL + 1)); }

PORT="${TEST_PORT:-18099}"
T="$(mktemp -d)"
cleanup() {
    pkill -f "http.server ${PORT}" 2>/dev/null || true
    rm -rf "${T}"
}
trap cleanup EXIT
pkill -f "http.server ${PORT}" 2>/dev/null || true

APP="${T}/app"
VAR="${T}/var"
mkdir -p "${APP}/cmd" "${APP}/bin" "${VAR}"

cp "${REPO_ROOT}/shared/cmd/"* "${APP}/cmd/"
chmod +x "${APP}/cmd/"*

# 合成服务：一个真实的 HTTP 服务，用来验证 PID 与探活。
# 用 python3 的绝对路径：common 会把 PATH 重置成 fnOS 的标准路径，
# 本机的 python3 往往不在其中（这本身就是在验证 PATH 兜底是否生效）。
PYTHON_BIN="$(command -v python3)"
[ -n "${PYTHON_BIN}" ] || { echo "需要 python3 用于测试"; exit 1; }

cat > "${APP}/bin/fake-server" <<EOF
#!/bin/sh
DATA_DIR="\$1"
cd "\${DATA_DIR}" || exit 1
exec "${PYTHON_BIN}" -m http.server "\${TRIM_SERVICE_PORT}" --bind 127.0.0.1
EOF
chmod +x "${APP}/bin/fake-server"

cat > "${APP}/cmd/service-setup" <<'EOF'
LOG_FILE="${TRIM_PKGVAR}/fake.log"
PID_FILE="${TRIM_PKGVAR}/fake.pid"
SERVICE_COMMAND="${TRIM_APPDEST}/bin/fake-server ${TRIM_PKGVAR}"
SVC_CWD="${TRIM_PKGVAR}"
SVC_WAIT_TIMEOUT=10
EOF

run() {
    TRIM_APPNAME=fake \
    TRIM_APPDEST="${APP}" \
    TRIM_PKGVAR="${VAR}" \
    TRIM_PKGETC="${T}/etc" \
    TRIM_PKGHOME="${T}/home" \
    TRIM_SERVICE_PORT="${PORT}" \
    FNOS_ALLOW_TEST_PATHS=1 \
    "${APP}/cmd/main" "$@"
}

echo ""
echo "${DIM}── 生命周期框架冒烟测试 ──${NC}"

# 1. 正常启动
run start >/dev/null 2>&1
[ $? -eq 0 ] && pass "start 返回 0" || fail "start 返回非 0"
[ -s "${VAR}/fake.pid" ] && pass "PID 文件已写入" || fail "PID 文件为空"

# 2. 状态
run status >/dev/null 2>&1
[ $? -eq 0 ] && pass "status 返回 0（运行中）" || fail "status 未返回 0"

# 3. 真实可达
CODE="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://127.0.0.1:${PORT}/" 2>/dev/null)"
[ "${CODE}" = "200" ] && pass "HTTP 探活返回 200" || fail "HTTP 探活失败（code=${CODE}）"

# 4. 重复启动应幂等
run start >/dev/null 2>&1
[ $? -eq 0 ] && pass "重复 start 幂等" || fail "重复 start 返回非 0"

# 5. 停止
run stop >/dev/null 2>&1
[ $? -eq 0 ] && pass "stop 返回 0" || fail "stop 返回非 0"
run status >/dev/null 2>&1
[ $? -eq 3 ] && pass "status 返回 3（已停止）" || fail "停止后 status 未返回 3"
[ -f "${VAR}/fake.pid" ] && fail "PID 文件未清理" || pass "PID 文件已清理"
pgrep -f "http.server ${PORT}" >/dev/null 2>&1 \
    && fail "停止后仍有残留进程" || pass "无残留进程"

# 6. 启动即退出必须被判失败（就绪探测的核心价值）
cat > "${APP}/cmd/service-setup" <<'EOF'
LOG_FILE="${TRIM_PKGVAR}/fake.log"
PID_FILE="${TRIM_PKGVAR}/fake.pid"
SERVICE_COMMAND="false"
SVC_WAIT_TIMEOUT=3
EOF
run start >/dev/null 2>&1
[ $? -ne 0 ] && pass "启动即退出被正确判定为失败" || fail "启动即退出却返回成功（会触发 fnOS code 10500）"

# 7. 数据目录安全校验
OUT="$(TRIM_APPNAME=fake TRIM_APPDEST="${APP}" TRIM_PKGVAR="/etc" TRIM_SERVICE_PORT="${PORT}" \
    "${APP}/cmd/main" start 2>&1)"
echo "${OUT}" | grep -q "不是合法的应用数据路径" \
    && pass "非法 TRIM_PKGVAR 被拒绝" || fail "非法 TRIM_PKGVAR 未被拦截"

# 8. Docker 模式判定（载荷含 compose 时 start 应为空操作）
mkdir -p "${APP}/docker"
printf 'services:\n  x:\n    container_name: fake\n' > "${APP}/docker/docker-compose.yaml"
run start >/dev/null 2>&1
[ $? -eq 0 ] && pass "Docker 模式 start 为空操作" || fail "Docker 模式 start 返回非 0"
rm -rf "${APP}/docker"

echo ""
if [ "${FAIL}" -eq 0 ]; then
    echo "${GREEN}全部通过${NC}（${PASS} 项）"
    exit 0
else
    echo "${RED}失败 ${FAIL} 项${NC}，通过 ${PASS} 项"
    exit 1
fi
