"""Isolated status reader tests. Never connect to an SSH host."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import projects


class Projects(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name) / "status.json"
        self.status = dict(project="Demo", title="Test", state="running", completed=1, total=3)
        self.path.write_text(json.dumps(self.status))

    def read(self):
        return projects.row(str(self.path))

    def test_running_and_stale(self):
        row = self.read()
        self.assertEqual((row["kind"], row["done"], row["total"]), ("running", 1, 3))
        old = time.time() - 1801
        os.utime(self.path, (old, old))
        self.assertEqual(self.read()["kind"], "stale")
        self.assertEqual(row["id"], self.read()["id"])

    def test_malformed(self):
        for data in [None, [], {}, dict(total=True), dict(total=0), dict(completed=-1),
                     dict(completed=4), dict(state="done"), dict(state="bogus")]:
            if isinstance(data, dict) and data:
                data = dict(self.status, **data)
            self.path.write_text(json.dumps(data))
            self.assertEqual(self.read()["kind"], "unknown")
        self.path.write_bytes(b"{" * (projects.LIMIT + 1))
        self.assertEqual(self.read()["kind"], "unknown")

    def test_symlink_and_missing(self):
        link = self.path.with_name("other.json")
        self.assertEqual(projects.row(str(link))["kind"], "unknown")
        link.symlink_to(self.path)
        self.assertEqual(projects.row(str(link))["kind"], "unknown")

    def test_completed_alias(self):
        self.path.write_text(json.dumps(dict(status="completed", done=2, jobs=2)))
        self.assertEqual(self.read()["kind"], "done")

    def test_reject_bad_destinations(self):
        with patch.object(subprocess, "run") as run:
            for host, path in [("-V", "/a.json"), ("host", "relative.json"),
                               ("host", "/a b.json"), ("host", "/a/../b.json"),
                               ("host", "/a;id.json"), ("u@h", "/a.json")]:
                self.assertEqual(projects.row(path, host)["kind"], "unknown")
            run.assert_not_called()

    def test_remote_protocol(self):
        run_local = subprocess.run
        def stub(command, **options):
            self.assertEqual(command[0], "/usr/bin/ssh")
            self.assertEqual(command[-2:], ["demo", "python3 -IB - /status.json"])
            for opt in ("StrictHostKeyChecking=yes", "BatchMode=yes", "ForwardAgent=no"):
                self.assertIn(opt, command)
            return run_local([sys.executable, "-IB", "-", str(self.path)], **options)
        with patch.object(subprocess, "run", side_effect=stub):
            row = projects.row("/status.json", "demo")
            self.assertEqual((row["kind"], row["project"], row["sources"]), ("running", "Demo", []))
        with patch.object(subprocess, "run", side_effect=subprocess.TimeoutExpired("test", 25)):
            self.assertEqual(projects.row("/status.json", "demo")["kind"], "unknown")
