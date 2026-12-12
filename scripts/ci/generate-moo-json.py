#!/usr/bin/env python3
"""生成 Moo 应用源索引 moo.json。

Moo 是一个 fnOS 第三方应用中心，支持从仓库根的 moo.json 读取应用清单。
协议要点见：https://github.com/Blue-Mink/moo/blob/main/docs/Moo应用源协议.md

数据来源：
  - apps/<slug>/fnos/manifest   静态字段（appname / display_name / desc / service_port ...）
  - scripts/apps/<slug>/meta.env 展示元数据（FILE_PREFIX / HOMEPAGE_URL / CATEGORY ...）
  - GitHub Releases API          版本、包直链、sha256、体积、发布时间
  - apps/<slug>/CHANGELOG.md     更新日志

无 Release 时仍生成应用骨架；此时应用没有 download_url，Moo 会跳过它，
待首次发布后重新生成即可。同一上游版本的 -rN 修订合并为一个版本条目，
取修订号最高的那份，避免 Moo 把修订当成新版本。

用法：
  python3 scripts/ci/generate-moo-json.py [输出路径]
"""
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
OUTPUT = Path(sys.argv[1]) if len(sys.argv) > 1 else REPO_ROOT / "moo.json"

REPO = "kylin7226/fnos-apps"
REPO_URL = f"https://github.com/{REPO}"
API = f"https://api.github.com/repos/{REPO}"

# 我们 meta.env 的 CATEGORY → Moo 固定 13 类之一（不能自造）
CATEGORY_MAP = {
    "system": "开发工具",   # Moo 协议：system 归入 devtools
    "download": "下载",
    "devtools": "开发工具",
    "network": "网络工具",
    "media": "影音娱乐",
    "automation": "媒体自动化",
    "game": "游戏",
    "photo": "摄影摄像",
    "efficiency": "实用效率",
    "lifestyle": "生活服务",
    "backup": "备份同步",
    "browser": "浏览器",
    "driver": "驱动",
    "ai": "AI",
}

# 文件名 <prefix>_<version>_<platform>.fpk → platform key
PLATFORM_MAP = {"x86": "x86", "amd64": "x86", "arm": "arm", "arm64": "arm", "all": "all"}


def parse_manifest(path: Path) -> dict:
    """manifest 是 Key = Value，等号两侧可有空格；只保留值。"""
    out = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        out[key.strip()] = value.strip()
    return out


def parse_env(path: Path) -> dict:
    """读取 shell 风格的 meta.env（KEY=value，值可带引号）。"""
    out = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        value = value.strip().strip('"').strip("'")
        out[key.strip()] = value
    return out


def manifest_get(manifest: dict, key: str, default: str = "") -> str:
    return manifest.get(key, default) or default


def first_numeric_port(value: str) -> int:
    """从 manifest.service_port 里取第一个纯数字端口。

    该字段允许「逗号分隔多端口 + ${wizard_xxx} 向导变量」（fnOS ≥ 1.2.1200），
    但 moo.json 的 service_port 是数字。向导变量要到安装时才确定，静态拿不到，
    所以只取列表里的数字项；一个都没有就返回 0，调用处会把这个字段删掉。
    """
    for part in value.split(","):
        part = part.strip()
        if part.isdigit():
            return int(part)
    return 0


def version_key(tag: str, release_tag_prefix: str) -> tuple:
    """把 <slug>/v<version>[-rN] 解析成可排序的 (基础版本, 修订号)。

    Moo 的版本比较器把 -rN 当噪声忽略，同版本重发不会提示更新。
    因此这里把修订号单独拆出，合并后只保留修订最高的包。
    """
    raw = tag[len(release_tag_prefix):] if tag.startswith(release_tag_prefix) else tag
    raw = raw.lstrip("v")
    m = re.match(r"^(.*?)(?:-r(\d+))?$", raw)
    base = m.group(1) if m else raw
    rev = int(m.group(2)) if m and m.group(2) else 0
    return base, rev


def fetch_releases(repo: str = REPO) -> list:
    """拉取指定仓库的全部 Release（含资产）。失败时返回空列表，不致命。

    外部应用用上游仓库调用它，避免把别家的包误当成我们自己的 Release。
    """
    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN", "")
    headers = {
        "Accept": "application/vnd.github+json",
        "User-Agent": "fnos-apps-catalog-generator",
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"

    api = f"https://api.github.com/repos/{repo}"
    releases = []
    for page in range(1, 11):  # 最多 1000 条，足够
        url = f"{api}/releases?per_page=100&page={page}"
        req = urllib.request.Request(url, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                chunk = json.load(resp)
        except (urllib.error.URLError, urllib.error.HTTPError, json.JSONDecodeError) as exc:
            print(f"[moo] 拉取 Release 失败（第 {page} 页）: {exc}", file=sys.stderr)
            break
        if not chunk:
            break
        releases.extend(chunk)
        if len(chunk) < 100:
            break
    return releases


def first_changelog(slug: str) -> str:
    """取 CHANGELOG.md 第一个 ## 段落的内容，与发布说明的生成逻辑一致。"""
    path = REPO_ROOT / "apps" / slug / "CHANGELOG.md"
    if not path.is_file():
        return ""
    lines = path.read_text(encoding="utf-8").splitlines()
    buf, started = [], False
    for line in lines:
        if line.startswith("## "):
            if started:
                break
            started = True
            continue
        if started:
            buf.append(line)
    return "\n".join(buf).strip()


def store_version(tag_version: str, transform: str) -> str:
    """把上游版本号换算成飞牛应用中心能正确比较的商店版本。

    Octop 用 PEP 440 的 beta 号（1.0.3b11），而飞牛商店只比较 x.y.z 三段，
    1.0.3b11 与 1.0.3b9 都会被看成 1.0.3，导致无法升级。上游的 store_version.sh
    把 beta 序号编进 patch：1.0.3b11 -> 1.0.311，1.0.3 -> 1.0.400。
    这里必须与上游逐字一致，否则 moo.json 的版本号与包内 manifest 不符。

    严格对齐上游的拒绝规则（不能自作主张放宽）：
      - 只接受 X.Y.Z 或 X.Y.ZbN，rc/alpha/dev/post 等一律拒绝；
      - beta 序号必须在 1-99，否则会与正式版 +100 的编码撞车
        （1.0.3b100 -> 1.0.400 == 1.0.3 正式版）。
    上游遇到这些版本是「打包失败、不发布」，所以这里也必须拒绝——
    否则 moo.json 会列出一个根本不存在安装包的版本。
    """
    if transform == "strict_semver":
        # 上游只发 X.Y.Z（如 TrackFerry），版本号原样使用，但仍要拦住预发布后缀。
        # 上游哪天打了 v1.22.0-rc1 这类 tag，原样写进 moo.json 就会与包内
        # manifest 的 version 不一致——飞牛商店判升级以 manifest 为准，会判不出来。
        if not re.fullmatch(r"\d+\.\d+\.\d+", tag_version):
            raise ValueError(
                f"版本 {tag_version} 不是 X.Y.Z 形式，与包内 manifest 的版本格式不符"
            )
        return tag_version
    if transform != "pep440_beta_to_store":
        return tag_version
    m = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)(?:b(\d+))?", tag_version)
    if not m:
        raise ValueError(
            f"版本 {tag_version} 不符合上游打包规则（仅接受 X.Y.Z 或 X.Y.ZbN，"
            f"rc/alpha/dev/post 会被上游拒绝，不会产出安装包）"
        )
    major, minor, patch, beta = m.groups()
    if beta is None:
        return f"{major}.{minor}.{int(patch) * 100 + 100}"
    num = int(beta)  # 与上游 10# 等价：前导零按十进制解析
    if num < 1 or num > 99:
        raise ValueError(
            f"版本 {tag_version} 的 beta 序号 {num} 超出 1-99，"
            f"会与正式版编码撞车（上游同样拒绝）"
        )
    return f"{major}.{minor}.{int(patch) * 100 + num}"


def load_external_apps() -> dict:
    """读取外部应用清单。文件不存在时返回空，保持向后兼容。"""
    path = REPO_ROOT / "external-apps.json"
    if not path.is_file():
        return {}
    doc = json.loads(path.read_text(encoding="utf-8"))
    return {app["slug"]: app for app in doc.get("apps", [])}


def build_external_app(spec: dict) -> dict:
    """从上游 Release 为一个外部应用生成 moo.json 条目。

    清单只声明匹配规则（仓库、tag 前缀、资产文件名模板、架构映射），
    版本与包信息全部来自上游 Release 的真实资产，不手填、可自动跟进。
    """
    upstream = spec["upstream"]
    repo = upstream["repo"]
    prefix = upstream.get("tag_prefix", "v")
    transform = upstream.get("version_transform", "")
    assets = upstream["assets"]

    app = {
        "display_name": spec.get("display_name", spec["slug"]),
        "app_type": spec.get("app_type", "native"),
        "platform": spec.get("platform", ["x86", "arm"]),
        "desc": spec.get("desc", ""),
        "author": spec.get("author", ""),
        "distributor": spec.get("distributor", "kylin7226"),
        "homepage": spec.get("homepage", ""),
        "license": spec.get("license", "MIT"),
        "icon_url": spec.get("icon_url", ""),
        "categories": spec.get("categories", []),
        "install_type": spec.get("install_type", "package"),
    }
    if spec.get("service_port"):
        app["service_port"] = int(spec["service_port"])
    for key in ("author", "homepage", "desc"):
        if not app[key]:
            app.pop(key)

    merged = {}
    for rel in fetch_releases(repo):
        tag = rel.get("tag_name", "")
        if not tag.startswith(prefix):
            continue
        tag_version = tag[len(prefix):]
        # 上游不会为非法版本产出安装包（见 store_version 的说明）。
        # 这里跳过整个 release，避免 moo.json 出现指向不存在文件的版本。
        try:
            version = store_version(tag_version, transform)
        except ValueError as exc:
            print(f"[moo] 跳过 {repo} 的 {tag}: {exc}", file=sys.stderr)
            continue
        published = rel.get("published_at") or rel.get("created_at") or ""

        packages = {}
        for rule in assets:
            expected = rule["name"].format(tag_version=tag_version)
            for asset in rel.get("assets", []):
                if asset.get("name", "") != expected:
                    continue
                digest = asset.get("digest", "")
                pkg = {
                    "download_url": asset.get("browser_download_url", ""),
                    "size": asset.get("size", 0),
                    "size_mb": round(asset.get("size", 0) / 1048576, 2),
                }
                if digest.startswith("sha256:"):
                    pkg["sha256"] = digest[len("sha256:"):]
                packages[rule["arch"]] = pkg
                break
        if not packages:
            continue

        prev = merged.get(version)
        entry = {
            "updated_at": published if prev is None or published > prev["updated_at"] else prev["updated_at"],
            "changelog": (rel.get("body") or "").strip() or (prev["changelog"] if prev else ""),
            "packages": packages if prev is None else {**prev["packages"], **packages},
        }
        merged[version] = entry

    if merged:
        def sort_key(v):
            return tuple(int(n) for n in re.findall(r"\d+", v)) or (0,)
        app["releases"] = {v: merged[v] for v in sorted(merged, key=sort_key, reverse=True)}
        app["updated_at"] = app["releases"][next(iter(app["releases"]))]["updated_at"]
    else:
        print(f"[moo] 警告: {spec['slug']} 在上游 {repo} 未找到匹配的资产", file=sys.stderr)
    return app


def build_app(slug: str, releases: list) -> dict:
    manifest = parse_manifest(REPO_ROOT / "apps" / slug / "fnos" / "manifest")
    meta = parse_env(REPO_ROOT / "scripts" / "apps" / slug / "meta.env")

    prefix = meta.get("FILE_PREFIX", slug)
    category = CATEGORY_MAP.get(meta.get("CATEGORY", "").lower(), "")
    platforms = meta.get("SUPPORTED_ARCH", "x86 arm").split()
    app_type = "docker" if (REPO_ROOT / "apps" / slug / "fnos" / "docker").is_dir() else "fpk"

    app = {
        "display_name": manifest_get(manifest, "display_name", slug),
        "app_type": app_type,
        "platform": platforms if len(platforms) != 1 else platforms[0],
        "desc": manifest_get(manifest, "desc"),
        "author": manifest_get(manifest, "maintainer"),
        "distributor": manifest_get(manifest, "distributor", "kylin7226"),
        "homepage": meta.get("HOMEPAGE_URL") or manifest_get(manifest, "maintainer_url"),
        "license": "MIT",
        "icon_url": f"https://raw.githubusercontent.com/{REPO}/main/apps/{slug}/fnos/ICON_256.PNG",
        "service_port": first_numeric_port(manifest_get(manifest, "service_port", "0")),
        "categories": [category] if category else [],
        "install_type": "package",
    }
    if not app["service_port"]:
        app.pop("service_port")
    if not app["author"]:
        app.pop("author")
    if not app["homepage"]:
        app.pop("homepage")

    # 按基础版本聚合本应用的 Release，同版本取修订号最高的
    tag_prefix = f"{slug}/v"
    merged = {}
    first_release = None
    for rel in releases:
        tag = rel.get("tag_name", "")
        if not tag.startswith(tag_prefix):
            continue
        base, rev = version_key(tag, tag_prefix)
        published = rel.get("published_at") or rel.get("created_at") or ""
        if first_release is None or (published and published < first_release):
            first_release = published

        packages = {}
        for asset in rel.get("assets", []):
            name = asset.get("name", "")
            m = re.match(rf"^{re.escape(prefix)}_(.+?)_(x86|arm|all)\.fpk$", name)
            if not m:
                continue
            fpk_version = m.group(1)
            platform = PLATFORM_MAP.get(m.group(2))
            if not platform:
                continue
            digest = asset.get("digest", "")
            pkg = {
                "download_url": asset.get("browser_download_url", ""),
                "size": asset.get("size", 0),
                "size_mb": round(asset.get("size", 0) / 1048576, 2),
            }
            if digest.startswith("sha256:"):
                pkg["sha256"] = digest[len("sha256:"):]
            packages[platform] = pkg

        if not packages:
            continue
        prev = merged.get(base)
        # 修订版常常只重发一个架构，必须按平台合并，不能用新包整段覆盖旧包，
        # 否则会丢掉另一架构的安装包。
        all_packages = dict(prev["packages"]) if prev else {}
        all_packages.update(packages)
        entry = {
            "updated_at": published if prev is None or rev >= prev["_rev"] else prev["updated_at"],
            "changelog": rel.get("body", "").strip() or first_changelog(slug) or (prev["changelog"] if prev else ""),
            "packages": all_packages,
            "_rev": rev if prev is None or rev >= prev["_rev"] else prev["_rev"],
        }
        merged[base] = entry

    if merged:
        releases_out = {}
        # 按版本号降序排列（Moo 会自己排，这里 ordered 输出便于人读）
        def sort_key(v):
            nums = re.findall(r"\d+", v)
            return tuple(int(n) for n in nums) or (0,)
        for base in sorted(merged, key=sort_key, reverse=True):
            entry = dict(merged[base])
            entry.pop("_rev", None)
            releases_out[base] = entry
        app["releases"] = releases_out
        # 顶层字段：Moo 从 releases 推导，这里不重复写 version/download_url，
        # 避免与其「顶层优先」规则冲突（协议 §2.2.1）
        latest = next(iter(releases_out.values()))
        app["updated_at"] = latest.get("updated_at", "")
        if first_release:
            app["first_release_at"] = first_release
        # 下载量：从所有 Release 的 fpk 资产累加
        total = sum(
            a.get("download_count", 0)
            for rel in releases
            if rel.get("tag_name", "").startswith(tag_prefix)
            for a in rel.get("assets", [])
            if a.get("name", "").endswith(".fpk")
        )
        if total:
            app["download_count"] = total

    return app


VALID_CATEGORIES = {
    "AI", "影音娱乐", "媒体自动化", "游戏", "摄影摄像", "实用效率", "开发工具",
    "生活服务", "备份同步", "下载", "网络工具", "浏览器", "驱动",
}


def validate(doc: dict) -> list:
    """按 Moo 协议校验生成结果，返回问题描述列表（空 = 通过）。"""
    problems = []
    if doc.get("schema_version") != "moo":
        problems.append("schema_version 必须是 'moo'")
    apps = doc.get("apps")
    if not isinstance(apps, dict) or not apps:
        problems.append("apps 必须是非空对象")
        return problems

    for slug, app in apps.items():
        if not re.fullmatch(r"[a-z0-9][a-z0-9._-]*", slug):
            problems.append(f"{slug}: appname 不符合命名规范")
        if app.get("app_type") not in ("fpk", "docker", "native"):
            problems.append(f"{slug}: app_type 非法")
        for cat in app.get("categories", []):
            if cat not in VALID_CATEGORIES:
                problems.append(f"{slug}: 分类 '{cat}' 不在 Moo 固定清单内")
        platforms = app.get("platform", [])
        platforms = platforms if isinstance(platforms, list) else [platforms]
        for p in platforms:
            if p not in ("x86", "arm", "all"):
                problems.append(f"{slug}: platform '{p}' 非法")
        icon = app.get("icon_url", "")
        if icon and not icon.startswith(("http://", "https://")):
            problems.append(f"{slug}: icon_url 必须是绝对 URL")

        # 顶层 version 与 releases 共存时，顶层优先（协议 §2.2.1），
        # 而我们的 version 只写在 releases 里，顶层出现会导致指向旧版本。
        if "version" in app and "releases" in app:
            problems.append(f"{slug}: 顶层 version 与 releases 共存，Moo 会以顶层为准")

        for ver, entry in app.get("releases", {}).items():
            if not re.search(r"\d", ver):
                problems.append(f"{slug}: 版本 '{ver}' 不可比（Moo 不会判更新）")
            for arch, pkg in entry.get("packages", {}).items():
                if arch not in ("x86", "arm", "all"):
                    problems.append(f"{slug}/{ver}: 架构 '{arch}' 非法")
                if not pkg.get("download_url", "").startswith(("http://", "https://")):
                    problems.append(f"{slug}/{ver}/{arch}: download_url 缺失或非法")
                sha = pkg.get("sha256", "")
                if sha and not re.fullmatch(r"[0-9a-f]{64}", sha):
                    problems.append(f"{slug}/{ver}/{arch}: sha256 不是 64 位 hex")
                if "size" in pkg and pkg["size"] <= 0:
                    problems.append(f"{slug}/{ver}/{arch}: size 应为字节数")
        if not app.get("releases") and not app.get("download_url"):
            problems.append(f"{slug}: 既无 releases 也无 download_url，Moo 会跳过该应用")
    return problems


def main():
    releases = fetch_releases()
    app_dirs = sorted(p for p in (REPO_ROOT / "apps").iterdir() if p.is_dir())

    apps = {}
    for app_dir in app_dirs:
        slug = app_dir.name
        manifest_path = app_dir / "fnos" / "manifest"
        meta_path = REPO_ROOT / "scripts" / "apps" / slug / "meta.env"
        if not manifest_path.is_file() or not meta_path.is_file():
            continue
        apps[slug] = build_app(slug, releases)

    # 外部应用：包由上游发布，我们不重新打包，只在 Moo 源里登记直链。
    for slug, spec in load_external_apps().items():
        if slug in apps:
            print(f"[moo] 跳过外部应用 {slug}: 与本地应用同名", file=sys.stderr)
            continue
        apps[slug] = build_external_app(spec)

    doc = {
        "schema_version": "moo",
        "source_info": {
            "name": "kylin7226 的 fnOS 应用库",
            "distributor": "kylin7226",
            "homepage": REPO_URL,
            "description": "第三方 fnOS 应用打包仓库：只下载并重新组织上游官方产物，双架构 .fpk，不修改上游业务逻辑。",
            "updated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        },
        "apps": apps,
    }

    OUTPUT.write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    n_with_pkg = sum(1 for a in apps.values() if a.get("releases"))
    print(f"[moo] 已生成 {OUTPUT}，{len(apps)} 个应用（{n_with_pkg} 个已有可安装包）")

    problems = validate(doc)
    # 未发布时所有应用都无包，这是冷启动的预期状态，不算错误。
    problems = [p for p in problems if not p.endswith("Moo 会跳过该应用")]
    if problems:
        for p in problems:
            print(f"[moo] 校验失败: {p}", file=sys.stderr)
        sys.exit(1)
    print("[moo] 协议校验通过")


if __name__ == "__main__":
    main()
