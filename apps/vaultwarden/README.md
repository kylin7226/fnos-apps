# Vaultwarden for fnOS

轻量级 Bitwarden 兼容密码管理服务端，Rust 编写，资源占用低。

- 上游项目: <https://github.com/dani-garcia/vaultwarden>
- 镜像: `docker.io/vaultwarden/server`
- 默认端口: 8880
- 打包模式: Docker 容器（`config/resource` 声明 `docker-project`，启停由 fnOS 平台管理）
- 数据目录: 应用数据卷 `/data`（SQLite 数据库、附件、RSA 密钥）

## 首次使用

1. 打开应用，使用邮箱注册第一个账号（该账号即管理员）
2. 单人使用时建议在设置中关闭注册，或卸载重装时选择「禁止注册」
3. 密码库数据在应用数据卷中，升级不会丢失

## 本地构建

```bash
bash scripts/apps/vaultwarden/build.sh
bash scripts/build-fpk.sh vaultwarden app.tgz
bash scripts/verify-fpk.sh dist/vaultwarden_*_x86.fpk
```
