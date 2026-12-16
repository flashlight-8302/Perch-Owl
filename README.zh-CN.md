<p align="center"><a href="README.md">English</a> &nbsp;·&nbsp; <strong>简体中文</strong></p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/perch.png">
    <img src="docs/perch-zh.gif" width="100%" alt="倒挂的 Perch Owl 眨着眼睛，示例进度从 27/40 增加到 40/40。">
  </picture>
</p>

<p align="center"><strong>在桌面看实验进度，按需整理 Codex 会话。</strong></p>

<p align="center">
  <a href="https://github.com/flashlight-8302/Perch-Owl/releases/download/v0.1.1/Perch-Owl-0.1.1-universal.dmg"><img src="docs/download-zh.png" width="182" alt="下载 Perch Owl v0.1.1 Mac 安装包（DMG）"></a>
</p>

<p align="center">
  macOS 14+ &nbsp;·&nbsp; Apple 芯片和 Intel<br>
  v0.1.1 &nbsp;·&nbsp; <a href="https://github.com/flashlight-8302/Perch-Owl/releases/latest">最新版本</a> &nbsp;·&nbsp;
  <a href="https://github.com/flashlight-8302/Perch-Owl/releases/download/v0.1.1/Perch-Owl-0.1.1-universal.dmg.sha256">SHA-256 校验文件</a>
</p>

<details>
<summary><strong>展开观看完整演示（静音）</strong></summary>

<p align="center">
  <a href="https://raw.githubusercontent.com/flashlight-8302/Perch-Owl/main/docs/Perch-Owl.mp4"><img src="docs/demo.webp" width="324" alt="选择状态文件、置顶实验、查看完成进度。"></a>
</p>

</details>

## 安装和试用

本机监控无需登录。安装包自带 Python。

### 让 Codex 帮你安装

把下面这段话发给 Mac 上的 Codex。[安装技能](skills/perch-owl/SKILL.md)会先检查两个应用。已有版本会保留。

```text
请用 $skill-installer 安装这个技能
https://github.com/flashlight-8302/Perch-Owl/tree/main/skills/perch-owl
现在读取已安装的 SKILL.md。
用它安装 Perch Owl。
先检测 Claude-Mem，仅在缺失时安装。
打开猫头鹰。
验证内置示例。
```

**只想看实验进度？** 删掉上面提到 Claude-Mem 的一行即可。猫头鹰默认装在 `~/Applications`。

新装 Claude-Mem 需要 Node.js 和 npx。官方安装器可能会安装 Bun。请在本机设置页自行选择账号和集成。已有服务未运行时，技能会提示检查，不会重装。

以后可以对 Codex 说「用 $perch-owl 接入这个项目的训练脚本」。手动安装无需这个技能。

### 手动安装

1. 打开下载的 DMG。
2. 将 **Perch Owl** 拖到「应用程序」。
3. 从「应用程序」启动 **Perch Owl**。
4. 点击 **「载入示例」**。

看到 **Demo · 12/40** 就成功了。示例进度固定不变。若系统拦截应用，请先阅读 [Apple 的说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。

**切换语言**　应用默认跟随系统语言。右键点击猫头鹰。打开「设置 → 语言」。可选「跟随系统」「简体中文」或「English」。如果界面为英文，入口是 **Settings → Language**。

语言选择立即生效，重启后保留。新摘要使用所选语言。已保存的摘要保持原样。

| 操作 | 猫头鹰的功能 |
| :--- | :--- |
| 右键点击 | 从菜单打开 **「隔夜实验助手」**。 |
| 双击 | 查看 Codex 会话和摘要设置。 |
| 拖到边缘 | 猫头鹰会收起来。拖到顶部还能倒挂。 |

## 查看自己的实验进度

让实验脚本定期更新 `status.json`。也可以先把下面的示例保存为同名文件。

```json
{
  "project": "Training",
  "title": "Epochs",
  "state": "running",
  "completed": 13,
  "total": 40
}
```

1. 点击 **「添加实验」**。
2. 选中刚保存的 `status.json`。
3. 点击 **「添加监控」**。
4. 点击 **图钉**。

进度会留在桌面上。试着将 `completed` 改为 `14`。保存约 5 秒后，进度应变成 **14/40**。

猫头鹰只读取文件里的进度。它无法判断实验进程是否仍在运行。暂停监控不会停止实验。

<details>
<summary><strong>JSON 字段和文件限制</strong></summary>

每个实验用一个 UTF-8 JSON 文件。每个文件最大 64 KiB。请选择文件本身。猫头鹰不支持符号链接。建议脚本先写入临时文件。写完后再原子替换原文件。

| 字段 | 取值 |
| :--- | :--- |
| `project`、`title` | 项目名和任务名。两项都可以省略。 |
| `completed`、`total` | 整数，满足 `0 ≤ completed ≤ total` 且 `total > 0`。 |
| `state` | 任务状态。可选值见下表。 |

| 状态 | 含义 |
| :--- | :--- |
| `running`、`waiting`、`pending` | 运行中、等待中、待开始 |
| `done`、`stopped`、`error` | 已完成、已停止、出错 |
| `partial`、`snapshot`、`preview` | 部分完成、快照、预演 |

全部完成后才可填写 `done`。运行中超过 30 分钟未更新，面板会提示超时。

</details>

<details>
<summary><strong>通过 SSH 查看远程实验</strong></summary>

远程监控默认关闭。目前支持一个远程文件。开启后，猫头鹰约每两分钟只读查询一次。

远端需安装 Python 3。请先验证主机身份。请配置免交互 SSH 登录。

1. 打开「监控来源」。
2. 点击「添加 SSH 来源」。
3. 填写可信主机的 SSH 别名。
4. 填写远端 JSON 文件的绝对路径。

路径仅支持英文字母、数字、点、斜线、短横线和下划线。

</details>

## 整理 Codex 会话

此功能需要兼容的本机 Codex 会话。保存记忆和备份还需要 [Claude-Mem](https://github.com/thedotmack/claude-mem)。上面的技能可以帮你安装。使用前请确认服务已启动。

1. 双击猫头鹰。
2. 打开 **「设置」**。
3. 选择 Codex 账户或自定义 API。
4. 选择可用模型。
5. 只打开想总结的会话开关。

自定义 API 需支持 Chat Completions。摘要从下一条完整的助手答复开始。归档后自动暂停。取消归档后自动恢复。

> **隐私提醒**　所有会话的摘要开关默认关闭。远程模型会收到所选会话的助手答复。答复里可能包含敏感信息。调用模型可能产生费用。猫头鹰不会把实验文件发给模型。

<details>
<summary><strong>模型、数据存储和隐私</strong></summary>

- 项目和会话可以单独指定模型与摘要档位。Memory 档会保留单条答复的更多细节。用量来自模型返回值。缺失时不按零计算。
- 会话列表来自 `~/.codex/state_5.sqlite`。猫头鹰读取所选会话的本机日志。每次摘要最多处理一条答复的 22,000 个字符。
- Codex 模式使用 ChatGPT.app 内的命令行工具。此模式需要登录。加载模型列表可能联网。远程自定义接口必须使用 HTTPS。API 密钥保存在 macOS 钥匙串中。
- 设置、草稿和用量保存在 `~/Library/Application Support/Perch Owl/`。应用偏好设置保存实验路径和 SSH 别名。SSH 默认关闭。
- 猫头鹰读取 `~/.claude-mem/` 下的设置、日志和数据库。它向本机 Claude-Mem 服务提交摘要、会话标题、工作目录和标识。检测到云同步后，猫头鹰会暂停写入记忆。模型请求可能已经发出。Claude-Mem 自行管理同步和备份。
- 上游更新可能影响会话和备份功能。实验监控可独立使用。反馈问题时请隐去会话原文、密钥、主机名和真实路径。

</details>

## 开发与致谢

<details>
<summary><strong>从源码构建</strong></summary>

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

Perch Owl 的灵感来自 [Claude-Mem](https://github.com/thedotmack/claude-mem)。感谢 Alex Newman 和 Claude-Mem 社区。本项目独立维护，采用 [MIT 许可](LICENSE)。Claude-Mem 保留其上游许可。详见[第三方许可说明](THIRD_PARTY_NOTICES.md)。
