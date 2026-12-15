"""List the summarizer's own models. Never replace the shared Codex cache."""
import contextlib
import fcntl
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time


@contextlib.contextmanager
def isolated_home(codex):
    with tempfile.TemporaryDirectory(prefix="owl-codex-") as temp:
        base = Path(temp)
        home, work = base / "home", base / "work"
        home.mkdir(mode=0o700)
        work.mkdir(mode=0o700)
        (home / "auth.json").symlink_to(codex / "auth.json")
        env = {k: v for k, v in os.environ.items() if k in (
            "HOME", "PATH", "LANG", "TMPDIR", "HTTPS_PROXY", "HTTP_PROXY",
            "ALL_PROXY", "NO_PROXY", "SSL_CERT_FILE")}
        env["CODEX_HOME"] = str(home)
        yield work, env


def _read(path):
    try:
        obj = json.loads(path.read_text())
        return obj if isinstance(obj, dict) else {}
    except (OSError, ValueError):
        return {}


def _listed(cache):
    rows = cache.get("models")
    models = {}
    for row in rows if isinstance(rows, list) else ():
        if not isinstance(row, dict) or row.get("visibility") != "list":
            continue
        name = row.get("slug")
        if not isinstance(name, str) or not name.strip():
            continue
        levels = row.get("supported_reasoning_levels")
        default = row.get("default_reasoning_level")
        models[name] = {
            "supported_reasoning_levels": [
                {"effort": level["effort"]} for level in (levels if isinstance(levels, list) else [])
                if isinstance(level, dict) and isinstance(level.get("effort"), str)
            ],
            "default_reasoning_level": default if isinstance(default, str) else None,
        }
    return models


def _refresh(cli, codex):
    with isolated_home(codex) as (work, env):
        # stdout can contain the built-in fallback list even after a failed refresh.
        # Only the account catalog newly written to this empty home is authoritative.
        subprocess.run([cli, "debug", "models"], cwd=work, env=env, check=True, timeout=15,
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return _listed(_read(Path(env["CODEX_HOME"]) / "models_cache.json"))


def _save(path, data):
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as tmp:
        try:
            json.dump(data, tmp)
            tmp.close()
            os.replace(tmp.name, path)
        finally:
            Path(tmp.name).unlink(missing_ok=True)


def available(cli, codex, store, force=False):
    def shared():
        return _listed(_read(codex / "models_cache.json"))

    try:
        # Recheck immediately when the client or signed-in account changes.
        identity = [[s.st_ino, s.st_mtime_ns] for s in (Path(cli).stat(), (codex / "auth.json").stat())]
    except OSError:
        if force:
            raise RuntimeError("请检查 Codex 客户端和登录状态") from None
        return shared()

    path = store / "codex-models.json"
    with (store / "models.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        cache = _read(path)
        if cache.get("identity") != identity:
            cache = {}
        previous = cache.get("models", {})
        if not isinstance(previous, dict) or not all(isinstance(v, dict) for v in previous.values()):
            previous = {}
        now = time.time()
        until = cache.get("nextCheck", 0)
        if not force and isinstance(until, (int, float)) and now < until <= now + 1800:
            return previous or shared()
        try:
            fresh = _refresh(cli, codex)
        except (OSError, subprocess.SubprocessError):
            fresh = {}
        models = fresh or previous
        # Panel polling should never cause a network request every four seconds.
        with contextlib.suppress(OSError):
            _save(path, dict(identity=identity, models=models, nextCheck=now + (1800 if fresh else 90)))
        if force and not fresh:
            raise RuntimeError("模型列表刷新失败，沿用本机缓存")
        return models or shared()
