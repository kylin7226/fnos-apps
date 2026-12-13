#!/bin/bash
# ==============================================================================
# static-check.sh — L1 静态检查
#
# 不构建、不安装，纯静态校验应用目录是否符合 fnOS 契约与项目规范。
# 目的是在浪费几分钟构建之前，先把 manifest 错填、图标缺失、端口不一致、
# 未替换的 TODO、bash 语法错误这类问题挡住。
#
# 用法:
#   ./scripts/static-check.sh <slug>   检查单个应用
#   ./scripts/static-check.sh          检查 apps/ 下全部应用
#
# 退出码: 0 全部通过；1 有失败项
# ==============================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

RED=$'\033[0;31m'; GREEN=$'\033[0;32m'; YELLOW=$'\033[1;33m'; DIM=$'\033[2m'; NC=$'\033[0m'

FAILED=0
WARNED=0
CURRENT=""

ok()   { echo "  ${GREEN}✓${NC} $*"; }
bad()  { echo "  ${RED}✗${NC} $*"; FAILED=$((FAILED + 1)); }
warn() { echo "  ${YELLOW}!${NC} $*"; WARNED=$((WARNED + 1)); }

manifest_get() {
    sed -n "s/^$2[[:space:]]*=[[:space:]]*//p" "$1" | head -1 | sed 's/[[:space:]]*$//'
}

json_valid() {
    if command -v jq >/dev/null 2>&1; then
        jq -e . "$1" >/dev/null 2>&1
    else
        python3 -m json.tool "$1" >/dev/null 2>&1
    fi
}

# 从 PNG 的 IHDR 读出宽高（大端序）
png_size() {
    local f="$1"
    [ "$(head -c8 "$f" | od -An -tx1 | tr -d ' \n')" = "89504e470d0a1a0a" ] || { echo "0x0"; return; }
    local wh w h
    wh="$(od -An -tu1 -j16 -N8 "$f" | tr -s ' ')"
    set -- ${wh}
    w=$(( $1 * 16777216 + $2 * 65536 + $3 * 256 + $4 ))
    h=$(( $5 * 16777216 + $6 * 65536 + $7 * 256 + $8 ))
    echo "${w}x${h}"
}

check_app() {
    local slug="$1"
    local app="apps/${slug}"
    local fnos="${app}/fnos"
    local manifest="${fnos}/manifest"

    echo ""
    echo "${DIM}── ${slug} ──${NC}"

    [ -d "${fnos}" ] || { bad "缺少 apps/${slug}/fnos 目录"; return; }
    [ -f "${manifest}" ] || { bad "缺少 manifest"; return; }

    # --- manifest 必填字段 ---
    local key val
    for key in appname version display_name service_port source desc; do
        val="$(manifest_get "${manifest}" "${key}")"
        [ -n "${val}" ] || bad "manifest 缺少字段: ${key}"
    done

    local appname version port platform
    appname="$(manifest_get "${manifest}" appname)"
    version="$(manifest_get "${manifest}" version)"
    port="$(manifest_get "${manifest}" service_port)"
    platform="$(manifest_get "${manifest}" platform)"

    [ "${appname}" = "${slug}" ] || bad "manifest.appname (${appname}) 与目录名 (${slug}) 不一致"
    echo "${version}" | grep -qE '^[0-9]+(\.[0-9]+)*([-+][0-9A-Za-z.-]+)?$' \
        || bad "version 格式非法: ${version}（应形如 1.2.3）"
    # service_port 支持逗号分隔的多端口，以及 ${wizard_xxx} 向导变量（fnOS ≥ 1.2.1200）。
    # 逐项校验：数字照旧；变量必须严格写成 ${wizard_xxx}；其它一律报错。
    local p
    IFS=',' read -r -a _ports <<< "${port}"
    for p in "${_ports[@]}"; do
        case "${p}" in
            '${wizard_'*'}') ;;
            [0-9]*) echo "${p}" | grep -qE '^[0-9]+$' || bad "service_port 含非法端口: ${p}" ;;
            *) bad "service_port 必须是数字或以 \${wizard_xxx} 引用向导变量: ${p}" ;;
        esac
    done
    case "${platform}" in
        x86|arm|all) ;;
        "") bad "manifest 缺少 platform" ;;
        *) bad "platform 只能是 x86 / arm / all，当前: ${platform}" ;;
    esac

    local desc
    desc="$(manifest_get "${manifest}" desc)"
    echo "${desc}" | grep -qi "TODO" && bad "manifest.desc 仍是 TODO 占位内容"
    for key in maintainer maintainer_url; do
        manifest_get "${manifest}" "${key}" | grep -qi "TODO" \
            && bad "manifest.${key} 仍是 TODO 占位内容（应填上游作者/项目地址）"
    done

    # --- 图标 ---
    local size
    if [ -f "${fnos}/ICON.PNG" ]; then
        size="$(png_size "${fnos}/ICON.PNG")"
        [ "${size}" = "64x64" ] || bad "ICON.PNG 尺寸应为 64x64，实际 ${size}"
    else
        bad "缺少 ICON.PNG (64x64)"
    fi
    if [ -f "${fnos}/ICON_256.PNG" ]; then
        size="$(png_size "${fnos}/ICON_256.PNG")"
        [ "${size}" = "256x256" ] || bad "ICON_256.PNG 尺寸应为 256x256，实际 ${size}"
    else
        bad "缺少 ICON_256.PNG (256x256)"
    fi
    [ -f "${fnos}/ui/images/64.png" ] || bad "缺少 ui/images/64.png（桌面入口图标）"

    # --- JSON 配置 ---
    for j in "config/privilege" "config/resource" "ui/config" "health.json"; do
        [ -f "${fnos}/${j}" ] || { bad "缺少 ${j}"; continue; }
        json_valid "${fnos}/${j}" || bad "${j} 不是合法 JSON"
    done

    # --- 桌面入口 ---
    local launch
    launch="$(manifest_get "${manifest}" desktop_applaunchname)"
    if [ -n "${launch}" ] && [ -f "${fnos}/ui/config" ]; then
        grep -q "\"${launch}\"" "${fnos}/ui/config" \
            || bad "ui/config 中找不到 desktop_applaunchname 声明的入口: ${launch}"
    fi

    # --- 端口一致性：manifest / ui/config / .sc 三处必须对得上 ---
    # manifest 允许「多端口 + 向导变量」，所以比对从「相等」改成「属于这个集合」；
    # 含向导变量时实际端口要到安装时才确定，退化成提示让人工确认。
    local has_var=0
    case "${port}" in *'${wizard_'*) has_var=1 ;; esac

    local ui_port
    if [ -f "${fnos}/ui/config" ]; then
        ui_port="$(sed -n 's/.*"port"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "${fnos}/ui/config" | head -1)"
        if [ -n "${ui_port}" ]; then
            case "${ui_port}" in
                *'${wizard_'*)
                    # ui/config 的 port 允许写向导变量（实测可用，参考 LangBot 的
                    # packaging/fnos/app/ui/config）。但必须确认这个字段真的在
                    # wizard/ 里定义过——写错名字的话系统替换不出值，桌面入口
                    # 的 port 就是非法的，图标直接不生成，而且完全没有报错。
                    local wfield
                    wfield="$(printf '%s' "${ui_port}" | sed -n 's/.*\${\(wizard_[A-Za-z0-9_]*\)}.*/\1/p')"
                    if [ -z "${wfield}" ]; then
                        bad "ui/config 的 port 里用了向导变量但解析不出字段名: ${ui_port}"
                    elif ! grep -rqs "\"field\"[[:space:]]*:[[:space:]]*\"${wfield}\"" "${fnos}/wizard" 2>/dev/null; then
                        bad "ui/config 的 port 引用了 \${${wfield}}，但 wizard/ 里没有定义这个字段，桌面图标会不生成"
                    fi
                    ;;
                '${'*'}')
                    # 通用向导变量形式 ${field}（shuangji66/buildbot 的 Agent2API 就这么写，
                    # 字段名就叫 port）。同样必须确认 wizard/ 里定义了这个字段。
                    local wfield
                    wfield="$(printf '%s' "${ui_port}" | sed -n 's/.*\${\([A-Za-z0-9_]*\)}.*/\1/p')"
                    if [ -z "${wfield}" ]; then
                        bad "ui/config 的 port 里用了向导变量但解析不出字段名: ${ui_port}"
                    elif ! grep -rqs "\"field\"[[:space:]]*:[[:space:]]*\"${wfield}\"" "${fnos}/wizard" 2>/dev/null; then
                        bad "ui/config 的 port 引用了 \${${wfield}}，但 wizard/ 里没有定义这个字段，桌面图标会不生成"
                    fi
                    ;;
                *)
                    case ",${port}," in
                        *",${ui_port},"*) ;;
                        *) bad "ui/config 的 port (${ui_port}) 不在 manifest.service_port (${port}) 里" ;;
                    esac
                    ;;
            esac
        fi
    fi

    local sc
    sc="$(ls "${fnos}"/*.sc 2>/dev/null | head -1)"
    if [ -n "${sc}" ]; then
        local scports item found_main=0
        scports="$(sed -n 's/^src\.ports="\([^"]*\)".*/\1/p' "${sc}" | head -1)"
        if [ -n "${scports}" ]; then
            # .sc 是防火墙规则，理应覆盖应用真实监听的全部端口；manifest.service_port
            # 是「主端口」（桌面入口与启动前端口检查用它），只有一个。
            # 所以两个方向的要求不同：
            #   - service_port 必须出现在 .sc 里 —— 主端口没放行就是装完打不开
            #   - .sc 可以多声明端口（如面板与 API 分端口），多出来的只提示不拦
            # 曾经的写法是「.sc 每个端口都必须在 service_port 里」，那等于禁止
            # 一个应用暴露第二个端口，逼得人把 service_port 写成逗号列表——
            # 而逗号列表要求 os_min_version ≥ 1.2.1200，老系统上装都装不了。
            for item in ${scports//,/ }; do
                item="${item%%/*}"
                case ",${port}," in
                    *",${item},"*) found_main=1 ;;
                    *)
                        if [ "${has_var}" -eq 1 ]; then
                            warn "$(basename "${sc}") 的端口 ${item} 与含向导变量的 service_port 无法静态比对，请人工确认"
                        else
                            warn "$(basename "${sc}") 多声明了端口 ${item}（不在 manifest.service_port 里），确认这是应用真实监听的端口"
                        fi
                        ;;
                esac
            done
            if [ "${has_var}" -eq 0 ] && [ "${found_main}" -eq 0 ]; then
                bad "$(basename "${sc}") 里没有 manifest.service_port (${port})，主端口没放行，装完打不开"
            fi
        fi
    else
        warn "没有 *.sc 防火墙规则文件"
    fi

    # --- 生命周期脚本语法 ---
    local f
    for f in "${fnos}"/cmd/*; do
        [ -f "${f}" ] || continue
        bash -n "${f}" 2>/dev/null || bad "bash 语法错误: $(basename "${f}")"
        # 排除注释行：解释「为什么不能用 pkill -f」的说明也算违规就成误报了
        if sed 's/^[[:space:]]*#.*$//' "${f}" | grep -qE 'pkill[[:space:]]+(-[0-9A-Za-z]+[[:space:]]+)*-f'; then
            bad "$(basename "${f}") 使用了 pkill -f，会误杀同参数进程，请改用 pkill -x"
        fi
    done
    [ -n "$(ls -A "${fnos}/cmd" 2>/dev/null)" ] || warn "cmd/ 为空（将完全使用共享框架，通常需要 service-setup）"

    # --- 包内安全红线（AGENTS.md 3.10）：这两处的文件会原样进安装包 ---
    # 在这里拦住比等到 L2 才报错便宜得多——那时上游已经下载完了
    local leak
    leak="$(find "${fnos}" "${app}/var" \( \
          -type l -o -name '.DS_Store' -o -name '.git' \
          -o -type f \( \
              -name '.env' -o -name '.env.*' \
              -o -name 'id_rsa*' -o -name 'id_ed25519*' -o -name 'id_ecdsa*' \
              -o -name '*.pem' -o -name '*.key' -o -name '*.p12' -o -name '*.pfx' \
              -o -name 'credentials' -o -name '.netrc' -o -name '.npmrc' \
          \) \
        \) -print 2>/dev/null | head -10)"
    [ -z "${leak}" ] || bad "应用目录里有不应进安装包的内容（敏感文件 / 符号链接）: $(echo "${leak}" | tr '\n' ' ')"

    # --- 模式相关 ---
    if [ -d "${fnos}/docker" ]; then
        local compose="${fnos}/docker/docker-compose.yaml"
        if [ -f "${compose}" ]; then
            grep -q 'container_name' "${compose}" || bad "compose 缺少 container_name（共享框架靠它查容器状态）"
            grep -q '${VERSION}' "${compose}" || bad "compose 的 image 未使用 \${VERSION} 占位符"
            # 端口映射必须以变量形式引用（TRIM_SERVICE_PORT 或向导字段），不能写死：
            #   - "${TRIM_SERVICE_PORT}:80"        系统分配端口（vaultwarden）
            #   - "${port:-3066}:${port:-3066}"    向导变量，内外一致（agent2api-docker）
            # fnOS 真机验证：compose 里引用名 == wizard 的 field 名，裸字段名也会替换。
            grep -qE '^[[:space:]]*-[[:space:]]+"\$\{[A-Za-z_][A-Za-z0-9_]*' "${compose}" \
                || bad "compose 端口映射未使用变量（\${TRIM_SERVICE_PORT} 或向导字段），写死端口无法跟随配置"
            grep -q 'env_file' <(grep -v '^[[:space:]]*#' "${compose}") \
                && bad "compose 不能使用 env_file（fnOS 直接调 Docker API，会忽略它）"
            grep -q 'CHANGE_ME' <(grep -v '^[[:space:]]*#' "${compose}") \
                && bad "compose 仍有 CHANGE_ME 占位符"
            grep -q 'docker-project' "${fnos}/config/resource" \
                || bad "Docker 应用必须在 config/resource 中声明 docker-project"
        else
            bad "docker/ 目录存在但缺少 docker-compose.yaml"
        fi
        [ -f "${fnos}/cmd/main" ] && warn "Docker 应用无需覆盖 cmd/main（共享框架已自动识别）"
    else
        [ -f "${fnos}/cmd/service-setup" ] || bad "原生应用必须提供 cmd/service-setup"
        grep -q 'SERVICE_COMMAND' "${fnos}/cmd/service-setup" 2>/dev/null \
            || bad "cmd/service-setup 未设置 SERVICE_COMMAND"
        [ -f "${fnos}/bin/${slug}-server" ] || warn "缺少 bin/${slug}-server 启动包装脚本"
        [ -f "${fnos}/bin/${slug}-server" ] && grep -qE '\bexec\b' "${fnos}/bin/${slug}-server" \
            || warn "bin/${slug}-server 建议用 exec 启动二进制，否则 PID 会记成包装脚本"
    fi

    # --- 构建合约 ---
    local contract="scripts/apps/${slug}"
    if [ ! -d "${contract}" ]; then
        bad "缺少构建合约目录 scripts/apps/${slug}（CI 不会构建此应用）"
    else
        for f in meta.env build.sh get-latest-version.sh release-notes.tpl; do
            [ -f "${contract}/${f}" ] || bad "构建合约缺少 ${f}"
        done
        [ -f "${contract}/build.sh" ] && [ ! -x "${contract}/build.sh" ] && warn "build.sh 没有执行权限"
        if [ -f "${contract}/meta.env" ]; then
            grep -q '^FILE_PREFIX=' "${contract}/meta.env" || bad "meta.env 缺少 FILE_PREFIX"
            grep -q '^RELEASE_TITLE=' "${contract}/meta.env" || bad "meta.env 缺少 RELEASE_TITLE"
        fi
        if [ -f "${contract}/build.sh" ]; then
            bash -n "${contract}/build.sh" 2>/dev/null || bad "scripts/apps/${slug}/build.sh 语法错误"
            grep -q 'TODO' "${contract}/build.sh" && bad "build.sh 仍是脚手架 TODO，未实现真实构建"
        fi
        if [ -f "${contract}/get-latest-version.sh" ]; then
            bash -n "${contract}/get-latest-version.sh" 2>/dev/null || bad "get-latest-version.sh 语法错误"
            grep -q 'owner/repo' "${contract}/get-latest-version.sh" && bad "get-latest-version.sh 未填写上游仓库"
        fi
    fi

    [ -f "${app}/CHANGELOG.md" ] || warn "缺少 CHANGELOG.md"
}

# ------------------------------------------------------------------------------
if [ $# -gt 0 ]; then
    TARGETS=("$@")
else
    TARGETS=()
    for d in apps/*/; do
        [ -d "$d" ] && TARGETS+=("$(basename "$d")")
    done
fi

[ ${#TARGETS[@]} -gt 0 ] || { echo "apps/ 下没有应用"; exit 0; }

for slug in "${TARGETS[@]}"; do
    check_app "${slug}"
done

echo ""
echo "────────────────────────────────────────"
if [ "${FAILED}" -eq 0 ]; then
    echo "${GREEN}通过${NC}（${#TARGETS[@]} 个应用，${WARNED} 条警告）"
    exit 0
else
    echo "${RED}失败 ${FAILED} 项${NC}，警告 ${WARNED} 条"
    exit 1
fi
