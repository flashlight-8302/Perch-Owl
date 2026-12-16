# Optional chat features

Run `/bin/bash scripts/setup.sh --integrations` for presence checks only. It reports three yes/no indicators without opening chat or credential files. Never print the contents of the user's Codex database, transcripts, Keychain or Claude-Mem settings. Treat missing indicators as clues, not proof of broken services.

- **Chat list.** This release expects the compatible local Codex index at `~/.codex/state_5.sqlite`. A different storage layout may prevent listing. Keep local experiment monitoring available.
- **Summaries.** Use the signed-in Codex CLI bundled with ChatGPT.app, or an OpenAI-compatible Chat Completions endpoint. The user enters keys directly in **Settings / 设置**. For remote endpoints use HTTPS. Fetching models or testing an endpoint can contact the provider.
- **Saving and backup.** Install and start [Claude-Mem](https://github.com/thedotmack/claude-mem) separately only when requested. Its data directory alone does not prove the worker is running. A model can generate a draft before the memory write fails. Cloud sync detection pauses writes. Do not retry model calls blindly or enable sync or hooks as a side effect.

Before enabling remote summaries, explain the data flow and confirm the chosen chat and provider. A completed assistant reply of up to 22,000 characters can go to the model and may incur charges. Claude-Mem receives the summary, chat title, working directory and identifiers locally. Experiment files are outside that workflow.

Double-click the owl → **Settings / 设置** → choose a provider, model and detail level. Save, then enable only the selected chat. The next completed reply starts summarization. Archiving pauses it. Unarchiving resumes it. Report separately whether the chat was listed, the model responded and the result was saved. Never claim successful delivery from a file-presence check.
