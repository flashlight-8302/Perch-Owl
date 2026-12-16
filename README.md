<p align="center"><strong>English</strong> &nbsp;·&nbsp; <a href="README.zh-CN.md">简体中文</a></p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/perch-en.png">
    <img src="docs/perch-en.gif" width="100%" alt="Perch Owl sways and winks as an example training run advances from 27/40 to 40/40.">
  </picture>
</p>

<p align="center"><strong>Track runs on your Mac desktop. Summarize selected Codex chats.</strong></p>

<p align="center">
  <a href="https://github.com/flashlight-8302/Perch-Owl/releases/download/v0.1.1/Perch-Owl-0.1.1-universal.dmg"><img src="docs/download-en.png" width="226" alt="Download Perch Owl v0.1.1 for Mac (.dmg)"></a>
</p>

<p align="center">
  macOS 14+ &nbsp;·&nbsp; Apple silicon &amp; Intel<br>
  v0.1.1 &nbsp;·&nbsp; <a href="https://github.com/flashlight-8302/Perch-Owl/releases/latest">Latest release</a> &nbsp;·&nbsp;
  <a href="https://github.com/flashlight-8302/Perch-Owl/releases/download/v0.1.1/Perch-Owl-0.1.1-universal.dmg.sha256">SHA-256</a>
</p>

<details>
<summary><strong>Watch the full demo here (muted)</strong></summary>

<p align="center">
  <a href="https://raw.githubusercontent.com/flashlight-8302/Perch-Owl/main/docs/Perch-Owl-en.mp4"><img src="docs/demo-en.webp" width="324" alt="Select a status file, pin the experiment and see the run finish."></a>
</p>

</details>

## Get started

No login or Python setup needed for local monitoring.

### Install with Codex

Paste this into Codex **on your Mac**. The [skill](skills/perch-owl/SKILL.md) checks both installations first and keeps existing copies.

```text
Use $skill-installer to install this skill:
https://github.com/flashlight-8302/Perch-Owl/tree/main/skills/perch-owl
Read the installed SKILL.md now. Use it to install Perch Owl.
Check for Claude-Mem first and install it only if missing.
Open Perch Owl and check the built-in demo.
```

**Only tracking experiments?** Omit the Claude-Mem line. The owl installs in `~/Applications`.

A new Claude-Mem installation needs Node.js and npx. The official installer may install Bun. Choose your account and integrations in the local setup window. If an existing worker is offline, the skill reports it and skips reinstallation.

You can later ask Codex to “Use $perch-owl to connect this project’s training script to the owl.” The app works without the skill.

### Install manually

1. **Install.** Open the DMG and drag **Perch Owl** into **Applications**.
2. **Launch.** Open **Perch Owl** from Applications. If macOS blocks it, see [Apple’s guidance](https://support.apple.com/guide/mac-help/mh40616/mac).
3. **Try the demo.** Click **Load demo**. The sample stays at **12/40**.

**Language** · Perch Owl follows your Mac’s preferred languages by default. Right-click the owl and open **Settings → Language** (设置 → 语言). Choose **System**, **简体中文**, or **English**. The change applies immediately and persists after restart. New summaries use this language. Saved summaries remain unchanged.

| On the owl | What happens |
| :--- | :--- |
| Right-click | Choose **Experiment Monitor** to reopen the experiment monitor. |
| Double-click | Open your Codex chats and summary settings. |
| Drag to an edge | Tuck the owl away. At the top, it hangs upside down. |

## Track a run

Have your script update a file called `status.json`. To try it by hand, save this example.

```json
{
  "project": "Training",
  "title": "Epochs",
  "state": "running",
  "completed": 13,
  "total": 40
}
```

1. Click **Add experiment**. Select the file and confirm with **Start monitoring**.
2. Click the **pin** to keep this run on your desktop.
3. Change `completed` to `14` and save. Expect **14/40** in about five seconds.

Perch Owl reads the last progress your script reported. It can’t tell whether the process is still alive. Pausing monitoring leaves the experiment running.

<details>
<summary><strong>JSON fields and file limits</strong></summary>

Use one UTF-8 JSON file per run, up to 64 KiB. Select the file itself. Symlinks are unsupported. For reliable updates, write a temporary file and replace the original atomically.

| Field | Value |
| :--- | :--- |
| `project`, `title` | Optional labels for the project and run. |
| `completed`, `total` | Integers with `0 ≤ completed ≤ total` and `total > 0`. |
| `state` | `running`, `waiting`, `pending`, `done`, `stopped`, `error`, `partial`, `snapshot`, or `preview`. |

Use `done` only when the counts match. If a running file stops updating for 30 minutes, the monitor flags it as stale.

</details>

<details>
<summary><strong>Monitor a remote run over SSH</strong></summary>

Perch Owl supports one remote file. SSH monitoring is off by default. When enabled, it reads the file about every two minutes.

1. Verify the host and set up non-interactive SSH access. The remote machine needs Python 3.
2. Open **Sources → Add SSH source**.
3. Enter a trusted SSH alias and the absolute path to the remote JSON file.

Use only letters A–Z or a–z, digits, dots, slashes, hyphens, and underscores in the path.

</details>

## Summarize Codex chats

You’ll need compatible local Codex chats. Saving memories and running backups require a running [Claude-Mem](https://github.com/thedotmack/claude-mem) worker. The skill above can install it if missing.

1. Double-click the owl and open **Settings**.
2. Pick a model through your Codex account or a Chat Completions API.
3. Enable summaries for individual chats. The next completed assistant reply starts the first summary.

Archiving a chat pauses summaries. Restoring it resumes them.

> **Privacy** — All chats start with summaries off. A remote model receives assistant replies from enabled chats. Replies may contain sensitive information, and requests may incur charges. Experiment files stay out of model requests.

<details>
<summary><strong>Models, storage, and data sharing</strong></summary>

- Choose a default model and level of detail, or override them per project or chat. Memory mode keeps more context from a single reply. Usage counts come from the provider. Missing counts stay unknown.
- The app reads the chat list from `~/.codex/state_5.sqlite` and selected chat logs locally. Each summary uses up to 22,000 characters of one assistant reply.
- Codex mode uses the CLI in ChatGPT.app and your sign-in. Loading the model list can contact the provider. Remote custom endpoints require HTTPS. macOS Keychain stores API keys.
- Settings, drafts, and usage live in `~/Library/Application Support/Perch Owl/`. App preferences store experiment paths and SSH aliases. SSH is off by default.
- The app reads settings, logs, and database records in `~/.claude-mem/`. It sends the summary, chat title, working directory, and identifiers to the local Claude-Mem service. If it detects cloud sync, it pauses memory writes. A model request may already have been sent. Claude-Mem manages its own sync and backup policies.
- Changes to Codex or Claude-Mem can affect chats and backups. The experiment monitor works independently. Keep private chats, keys, hostnames, and real paths out of issue reports.

</details>

## Development and credits

<details>
<summary><strong>Build from source</strong></summary>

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

Perch Owl is an independent [MIT-licensed](LICENSE) project inspired by [Claude-Mem](https://github.com/thedotmack/claude-mem). Thanks to Alex Newman and the Claude-Mem community. Claude-Mem is a separate project with its own license. See [third-party notices](THIRD_PARTY_NOTICES.md).
