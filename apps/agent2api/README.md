# Agent2API

本地 AI 路由网关：复用各家 AI 客户端的登录态，用一个 `base_url` 调用 50+ 家模型额度，统一 OpenAI / Anthropic / 生图接口，多账号选路、签到、余额与请求报表一体管理。

- 上游项目：[aimod-cc/Agent2API](https://github.com/aimod-cc/Agent2API)（AGPL-3.0）
- 本包：原生二进制 + 前端静态文件，不依赖 Docker

## 端口

**只有一个端口：63065。** 面板和 API 都在它上面，按路径区分：

| 地址 | 用途 |
|---|---|
| `http://<飞牛IP>:63065` | 管理面板（桌面图标点这里） |
| `http://<飞牛IP>:63065/v1` | OpenAI 兼容入口，客户端 `base_url` 填这个 |
| `http://<飞牛IP>:63065/m` | 手机版 |
| `http://<飞牛IP>:63065/health` | 健康检查（无需鉴权） |

上游默认端口是 **3065**。本包**只把端口号改成 63065**，其余与上游一致：单端口、按路径区分、安装时没有需要填的东西。

> 换端口改三处即可：`fnos/manifest` 的 `service_port`、`fnos/ui/config` 的 `port`、
> `fnos/agent2api.sc` 的两个端口。启动脚本会自动跟随 `TRIM_SERVICE_PORT`。
>
> 不要试图用 `${wizard_xxx}` 让用户在安装向导里选端口：`manifest.service_port` 只认纯数字
> （带变量会让端口检查解析失败、服务起不来），`ui/config` 的 `port` 写变量在部分设备上
> 也不会被替换（桌面图标直接不生成）。

## 首次使用

1. 打开 `http://<飞牛IP>:63065`，注册管理员账号。
2. 进「插件」页安装需要的 provider 插件，再在「账号」页登录各家客户端。
3. 在「网关密钥」页创建一个 key。
4. 客户端里把 `base_url` 填成 `http://<飞牛IP>:63065/v1`，key 填上一步生成的。

## 数据与日志

| 内容 | 位置 |
|---|---|
| 数据库、账号、密钥 | `${TRIM_PKGVAR}/data`（卸载保留） |
| 服务日志 | `${TRIM_PKGVAR}/agent2api.log` |
| 应用文件共享目录 | `应用文件/agent2api` |

## 打包说明

- 载荷来自上游 `agent2api-server-linux-<arch>.tar.gz`，下载后按官方 `.sha256` 校验
- 启动包装脚本 `bin/agent2api-server` 只做三件事：定环境变量、建数据目录、`exec` 二进制。
  结构与 `apps/certimate` 同构
- **不设** `AGENT2API_PANEL_PORT`：那会把面板拆到第二个端口、主端口只剩 `/v1`，
  桌面图标就点不到面板了
- 登录验证码（`AGENT2API_CAPTCHA_ENABLED`）默认关闭：它依赖外部服务，NAS 上多半出不来图，会卡住登录
- 上游为 AGPL-3.0，本包只重新组织目录、不修改代码，许可证原文随包附带在 `LICENSE`

## 排障

```bash
cat /vol1/@appdata/agent2api/agent2api.log      # 启动日志与退出原因
curl -s http://127.0.0.1:63065/health           # 就绪检查
```

启动成功时日志里会有这几行（实测 Ubuntu 24.04 上 2 秒就绪）：

```
[Server] Agent2API 多提供商本地网关（Rust 进程内服务）启动中…
[Config] API 端口: 63065
[Config] 配置目录: /vol1/@appdata/agent2api/data
[Security] ⚠️ 尚未注册管理员且未配置 API Key：请立即打开 http://<面板地址>/login 完成首次注册
```

最后那行是正常的——首次安装还没注册管理员，打开面板注册即可。

想在本机之外验证二进制能不能跑，可以手动触发仓库里的 `Debug Agent2API` 工作流：
它会在 Ubuntu 里按安装包的完整环境变量跑一遍，并打印 `/health` 探测结果。
