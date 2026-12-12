[Agent2API]
title="Agent2API"
desc="Agent2API local AI gateway"
port_forward="yes"
; 3066 = 管理面板端口（桌面图标走这个）
; 63065 = API 网关端口
; 两个端口都写死在 bin/agent2api-server 里，改端口要同步改 manifest 与 ui/config
src.ports="3066/tcp,63065/tcp"
dst.ports="3066/tcp,63065/tcp"
