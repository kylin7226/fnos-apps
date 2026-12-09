# Syncthing for fnOS

开源的点对点文件同步工具，多设备间加密同步，不依赖中心服务器。

- 上游项目: <https://github.com/syncthing/syncthing>
- 默认端口: 8384（Web UI），22000（同步协议）
- 打包模式: 原生二进制（Go 静态编译，无运行时依赖）
- 数据目录: 应用数据卷（`TRIM_PKGVAR`），包含配置、证书与同步索引

## 说明

Syncthing 的同步协议端口 22000 不通过应用中心管理，如需跨设备同步请自行放行。
本包只负责把上游官方二进制重新组织成 fnOS 安装格式，不修改任何业务逻辑。

## 本地构建

```bash
bash scripts/apps/syncthing/build.sh
bash scripts/build-fpk.sh syncthing app.tgz
bash scripts/verify-fpk.sh dist/syncthing_*_x86.fpk
```
