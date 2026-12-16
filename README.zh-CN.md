[English](README.md) · **简体中文**

![Perch Owl 桌面猫头鹰](docs/perch.png)

Perch Owl 是一只住在 Mac 屏幕边缘的猫头鹰。把实验进度钉在桌面上，抬头就能看到跑了多少。

**[下载 Mac 安装包（DMG）](https://github.com/flashlight-8302/Perch-Owl/releases/download/v0.1.0/Perch-Owl-0.1.0-universal.dmg)** · [最新版本](https://github.com/flashlight-8302/Perch-Owl/releases/latest) · [SHA-256 校验文件](https://github.com/flashlight-8302/Perch-Owl/releases/download/v0.1.0/Perch-Owl-0.1.0-universal.dmg.sha256)

支持 macOS 14 及以上版本，兼容 Apple 芯片和 Intel。应用界面为简体中文。

## 先试试自带的示例

1. 打开下载的 DMG。
2. 将 **Perch Owl** 拖到「应用程序」。
3. 从「应用程序」启动 **Perch Owl**。
4. 点击「载入示例」。

看到 **Demo · 12/40** 就成功了。示例进度固定不变。

试用和本机监控都无需登录。安装包内置 Python，无需安装开发工具。

- 系统拦截了应用？请先阅读 [Apple 的说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。
- 找不到面板？右键点击猫头鹰。选择「隔夜实验助手」。
- 想收起猫头鹰？把它拖到屏幕边缘。拖到顶部还能倒挂。

## 看自己的实验进度

让实验脚本定期更新 `status.json`。可以先用下面的内容试一次。

```json
{"project":"Training","title":"Epochs","state":"running","completed":13,"total":40}
```

1. 点击「添加实验」。
2. 选中刚保存的 `status.json`。
3. 点击「添加监控」。
4. 点击图钉。
5. 将 `completed` 改为 `14`。
6. 保存文件。

图钉会把进度留在桌面上。保存约 5 秒后，进度应变成 **14/40**。猫头鹰只读取文件里的进度。它无法判断实验进程是否仍在运行。暂停监控不会停止实验。

<details>
<summary>状态文件格式和远程监控</summary>

每个实验用一个 UTF-8 JSON 文件。每个文件最大 64 KiB。请选择文件本身。猫头鹰不支持符号链接。建议脚本先写入临时文件。写完后再原子替换原文件。

- `project` 和 `title` 分别是项目名和任务名。两项都可以省略。
- `completed` 和 `total` 都要填整数。总数必须大于零。完成数不能小于零或超过总数。
- `state` 支持下表中的状态。全部完成后才可填写 `done`。运行中超过 30 分钟未更新，面板会提示超时。

| 状态 | 含义 |
| --- | --- |
| `running`、`waiting`、`pending` | 运行中、等待中、待开始 |
| `done`、`stopped`、`error` | 已完成、已停止、出错 |
| `partial`、`snapshot`、`preview` | 部分完成、快照、预演 |

远程监控支持一个文件。远端需安装 Python 3。请先验证主机身份。请配置免交互 SSH 登录。

1. 打开「监控来源」。
2. 点击「添加 SSH 来源」。
3. 填写可信主机的 SSH 别名。
4. 填写远端 JSON 文件的绝对路径。

路径仅支持英文字母、数字、点、斜线、短横线和下划线。开启后，猫头鹰约每两分钟只读查询一次。

</details>

## 整理 Codex 会话（可选）

1. 双击猫头鹰。
2. 打开「设置」。
3. 选择 Codex 账户或自定义 API。
4. 选择可用模型。
5. 只打开想总结的会话开关。

摘要从下一条完整的助手答复开始。归档后自动暂停。取消归档后自动恢复。

此功能需要兼容的本机 Codex 会话。自定义 API 需支持 Chat Completions。保存记忆和备份需要 [Claude-Mem](https://github.com/thedotmack/claude-mem)。请单独安装该服务。使用前请先启动它。

**隐私提醒**　新安装默认不勾选任何会话。远程模型会收到所选会话的助手答复。答复里可能包含敏感信息。调用模型可能产生费用。猫头鹰不会把实验文件发给模型。

<details>
<summary>模型、数据存储和隐私</summary>

- 项目和会话可以单独指定模型与摘要档位。Memory 档会保留单条答复的更多细节。用量来自模型返回值。缺失时不按零计算。
- 会话列表来自 `~/.codex/state_5.sqlite`。猫头鹰读取所选会话的本机日志。每次摘要最多处理一条答复的 22,000 个字符。
- Codex 模式使用 ChatGPT.app 内的命令行工具。此模式需要登录。加载模型列表可能联网。远程自定义接口必须使用 HTTPS。API 密钥保存在 macOS 钥匙串中。
- 设置、草稿和用量保存在 `~/Library/Application Support/Perch Owl/`。应用偏好设置保存实验路径和 SSH 别名。SSH 默认关闭。
- 猫头鹰读取 `~/.claude-mem/` 下的设置、日志和数据库。它向本机 Claude-Mem 服务提交摘要、会话标题、工作目录和标识。检测到云同步后，猫头鹰会暂停写入记忆。模型请求可能已经发出。Claude-Mem 自行管理同步和备份。
- 上游更新可能影响会话和备份功能。实验监控可独立使用。反馈问题时请隐去会话原文、密钥、主机名和真实路径。

</details>

<details>
<summary>从源码构建</summary>

请准备 Swift 6.2 和 macOS 26 SDK。源码构建使用 `/usr/bin/python3`。

```sh
git clone https://github.com/flashlight-8302/Perch-Owl.git
cd Perch-Owl
./test.sh
./build.sh .build
open ".build/Perch Owl.app"
```

测试使用模拟 SSH，无需模型凭证。制作 DMG 请看[打包和发布说明](packaging/README.md)。

</details>

## 致谢与许可

Perch Owl 的灵感来自 [Claude-Mem](https://github.com/thedotmack/claude-mem)。感谢 Alex Newman 和 Claude-Mem 社区。本项目独立维护，采用 [MIT 许可](LICENSE)。Claude-Mem 保留其上游许可。详见[第三方许可说明](THIRD_PARTY_NOTICES.md)。
