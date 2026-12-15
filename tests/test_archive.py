"""Archive handling with isolated files and no network or real Codex credentials."""
import json
from pathlib import Path
import sqlite3
import sys
import tempfile
import time
import unittest
from unittest.mock import patch
import uuid

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import sessions as worker
import summary_usage


class ArchiveTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name)
        self.codex = base / "codex"
        for directory in ["sessions", "archived_sessions"]:
            (self.codex / directory).mkdir(parents=True)
        override = patch.multiple(worker, STORE=base/"store", CODEX=self.codex, CLI=str(base/"no-cli"))
        override.start()
        self.addCleanup(override.stop)
        self.index = sqlite3.connect(self.codex / "state_5.sqlite")
        self.index.row_factory = sqlite3.Row
        self.addCleanup(self.index.close)
        self.index.executescript("""
            CREATE TABLE projects(id TEXT,name TEXT,position INTEGER);
            CREATE TABLE threads(id TEXT PRIMARY KEY,name TEXT,title TEXT,cwd TEXT,project_id TEXT,
              archived INTEGER,source TEXT,has_user_event INTEGER,updated_at INTEGER,rollout_path TEXT);
        """)
        self.db = worker.connect()
        self.addCleanup(self.db.close)
        self.sid, self.file = self.new_chat()
        generate = patch.object(worker, "generate", return_value=summary_usage.completion(
            "result", worker.DEFAULT_MODEL, None, {"total_tokens": 12}))
        store = patch.object(worker, "store_note")
        self.generate, self.store = generate.start(), store.start()
        self.addCleanup(generate.stop)
        self.addCleanup(store.stop)

    def new_chat(self):
        sid = str(uuid.uuid4())
        path = self.codex/"sessions"/f"rollout-2026-12-15T13-59-02-{sid}_{uuid.uuid4()}.jsonl"
        path.write_text("before opt-in\n")
        self.index.execute("INSERT INTO threads VALUES(?, 'demo', '', '/tmp', NULL, 0, 'desktop', 1, 0, ?)",
                           (sid, str(path)))
        self.index.commit()
        worker.toggle(self.db, sid, True)
        return sid, path

    def archive(self, flag=True):
        folder = "archived_sessions" if flag else "sessions"
        self.file = self.file.rename(self.codex/folder/self.file.name)
        self.index.execute("UPDATE threads SET archived=?,rollout_path=? WHERE id=?",
                           (flag, str(self.file), self.sid))
        self.index.commit()

    def row(self):
        return self.db.execute("SELECT * FROM chats WHERE id=?", (self.sid,)).fetchone()

    @staticmethod
    def append(path):
        with path.open("a") as log:
            print(json.dumps(dict(type="event_msg", payload=dict(type="task_complete",
                  last_agent_message="test reply", started_at=time.time()+5))), file=log)

    def test_archive_clears_old_retry_and_restores_once(self):
        worker.update(self.db, self.row(), dict(phase="读取会话失败",retry=time.time()+90,saved="earlier"))
        before = self.row()
        self.archive()
        for item in [worker.listing(self.db)[0], worker.status_rows(self.db)[0]]:
            self.assertTrue(item["archived"] and item["on"])
            self.assertFalse(item["retryPending"] or item["phase"])
            self.assertEqual(item["saved"], "earlier")
        self.assertEqual(worker.retry_pending(self.db), 0)
        with patch.object(worker, "source", side_effect=AssertionError("read archive")), \
             patch.object(worker, "available_models", side_effect=AssertionError("loaded models")):
            worker.cycle(self.db, 0, None)
            worker.cycle(self.db, 0, None)
        self.assertEqual((self.row()["phase"], self.row()["retry"]), ("", 0))
        for key in ("enabled","generation","start","log_name","pos","saved"):
            self.assertEqual(self.row()[key], before[key])
        self.archive(False)
        worker.cycle(self.db, 0, None)
        self.generate.assert_not_called()
        self.assertFalse(worker.status_rows(self.db)[0]["archived"])
        self.append(self.file)
        worker.cycle(self.db, 0, None)
        worker.cycle(self.db, 0, None)
        self.generate.assert_called_once()
        self.store.assert_called_once()
        self.assertEqual(self.row()["saved"], "result")
        self.assertEqual(self.row()["pos"], self.file.stat().st_size)

    def test_manual_off_is_respected_and_other_chat_keeps_running(self):
        other, live_file = self.new_chat()
        self.archive()
        self.append(live_file)
        worker.cycle(self.db, 0, None)
        self.assertEqual(self.generate.call_args.args[1]["id"], other)
        worker.toggle(self.db, self.sid, False)
        with self.assertRaises(worker.ArchivedChat):
            worker.toggle(self.db, self.sid, True)
        self.archive(False)
        self.append(self.file)
        worker.cycle(self.db, 0, None)
        self.assertFalse(self.row()["enabled"])
        self.generate.assert_called_once()

    def test_archive_during_generation_defers_save_without_second_charge(self):
        self.append(self.file)
        def finish(*args):
            self.archive()
            return summary_usage.completion("draft", worker.DEFAULT_MODEL, None, {"total_tokens": 9})
        self.generate.side_effect = finish
        worker.cycle(self.db, 0, None)
        worker.cycle(self.db, 0, None)
        self.store.assert_not_called()
        self.assertEqual((self.row()["draft"],self.row()["phase"]), ("draft",""))
        self.archive(False)
        worker.cycle(self.db, 0, None)
        self.generate.assert_called_once()
        self.store.assert_called_once()
        self.assertEqual(self.row()["saved"], "draft")
        self.assertEqual(summary_usage.report(self.db)["all"][0]["total"], 9)

    def test_archive_during_catalog_refresh_stops_dispatch(self):
        self.append(self.file)
        def refresh():
            self.archive()
            return {worker.DEFAULT_MODEL: {}}
        with patch.object(worker, "available_models", side_effect=refresh):
            worker.cycle(self.db, 0, None)
        self.generate.assert_not_called()
        self.assertEqual(self.row()["phase"], "")

    def test_archive_transitions_and_untrusted_path(self):
        self.index.execute("UPDATE threads SET archived=1")
        with self.assertRaises(worker.ArchivedChat):
            worker.source(self.index,self.sid)
        self.archive()
        self.index.execute("UPDATE threads SET archived=0")
        with self.assertRaises(worker.ArchivedChat):
            worker.source(self.index,self.sid)
        self.index.execute("UPDATE threads SET rollout_path=?", (str(self.codex.parent/self.file.name),))
        self.index.commit()
        worker.cycle(self.db, 0, None)
        self.assertTrue(worker.status_rows(self.db)[0]["retryPending"])
        self.assertEqual(worker.retry_pending(self.db), 1)
        self.generate.assert_not_called()


if __name__ == "__main__":
    unittest.main()
