# Connect an experiment

Find where the requested script commits a completed result. Reuse a compatible status file if one exists. Otherwise add a small progress writer near that point. Keep the existing result files, counters and resume logic intact. Never invent completed counts, restart a job, or claim a running process was patched.

Use a different file per run. It must be a regular UTF-8 JSON file, at most 64 KiB, without a symlink at the file path. `completed` and `total` are integers with `0 <= completed <= total` and `total > 0`. Project and title are optional.

```json
{"project":"Training","title":"Validation","state":"running","completed":13,"total":40}
```

- Valid states include `waiting`, `pending`, `running`, `partial`, `stopped`, `error`, `snapshot`, `preview` and `done`. Use `done` only when both counts match and the work succeeded.
- Write a temporary file in the same directory and atomically replace the status file. Use one coordinating writer for parallel tasks. Do not embed logs, prompts or credentials. A running file older than 30 minutes is marked stale. This signal alone cannot establish failure.
- Test with synthetic counts in a temporary directory. For a trusted installed app, its reader can be called offline with absolute paths, without a separate Python install.

```bash
resources="$HOME/Applications/Perch Owl.app/Contents/Resources"
"$resources/Runtime/bin/python3.13" -IB "$resources/projects.py" "$absolute_test_json"
```

Check the returned row's `kind`, `done`, and `total`. An invalid file can return `unknown` with exit code 0. Report the real file path to select, separate from test data.

Right-click the owl → **Experiment Monitor / 隔夜实验助手** → **Add experiment / 添加实验** → select the file → **Start monitoring / 添加监控**. Pin the run. Local files refresh roughly every five seconds.

For remote monitoring only when requested, confirm the trusted host alias and file scope before using SSH. The app supports one absolute remote JSON path, a preverified non-interactive SSH connection and remote Python 3. Use **Sources / 监控来源 → Add SSH source / 添加 SSH 来源**. Polling is read-only, about every two minutes. Do not change host trust or request a private key.
