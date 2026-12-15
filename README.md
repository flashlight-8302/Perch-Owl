![Perch Owl · 会话摘要与隔夜实验](docs/perch.png)

# Perch Owl

**[下载 Perch Owl v0.1.0 通用版 DMG](https://github.com/flashlight-8302/Perch-Owl/releases/download/v0.1.0/Perch-Owl-0.1.0-universal.dmg)** · [SHA-256](https://github.com/flashlight-8302/Perch-Owl/releases/download/v0.1.0/Perch-Owl-0.1.0-universal.dmg.sha256) · macOS 14+ · Apple 芯片和 Intel

> **本版未经 Apple 公证。** 应用使用本地临时签名。首次打开时，macOS 可能会拦截。仅在确认来源可信后，按 [Apple 官方说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac) 操作。请勿关闭系统安全保护。

1. 打开 DMG。
2. 将 Perch Owl 拖到「应用程序」。
3. 从「应用程序」启动 Perch Owl。
4. 在首次打开的面板中点击「载入示例」。
5. 确认 Demo 显示 **12/40**。

没有看到面板？右键猫头鹰，选择「隔夜实验助手」。

DMG 内置 Python 运行环境。桌宠和本机实验监控无需登录，也无需安装 Xcode。真实进度来自你选择的状态文件。会话摘要需要兼容的 Codex 会话和模型服务。保存记忆与备份需要另行配置 Claude-Mem。

一只住在 macOS 屏幕边缘的猫头鹰。它会显示实验进度，也能帮你把选中的 Codex 会话整理成工作记录。

Perch Owl grew out of a workflow built around [Claude-Mem](https://github.com/thedotmack/claude-mem). It is an independent, unofficial macOS companion. The experiment monitor works on its own.

**项目缘起**　感谢 Alex Newman 和 Claude-Mem 社区。我们最初想在桌面上看到 Claude-Mem 的工作状态，后来加入了逐会话摘要、用量统计和隔夜实验监控。本项目独立维护，未获上游官方背书。请参阅[上游与许可说明](THIRD_PARTY_NOTICES.md)。

## 从源码启动

运行目标为 macOS 14 及以上。构建需要 Swift 6.2、macOS 26 SDK 和系统路径下的 Python 3。请先用 `xcrun swiftc --version` 和 `/usr/bin/python3 --version` 检查环境。

```sh
git clone https://github.com/flashlight-8302/Perch-Owl.git
cd Perch-Owl
./build.sh .build
open ".build/Perch Owl.app"
```

DMG 为 v0.1.0 的第 2 次构建。安装版增加了内置运行环境、首次启动引导和示例。应用包内的 `Contents/Resources/distribution.patch` 记录了 Swift 改动。[CPython 3.13.18](https://github.com/astral-sh/python-build-standalone/releases/tag/20261211) 及组件许可见应用包的 `Contents/Resources/Runtime/`。

源码构建使用系统 Python。构建脚本只在本机临时签名。

- 单击猫头鹰，与它互动。双击打开会话面板。
- 拖到屏幕边缘收起。拖到顶部可以倒挂。
- 在设置中调整大小、动效和玻璃透明度。旧系统使用普通外观。

## 用自己的文件试一次实验监控

1. 右键猫头鹰，打开「隔夜实验助手」。
2. 点击「添加实验」。选择 [examples/status.json](examples/status.json)。
3. 确认 Demo 显示 12/40，状态为等待中。
4. 将示例的 `state` 改为 `running`，把 `completed` 改为 13。保存后约 5 秒，进度会更新。
5. 点击图钉，把进度放到桌面。点击实验卡片可查看依据。

支持多个本机文件。每个文件描述一项任务。请让实验程序定期更新 UTF-8 JSON，建议先写临时文件，再原子替换。

```json
{"project":"Demo","title":"Validation","state":"running","completed":13,"total":40}
```

| 字段 | 含义 |
| --- | --- |
| `project`、`title` | 可选。用于分组和展示。 |
| `completed`、`total` | 整数，满足 0 ≤ completed ≤ total 且 total > 0。 |
| `state` | running、waiting、pending、done、stopped、error、partial、snapshot 或 preview。 |

文件上限 64 KiB。监控器拒绝直接指向符号链接的文件。运行中的文件若超过 30 分钟没有更新，面板会提示超时。状态来自文件，无法单独证明进程存活或结果有效。暂停监控不会停止任务。

**可选 SSH**　打开「监控来源 → 添加 SSH 来源」。填写可信的 SSH 主机别名和远端 JSON 绝对路径。主机须已通过本机 SSH 验证，支持非交互登录，远端需有 Python 3。路径限英文字母、数字、点、斜线、短横线和下划线。当前支持一个远端文件。启用后约每两分钟执行一次固定的只读 Python 探针。关闭或移除来源后不再发起新查询。应用不启动或重跑实验。

## 会话和记忆

实验监控可独立运行。会话功能依赖兼容的 Codex 本地数据格式。保存记忆、查看服务和备份还需独立安装并启动 [Claude-Mem](https://github.com/thedotmack/claude-mem)。

1. 双击猫头鹰，进入设置。选择 Codex 账户或自定义接口。
2. 刷新模型，选择账户可用的具体模型。自定义接口需支持 Chat Completions。
3. 设置摘要详细程度。项目和会话可单独覆盖默认值。
4. 只为希望总结的会话打开开关。下一轮完整答复结束后，查看摘要与用量。

归档会暂停该会话的摘要，取消归档后恢复。Memory 档会保留更多细节，输入范围仍限于单条答复。用量取自模型返回值，缺失时不会按零计算。

### 数据与兼容性

- 新安装默认不选中会话，不配置 SSH。实验监控不会把状态文件交给摘要模型。
- 会话面板读取 `~/.codex/state_5.sqlite`。摘要读取所选会话的本机日志。模型接收后续已完成的助手答复，最多 22,000 个字符。答复本身可能引用敏感信息。启用远程模型前请确认发送范围和费用。
- Codex 模式依赖 ChatGPT.app 内的 Codex CLI 和当前登录。加载模型列表可能联网。自定义 API 密钥存入 macOS 钥匙串。远端 API 地址须使用 HTTPS。
- 设置、摘要草稿和用量保存在 `~/Library/Application Support/Perch Owl/`。实验路径和 SSH 别名保存在应用偏好设置中。
- 应用通过本机 HTTP 接口向 Claude-Mem 保存摘要、会话标题、工作目录及标识信息。它也会读取 `~/.claude-mem/` 中的设置、日志和数据库。检测到云同步已配置时，会暂停写入记忆。模型请求可能已发出。上游服务的同步和备份策略由其自身决定。
- 本版适配特定的数据库结构、CLI 路径和本机接口。上游版本变化可能影响集成。若会话或备份不可用，仍可使用右键菜单打开实验面板。

## 测试和许可

运行 `./test.sh` 检查 Swift 组件及 Python 逻辑。SSH 测试使用本地模拟，测试无需真实模型凭证。

Perch Owl 的独立实现采用 [MIT](LICENSE) 许可。Claude-Mem 单独安装，保留其[上游许可](https://github.com/thedotmack/claude-mem/blob/main/LICENSE)。请勿在 Issue 中粘贴会话原文、密钥、主机名或真实实验路径。
