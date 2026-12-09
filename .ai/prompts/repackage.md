# 任务：重新打包（上游版本未变）

---

应用 **<slug>** 的上游版本没变，但打包逻辑需要修正：<说明改了什么、为什么>。

请按以下步骤：

1. 改代码。注意区分改动的影响面：
   - 只改 `apps/<slug>/` 或 `scripts/apps/<slug>/` → 只影响这一个应用
   - 改 `shared/`、`scripts/build-fpk.sh`、`scripts/lib/`、`scripts/ci/` → 影响**所有**应用，必须先跑 `bash scripts/test-lifecycle.sh`
2. 更新 `apps/<slug>/CHANGELOG.md`，在**最前面**加一个新的 `## YYYY-MM-DD` 段落，写用户能感知的变化（不要写「更新 build.sh」）
3. 验证：
   ```bash
   bash scripts/static-check.sh <slug>
   bash scripts/build-app.sh <slug> <当前版本>
   bash scripts/verify-fpk.sh dist/<slug>_<版本>_*.fpk
   ```
4. 提交：`git commit -m "fix: <一句话>"`
5. 告诉我需要用什么参数触发 CI 重发：
   ```
   gh workflow run build-apps.yml -f app=<slug> -f revision=r<N>
   ```

说明：`scripts/ci/resolve-release-tag.sh` 会自动计算下一个修订号，同一版本重发会得到 `<slug>/v<版本>-r1`、`-r2`。发布说明会自动带上「需卸载重装」的提示，不需要你手写。
