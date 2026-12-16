# Optional chat features

## Detect before installing

`/bin/bash scripts/setup.sh --integrations` checks Claude-Mem readiness and looks for the Codex chat index and CLI. For Claude-Mem alone use `/bin/bash scripts/claude-mem.sh --check`. These checks never invoke the launcher. They inspect installation markers and query only the loopback worker at Perch Owl’s configured port (otherwise 37700 + UID modulo 100). Never display raw settings, worker payloads, private transcripts or credentials.

| Result | Next action |
| --- | --- |
| `running` | Reuse the worker even if no launcher is on PATH. Check sync and backup status separately. |
| `starting` | Give the worker a moment, then check once more. |
| `installed` | Launcher or plugin found. Skip installation. Offer to start the existing worker through its original installation only if requested. |
| `existing data` or `unrecognized` | Settings, past data, another listener, or an inconclusive check. Stop and diagnose. Never overwrite or silently repair. |
| `not detected` | If requested, use the install command in SKILL.md. If the user knows about a custom installation, resolve it first. |

## First install only

Explain that the helper runs the [official installer](https://docs.claude-mem.ai/installation) from npm, pinned to `claude-mem@17.11.0`. It needs Node.js 20.19+ (20.x) or 22.12+ and npx. Setup may install Bun, start a local service and open a local setup window. If Node is missing, explain the prerequisite and offer to help install an appropriate Node LTS separately. Do not install extra runtimes silently.

Keep the installer running while the user completes browser setup. They choose accounts, providers and agent integrations themselves. Explain that automatic capture is separate from the owl’s per-chat switches. Do not enable recording, approve hooks or change trust settings for them. Do not pass a provider or IDE flag. Never share pairing links in chat. If setup is interrupted, recheck before doing anything else. Do not loop install attempts.

Report app installation, worker availability, sync restrictions and backup configuration separately. A health response alone cannot verify chat capture, recall, model access or a saved memory. Never generate test traffic to a paid model without authorization.

## Connect chats

- **Chat list.** This release expects the compatible local Codex index at `~/.codex/state_5.sqlite`. A different storage layout may prevent listing. Keep local experiment monitoring available.
- **Summaries.** Use the signed-in Codex CLI bundled with ChatGPT.app, or an OpenAI-compatible Chat Completions endpoint. The user enters keys directly in **Settings / 设置**. For remote endpoints use HTTPS. Fetching models or testing an endpoint can contact the provider.
- **Saving and backup.** These features use a running [Claude-Mem](https://github.com/thedotmack/claude-mem) worker. A model can generate a draft before the memory write fails. Cloud sync detection pauses writes. Do not retry model calls blindly or enable sync or hooks as a side effect.

Before enabling remote summaries, explain the data flow and confirm the chosen chat and provider. A completed assistant reply of up to 22,000 characters can go to the model and may incur charges. Claude-Mem receives the summary, chat title, working directory and identifiers locally. Experiment files are outside that workflow.

Double-click the owl → **Settings / 设置** → choose a provider, model and detail level. Save, then enable only the selected chat. The next completed reply starts summarization. Archiving pauses it. Unarchiving resumes it. Report separately whether the chat was listed, the model responded and the result was saved. Never claim successful delivery from a file-presence check.
