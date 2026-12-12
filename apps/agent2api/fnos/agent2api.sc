[Agent2API]
title="Agent2API"
desc="Agent2API local AI gateway"
port_forward="yes"
; 管理面板 3065（桌面入口，向导可改）；API 网关 63065（写死）
src.ports="3065/tcp,63065/tcp"
dst.ports="3065/tcp,63065/tcp"
