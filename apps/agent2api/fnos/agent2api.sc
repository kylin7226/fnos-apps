[Agent2API]
title="Agent2API"
desc="Agent2API local AI gateway"
port_forward="yes"
; 面板与 API 同一个端口：/ 是面板，/v1 是 OpenAI 兼容入口
src.ports="63065/tcp"
dst.ports="63065/tcp"
