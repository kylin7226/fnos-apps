[Agent2API-Docker]
title="Agent2API"
desc="Agent2API local AI gateway (Docker)"
port_forward="yes"
; 默认：Web/API 网关 3065，管理面板 3066；自定义端口需同步放行防火墙
src.ports="3065/tcp,3066/tcp"
dst.ports="3065/tcp,3066/tcp"
