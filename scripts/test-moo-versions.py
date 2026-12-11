#!/usr/bin/env python3
"""store_version 回归测试：守住与外部应用上游的版本编码契约。

这些规则不是我们自己定的，而是上游 store_version.sh 的行为：
  - 只接受 X.Y.Z 和 X.Y.ZbN，rc/alpha/dev/post 会被上游打包失败
  - beta 序号 1-99，否则与正式版 +100 编码撞车
一旦这里被放宽，moo.json 就会列出指向不存在安装包的版本，
或者把两个不同版本映射成同一个商店版本，导致升级判断错乱。
"""
import importlib.util
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location(
    "moo_gen", REPO_ROOT / "scripts" / "ci" / "generate-moo-json.py"
)
moo = importlib.util.module_from_spec(spec)
spec.loader.exec_module(moo)

TRANSFORM = "pep440_beta_to_store"

# (tag 版本, 期望商店版本) —— None 表示必须被拒绝
CASES = [
    ("1.0.3b11", "1.0.311"),
    ("1.0.3b9", "1.0.309"),
    ("1.0.3b1", "1.0.301"),
    ("1.0.3b99", "1.0.399"),
    ("1.0.3", "1.0.400"),
    ("1.0.2b8", "1.0.208"),
    ("1.0.2", "1.0.300"),
    ("1.0.3b08", "1.0.308"),       # 前导零按十进制，与上游 10# 一致
    # 以下必须拒绝：上游不会为它们产出安装包
    ("1.0.3b0", None),
    ("1.0.3b100", None),           # 会与 1.0.3 正式版的 1.0.400 撞车
    ("1.0.3rc1", None),
    ("1.0.3a1", None),
    ("1.0.3alpha1", None),
    ("1.0.3.dev1", None),
    ("1.0.3.post1", None),
    ("1.0", None),
    ("v1.0.3", None),
]

failed = 0
for tag, want in CASES:
    try:
        got = moo.store_version(tag, TRANSFORM)
    except ValueError:
        got = None
    ok = got == want
    if not ok:
        failed += 1
        print(f"FAIL  {tag}: 期望 {want!r}，实际 {got!r}")
    else:
        shown = "拒绝" if want is None else want
        print(f"OK    {tag} -> {shown}")

# 无 transform 时原样返回（普通本地应用不受影响）
assert moo.store_version("1.0.3b11", "") == "1.0.3b11"

if failed:
    print(f"\n{failed} 项失败")
    sys.exit(1)
print(f"\n全部 {len(CASES)} 项通过")
