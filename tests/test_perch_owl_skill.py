"""Exercise the shipped Mac scripts using disposable homes and no network."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parents[1] / "skills" / "perch-owl" / "scripts"

# Override only external effects. The real macOS plutil parses the canned worker
# responses, including their HTTP status suffix. Never invoke a real installer.
HARNESS = r"""
curl() {
    local url="${!#}"
    case "$url" in
        http://127.0.0.1:*/api/health) ;;
        http://127.0.0.1:*/api/sync/status) printf '{"configured":%s}200' "$SYNC"; return ;;
        http://127.0.0.1:*/api/backup/status) printf '{"configured":false}200'; return ;;
        *) return 77 ;;
    esac
    if [[ -f "$HOME/started" ]]; then MODE=running; fi
    case "$MODE" in
        offline) return 7 ;;
        timeout) return 28 ;;
        other) printf '{"status":"ok","version":"1.0.0"}200' ;;
        redirect) printf '302' ;;
        running|starting)
            [[ -z "$PORT" || "$url" == "http://127.0.0.1:$PORT/api/health" ]] || return 77
            local ready=true
            if [[ "$MODE" == starting ]]; then ready=false; fi
            printf '{"status":"ok","version":"17.11.0","initialized":%s,"mcpReady":true,"secret":"PRIVATE"}200' "$ready"
            ;;
        *) return 77 ;;
    esac
}
node() { return 0; }
npx() {
    echo "$*" >> "$HOME/installer-log"
    if [[ "$FAIL" == 1 ]]; then return 18; fi
    touch "$HOME/started"
}
sleep() { :; }
source "$SCRIPT" "$1"
"""


@unittest.skipUnless(sys.platform == "darwin", "macOS plutil and Bash")
class SetupTests(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory(prefix="owl skill ")
        self.addCleanup(d.cleanup)
        self.home = Path(d.name)
        self.log = self.home / "installer-log"
        script = (SCRIPTS / "claude-mem.sh").read_text()
        # Ignore the test machine's global launchers. No real npm on the test PATH.
        script = script.replace("/opt/homebrew/bin/claude-mem", '"$HOME/opt/claude-mem"')
        script = script.replace("/usr/local/bin/claude-mem", '"$HOME/global/claude-mem"')
        self.script = self.home / "memory.sh"
        self.script.write_text(script)

    def invoke(self, mode="offline", action="--install", code=0, **overrides):
        env = dict(HOME=str(self.home), PATH="/usr/bin:/bin", SCRIPT=str(self.script),
                   SYNC="false", MODE=mode, PORT="", FAIL="0")
        env.update(overrides)
        r = subprocess.run(["/bin/bash", "-c", HARNESS, "test", action],
                           text=True, capture_output=True, env=env, timeout=10)
        self.assertEqual(r.returncode, code, r.stdout + r.stderr)
        self.assertNotIn("PRIVATE", r.stdout + r.stderr)
        return r.stdout

    def test_missing_then_installed_only_once(self):
        self.assertIn("not detected", self.invoke(action="--check"))
        self.assertFalse(self.log.exists())
        self.assertIn("running", self.invoke())
        self.assertIn("running", self.invoke())
        args = self.log.read_text().splitlines()
        self.assertEqual(len(args), 1)
        self.assertIn("claude-mem@17.11.0 install --runtime worker --setup browser", args[0])
        self.assertNotIn("--provider", args[0])
        self.assertNotIn("--ide", args[0])

    def test_running_custom_port_and_sync(self):
        path = self.home / ".claude-mem/settings.json"
        path.parent.mkdir()
        path.write_text(json.dumps(dict(CLAUDE_MEM_WORKER_PORT="38962", secret="PRIVATE")))
        self.assertIn("pauses memory writes", self.invoke("running", PORT="38962", SYNC="true"))
        self.assertFalse(self.log.exists())

    def test_installed_worker_down(self):
        for f in [".local/bin/claude-mem",
                  ".claude/plugins/cache/thedotmack/claude-mem/17.1/scripts/worker-service.cjs",
                  ".codex/plugins/cache/claude-mem-local/claude-mem/17.9/scripts/worker-service.cjs"]:
            path = self.home / f
            path.parent.mkdir(parents=True)
            path.touch()
            self.assertIn("installed or launcher present", self.invoke(code=2))
            path.unlink()
        self.assertFalse(self.log.exists())

    def test_ambiguous_states_never_install(self):
        for mode in ("timeout", "other", "redirect", "starting"):
            self.invoke(mode, code=2)
        self.invoke(code=2, CLAUDE_MEM_DATA_DIR=str(self.home / "custom"))
        db = self.home / ".claude-mem/claude-mem.db"
        db.parent.mkdir()
        db.write_text("PRIVATE")
        self.assertIn("existing data", self.invoke(code=2))
        self.assertEqual(db.read_text(), "PRIVATE")
        self.assertFalse(self.log.exists())

    def test_no_retry_and_no_concurrent_install(self):
        lock = self.home / ".perch-owl-claude-mem-install.lock"
        lock.mkdir()
        self.invoke(code=1)
        self.assertFalse(self.log.exists())
        lock.rmdir()
        self.invoke(code=18, FAIL="1")
        self.assertEqual(len(self.log.read_text().splitlines()), 1)
        self.assertFalse(lock.exists())


if __name__ == "__main__":
    unittest.main()
