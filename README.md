**English** · [简体中文](README.zh-CN.md)

![Perch Owl for macOS](docs/perch-en.png)

Perch Owl is a desktop owl that keeps your experiment progress in sight. Pin a run to the edge of your Mac screen and see how far it’s gone without reopening a terminal.

**[Download for Mac (.dmg)](https://github.com/flashlight-8302/Perch-Owl/releases/download/v0.1.0/Perch-Owl-0.1.0-universal.dmg)** · [Latest release](https://github.com/flashlight-8302/Perch-Owl/releases/latest) · [SHA-256](https://github.com/flashlight-8302/Perch-Owl/releases/download/v0.1.0/Perch-Owl-0.1.0-universal.dmg.sha256)

macOS 14 or later · Apple silicon and Intel · The app interface is in Simplified Chinese.

## Try the demo

1. Open the DMG and drag **Perch Owl** into **Applications**.
2. Launch **Perch Owl** from Applications. If macOS blocks it, review [Apple’s guidance](https://support.apple.com/guide/mac-help/mh40616/mac) before continuing.
3. Click **载入示例** (Load demo). You should see **Demo · 12/40**. This is a fixed example.

No account, developer tools, or separate Python installation is needed for the demo or local monitoring.

Can’t find the panel? Right-click the owl and choose **隔夜实验助手** (Experiment monitor). Drag the owl to a screen edge to tuck it away, or to the top to hang it upside down.

## Track your own experiment

Have your script update a file called `status.json` as it runs. Start with this example.

```json
{"project":"Training","title":"Epochs","state":"running","completed":13,"total":40}
```

Click **添加实验** (Add experiment) and select the file. Confirm with **添加监控** (Start monitoring). Click the pin to keep progress on your desktop. Change `completed` to `14` and save. The display should show **14/40** in about five seconds.

Perch Owl only reads the progress your script reports. It can’t tell whether a process is alive. Pausing monitoring leaves your experiment running.

<details>
<summary>File format and remote monitoring</summary>

- Use one UTF-8 JSON file per run, up to 64 KiB. Select the file itself, not a symlink. Write updates to a temporary file and replace the original atomically.
- Use integers for `completed` and `total`. The total must be positive, and progress must be between zero and the total. The labels `project` and `title` are optional.
- Use `running`, `waiting`, `pending`, `done`, `stopped`, `error`, `partial`, `snapshot`, or `preview` for `state`. Mark a run `done` only when the counts match. A running file becomes stale after 30 minutes without an update.
- For one remote file, open **监控来源 → 添加 SSH 来源**. Enter a trusted SSH host alias and an absolute JSON path. Use letters A–Z or a–z, digits, dots, slashes, hyphens, or underscores. Verify the host first and set up non-interactive SSH access. The remote host needs Python 3. While enabled, Perch Owl reads the file over SSH about every two minutes.

</details>

## Optional Codex summaries

Double-click the owl to open your chats. In **设置** (Settings), pick a model using your Codex account or a Chat Completions API. Turn on only the chats you want summarized. Summaries start with the next completed assistant reply. Archiving a chat pauses summaries and restoring it resumes them.

This requires compatible local Codex chats. To save memories or run backups, install and start [Claude-Mem](https://github.com/thedotmack/claude-mem) separately.

**Privacy** · No chats are selected by default. A remote model receives the selected replies, which may include sensitive information and incur charges. Experiment files are not sent to the model.

<details>
<summary>Models, storage, and data sharing</summary>

- Choose a default model and level of detail, or override them per project or chat. Memory mode keeps more context from a single reply. Usage counts come from the provider. Missing counts stay unknown.
- The app reads the chat list from `~/.codex/state_5.sqlite` and selected chat logs locally. Each summary uses up to 22,000 characters of one assistant reply.
- Codex mode uses the CLI in ChatGPT.app and your sign-in. Loading the model list can contact the provider. Remote custom endpoints require HTTPS. macOS Keychain stores API keys.
- Settings, drafts, and usage live in `~/Library/Application Support/Perch Owl/`. App preferences store experiment paths and SSH aliases. SSH is off by default.
- The app reads settings, logs, and database records in `~/.claude-mem/`. It sends the summary, chat title, working directory, and identifiers to the local Claude-Mem service. If it detects cloud sync, it pauses memory writes. A model request may already have been sent. Claude-Mem manages its own sync and backup policies.
- Changes to Codex or Claude-Mem can affect chats and backups. The experiment monitor works independently. Keep private chats, keys, hostnames, and real paths out of issue reports.

</details>

<details>
<summary>Build from source</summary>

Use Swift 6.2, the macOS 26 SDK, and Python 3 at `/usr/bin/python3`. The development build uses system Python. The DMG bundles Python.

```sh
git clone https://github.com/flashlight-8302/Perch-Owl.git
cd Perch-Owl
./test.sh
./build.sh .build
open ".build/Perch Owl.app"
```

Tests use simulated SSH and require no model credentials. See the [DMG build and release guide (Chinese)](packaging/README.md).

</details>

## Credits

Perch Owl is an independent [MIT-licensed](LICENSE) project inspired by [Claude-Mem](https://github.com/thedotmack/claude-mem). Thanks to Alex Newman and the Claude-Mem community. Claude-Mem is a separate project with its own license. See [third-party notices](THIRD_PARTY_NOTICES.md).
