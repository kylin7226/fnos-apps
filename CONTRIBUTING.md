# 贡献指南

## 提 Issue

- **应用请求**：用「应用请求」模板，附上上游地址
- **问题反馈**：用「问题反馈」模板，**必须贴日志**，否则无法定位

## 提 PR

1. 先读 [项目规范](docs/conventions.md) 和 [新增应用](docs/adding-an-app.md)
2. 本地跑通：

```bash
bash scripts/static-check.sh <slug>
bash scripts/build-app.sh <slug>
bash scripts/verify-fpk.sh dist/<slug>_*.fpk
```

3. PR 描述里贴出上述命令的输出
4. 只改打包逻辑时，请说明原因（否则会被当成「无意义改动」）

## 不接受

- 修改上游业务逻辑或打补丁改源码
- 引入需要 root 运行的应用
- 在 `apps/<slug>/fnos/` 里放文档、测试或临时文件（这些都会进安装包）
- 未经说明修改 `shared/cmd/`（会影响全部应用，必须附 `test-lifecycle.sh` 输出）

## 提交信息

```
<类型>: <一句话>
```

`feat` / `fix` / `chore` / `docs` / `refactor`

## 许可证

提交的代码默认以 [MIT](LICENSE) 授权。
