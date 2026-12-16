---
name: perch-owl
description: Install or check the Perch Owl macOS desktop owl, verify its demo, detect and optionally install Claude-Mem for Perch Owl, or connect a user-selected experiment or Codex chat to Perch Owl. Use for Perch Owl setup requests in English or Chinese (安装桌面猫头鹰、检测或补装 Claude-Mem、接入实验、配置会话摘要). Do not activate for unrelated experiment or model work.
---

# Perch Owl

Reply in the user's language. Run commands on the target Mac, from the directory containing this file, or use absolute paths. Installing this skill alone does not install the app. Follow the user's requested scope.

## Check or install

1. Run `/bin/bash scripts/setup.sh --check`. This read-only preflight checks both app folders and Claude-Mem on loopback. It never calls a model or runs npm. A status question stops here. The app requires macOS 14+ on Apple silicon or Intel. If Codex is in a remote shell, switch to an authorized local Mac context or give the [download link](https://github.com/flashlight-8302/Perch-Owl/releases/tag/v0.1.1).
2. If an app exists, report the detected version and location. Preserve it, including older and newer versions. For unexpected paths, multiple copies or invalid bundles, explain what was found before proposing any change. Never replace an existing app as part of a first install.
3. For a requested installation, explain that v0.1.1 is ad hoc signed and not notarized. Use the command matching the request below. The app installer downloads the public release, checks a pinned SHA-256, copies the app to `~/Applications/Perch Owl.app`, and verifies the bundle. The hash checks the release bytes, not Apple approval. Stop on verification errors. Do not substitute another mirror, change the hash or use sudo.

   - **Perch Owl only** — `/bin/bash scripts/setup.sh --install`. Keep this scope when Claude-Mem was not requested.
   - **Both, including “install Claude-Mem if missing”** — Read [chat setup](references/chats.md), then run `/bin/bash scripts/setup.sh --install-with-memory`. If the app already exists, the memory step still runs. If the memory step stops, report the app result separately.
   - **Claude-Mem only for an existing owl** — Read [chat setup](references/chats.md), then use `/bin/bash scripts/claude-mem.sh --install` without reinstalling the owl.

4. When asked to open the app, use `/usr/bin/open "$HOME/Applications/Perch Owl.app"` for the new copy. For an existing installation, use its verified path only when the user trusts it. If macOS blocks first launch, stop and show [Apple’s instructions](https://support.apple.com/guide/mac-help/mh40616/mac). Do not remove quarantine, change security settings or launch the executable to get around a block.
5. To verify a **newly installed** copy when allowed, run `"$HOME/Applications/Perch Owl.app/Contents/MacOS/PerchOwl" --check-install`. This checks the bundled runtime and sample without opening a second GUI. Expect exit 0 and a PASS line mentioning `12/40`. A self-test does not prove the GUI opened. In the app, right-click the owl → **Experiment Monitor / 隔夜实验助手** → **Load demo / 载入示例**. The built-in example stays at **12/40**.

Report what actually succeeded, the app path, and any remaining first-open step. No account, separate Python, developer tools or Claude-Mem is needed for the owl and local monitoring. Language follows macOS. Right-click → **Settings / 设置** → **Language / 语言** to override it.

## Optional setup

- For a named experiment, read [experiment setup](references/experiments.md). Only edit the user's project if they requested integration. No experiment needs to run for installation.
- For chat summaries, backups or dependency diagnostics, read [chat setup](references/chats.md).
- Do not opt the user into recording, model calls, chat selection, SSH, backups or cloud sync as part of setup. Never request secrets in chat.
