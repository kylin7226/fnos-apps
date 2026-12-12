[Agent2API]
title="Agent2API"
desc="Agent2API local AI gateway"
port_forward="yes"
; 3066 = 管理面板默认端口（安装向导里可改，改了这里要同步改）
; 63065 = API 网关端口，固定
; 这个文件不支持变量，所以写的是默认值
src.ports="3066/tcp,63065/tcp"
dst.ports="3066/tcp,63065/tcp"
