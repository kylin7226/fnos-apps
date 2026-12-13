[Agent2API]
title="Agent2API"
desc="Agent2API local AI gateway"
port_forward="yes"
; 原有 port 与新增 api_port 默认均为 3065；值相同时共用，不同时需按实际端口转发
src.ports="3065/tcp"
dst.ports="3065/tcp"
