# Ignis

在浏览器中运行 Obsidian 的 fnOS Docker 应用——不是 VNC 远程桌面，而是真正的 Web App，笔记库保存在 NAS 上。

- 上游项目：[Nystik-gh/ignis](https://github.com/Nystik-gh/ignis)（**AGPL-3.0**）
- 镜像：`nobbe/ignis`，由 fnOS 在安装时从 Docker Hub 拉取；本仓库只打包 compose，不修改上游镜像
- 容器首次启动会从 Obsidian 官方源下载 Obsidian 程序，约 1-2 分钟，请耐心等待

## ⚠️ 安全须知（务必先读）

1. **Ignis 没有内置认证**——任何能访问到该端口的人都能读写你的全部笔记。
2. **Ignis 要求 HTTPS（secure context）**——官方明确说明：通过 `localhost` 访问可直接用，但通过局域网或公网访问必须走 HTTPS，否则浏览器会禁用 Ignis 依赖的功能（剪贴板、Service Worker、PWA 等），表现为功能残缺。
3. 因此：**不要把本应用的端口直接映射到公网或不受信任的局域网**。正确做法是经反向代理开启 HTTPS，并在反代层前置认证（见下方方案）。

桌面入口（`http://飞牛IP:59181`）是纯 HTTP，仅作快捷方式；要完整使用请通过反代的 HTTPS 地址访问。

## 配置界面（一个端口）

安装引导（`wizard/install`）和应用中心「设置」（`wizard/config`）均包含访问端口输入框：

| 字段 | 界面标签 | 默认值 | 效果 |
|---|---|---|---|
| `port` | 访问端口 | `59181` | 宿主机映射端口 = 容器监听端口（`PORT`）= 桌面入口端口，三处同步 |

- 修改设置保存后 fnOS 重建容器，新端口立即生效（向导变量在容器创建前注入 compose）。
- 自定义端口后需在 fnOS 防火墙放行对应端口（`.sc` 默认放行 59181）。
- 变量名规则：compose 与 ui/config 里引用名必须 == wizard 的 field 名（`port`，不带 `wizard_` 前缀）。

## 数据与权限

| 内容 | 容器内 | NAS 位置 |
|---|---|---|
| Obsidian 笔记库 | `/vaults` | `${TRIM_PKGVAR}/vaults` |
| Ignis 状态（插件配置、同步状态、token） | `/app/data` | `${TRIM_PKGVAR}/data` |
| Obsidian 程序缓存 | `/app/obsidian-app` | `${TRIM_PKGVAR}/obsidian-app` |

- 三个目录均在 `TRIM_PKGVAR` 下，卸载应用时保留；也已通过 `data-share` 暴露到「应用文件」，可直接在文件管理器里管理 vault。
- `PUID=1000` / `PGID=1000` 固定（Ignis 用这两个 ID 写文件）。若笔记目录属主不是 1000，可能出现写文件失败——这是当前固定值的已知限制，遇到时不要在本应用设置页找（没有该选项），需自行调整 NAS 侧目录属主。

## HTTPS + 认证方案（推荐，必须）

TLS 终结在反向代理层，Ignis 容器只处理 HTTP。抗反代软件（Nginx / Caddy / Lucky / Nginx Proxy Manager）部署在飞牛 NAS 上，把 HTTPS 请求转发到本应用的 `http://127.0.0.1:59181`。

### 关键要求

- **反代必须把 HTTPS 正确传递给浏览器**：浏览器看到的是 `https://你的域名`，满足 secure context。
- **认证放在反代层**：Nginx basic auth、Authelia、Authentik 等均可；Ignis 自身无认证。
- **`WS_ORIGINS` 保持 unset**：Ignis 的 WebSocket Origin 白名单是「含 scheme 的精确匹配」。如果在 Ignis 里设置成 `https://域名`，桌面 `http://IP:59181` 入口的 WebSocket 会失效。默认 unset 接受任意 Origin，访问控制交给反代层即可。（compose 里预留了注释行供高级用户参考。）
- SSE / 长连接：Ignis 的标签页实时同步用 WebSocket，反代需支持 WebSocket 升级（Nginx 的 `proxy_http_version 1.1` + `Upgrade`/`Connection` 头），并适当放宽读超时。

### Caddy 示例（自动证书，最简）

```
ignis.你的域名.com {
    basicauth {
        用户名 密码哈希
    }
    reverse_proxy 127.0.0.1:59181
}
```

Caddy 自动申请并续期 Let's Encrypt 证书（需要域名解析到 NAS 且公网 80/443 可达）。

### Nginx 示例

```nginx
server {
    listen 443 ssl http2;
    server_name ignis.你的域名.com;

    ssl_certificate     /path/to/fullchain.pem;
    ssl_certificate_key /path/to/privkey.pem;

    location / {
        auth_basic "Ignis";
        auth_basic_user_file /path/to/.htpasswd;

        proxy_pass http://127.0.0.1:59181;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        # WebSocket 升级（标签页实时同步需要）
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_read_timeout 3600s;
    }
}
```

> 没有公网 IP 的场景：可用 Tailscale serve / Cloudflare Tunnel 等提供 HTTPS 入口，再在其上叠加认证。

## 首次使用

1. 通过反代 HTTPS 地址打开 Ignis（强烈建议，见上）；首次会进入 vault manager。
2. 创建一个 vault（或把已有 vault 文件夹放进「应用文件/ignis/vaults」）。
3. 之后即可在浏览器里使用 Obsidian 的核心功能、主题与大部分社区插件。

## 排障

```bash
docker ps --filter name=ignis                    # 容器状态
docker logs -f ignis                             # 首次启动下载 Obsidian 的进度
curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:59181/   # 探活（首次约 1-2 分钟后返回 200）
```

## 版本跟进

CI 每天探测 Docker Hub `nobbe/ignis` 的纯 `X.Y.Z` tag（跳过 latest/beta/hotfix），有新版本自动构建并发布 x86 + arm 双架构安装包。用户可在应用中心升级。
