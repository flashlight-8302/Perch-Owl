"""Read only user-selected JSON status files. Never interpret their contents as commands."""
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import time

LIMIT = 65536
STATES = {"running", "waiting", "pending", "stopped", "error", "done", "snapshot", "preview", "partial"}
ALIASES = {"failed": "error", "completed": "done", "paused": "stopped", "queued": "waiting"}


def read_file(path):
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as f:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_size > LIMIT:
            raise ValueError()
        return info.st_mtime, f.read(LIMIT + 1)


def valid_target(host, path):
    return (re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,127}", host)
            and re.fullmatch(r"/[A-Za-z0-9_./-]{1,1000}\.json", path)
            and ".." not in Path(path).parts)


def ssh_read(host, path):
    if not valid_target(host, path):
        raise ValueError()
    command = ["/usr/bin/ssh", "-T"]
    for option in ("BatchMode=yes", "ConnectTimeout=10", "StrictHostKeyChecking=yes",
                   "UpdateHostKeys=no", "ClearAllForwardings=yes", "ForwardAgent=no",
                   "ForwardX11=no", "ControlMaster=no", "ControlPath=none", "PermitLocalCommand=no"):
        command.extend(["-o", option])
    # Use a fixed program, with no interpolation of file contents or shell syntax.
    command.extend([host, "python3 -IB - " + path])
    probe = b"""import os, stat, sys
fd = os.open(sys.argv[1], os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
with os.fdopen(fd, 'rb') as f:
    s = os.fstat(fd)
    if not stat.S_ISREG(s.st_mode) or s.st_size > 65536:
        sys.exit(1)
    sys.stdout.buffer.write(str(s.st_mtime).encode() + b'\\n' + f.read(65537))
"""
    result = subprocess.run(command, input=probe, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                            check=True, timeout=25)
    stamp, data = result.stdout.split(b"\n", 1)
    return float(stamp), data


def label(value, fallback):
    if isinstance(value, str) and value.strip():
        return " ".join(value.split())[:80]
    return fallback[:80]


def counter(obj, names):
    for key in names:
        if key in obj:
            value = obj[key]
            if type(value) is not int or not 0 <= value <= 2**53 - 1:
                raise ValueError()
            return value
    raise ValueError()


def row(path, host=""):
    file = Path(path)
    remote = bool(host)
    item = dict(id=hashlib.sha256((host+"\0"+path).encode()).hexdigest(), unit="项",
                project=host or file.parent.name or "本机", title=file.stem[:80], folder=str(file.parent),
                sources=[] if remote else [path], details=["SSH · " + host if remote else "本机 JSON"])
    try:
        stamp, data = ssh_read(host, path) if remote else read_file(path)
        if len(data) > LIMIT or not 0 <= stamp <= 253402300799:
            raise ValueError()
        obj = json.loads(data.decode("utf-8"))
        if not isinstance(obj, dict):
            raise ValueError()
        done = counter(obj, ("completed", "completed_runs", "done", "valid"))
        total = counter(obj, ("total", "queued_runs", "jobs"))
        state = obj.get("state", obj.get("status"))
        if not isinstance(state, str) or not total or done > total:
            raise ValueError()
        state = state.lower()
        state = ALIASES.get(state, state)
        if state not in STATES or (state == "done" and done != total):
            raise ValueError()
        item.update(updated=stamp, project=label(obj.get("project"), item["project"]),
                    title=label(obj.get("title"), item["title"]), done=done, total=total)
        if state == "running" and time.time() - stamp > 1800:
            state = "stale"
        note = {"stale": "超过 30 分钟未更新", "error": "任务报告异常",
                "waiting": "任务正在等待", "preview": "预演数据"}.get(state, f"已记录 {done / total:.1%}")
        item.update(kind=state, note=note, action="请核对任务日志。" if state in ("stale", "error")
                    else "进度来自状态文件。")
    except (ValueError, OSError, RecursionError, subprocess.SubprocessError):
        item.update(kind="unknown", note="无法读取有效进度",
                    action="请检查 SSH 连接和远程 JSON。" if remote else "请核对文件权限和 JSON 格式。")
    return item


if __name__ == "__main__":
    args = sys.argv[1:]
    if args[:1] == ["--ssh"]:
        if len(args) != 3 or not args[1]:
            sys.exit(2)
        rows = [row(args[2], args[1])]
    else:
        rows = [row(path) for path in dict.fromkeys(args) if os.path.isabs(path)]
    print(json.dumps(dict(checked=time.time(), rows=rows)))
