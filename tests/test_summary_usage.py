"""Offline integration tests. Run with /usr/bin/python3 -IB tests/test_summary_usage.py."""
from datetime import datetime, timedelta
import io
import json
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch
import uuid

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import codex_catalog
import custom_api
import sessions
import summary_usage as usage


ASTRA = "gpt-6.3-astra"
SOL = "gpt-6.2-sol"


class UsageTests(unittest.TestCase):
    @patch.dict("os.environ", {"PERCH_OWL_LANGUAGE": "en"})
    def test_english_summary_scope(self):
        marker = "one-original-reply"
        for detail in sessions.DETAIL_PROMPTS:
            prompt = sessions.summary_prompt(marker, detail)
            self.assertIn("English", prompt)
            self.assertIn("Do not use tools", prompt)
            self.assertIn("credentials", prompt)
            self.assertTrue(prompt.endswith("\n\n" + marker))
            self.assertEqual(prompt.count(marker), 1)
        self.assertIn("## Highlights", sessions.summary_prompt(marker, "memory"))

    @patch.dict("os.environ", {"PERCH_OWL_LANGUAGE": "zh-Hans"})
    def test_detail_changes_instructions_only(self):
        marker = "synthetic-only-reply"
        prompts = {key: sessions.summary_prompt(marker, key) for key in sessions.DETAIL_PROMPTS}
        self.assertEqual(len(set(prompts.values())), 3)
        self.assertEqual(sessions.summary_prompt(marker), prompts["standard"])
        self.assertIn("## 要点", prompts["memory"])
        self.assertIn("决定与依据", prompts["memory"])
        self.assertIn("验证", prompts["memory"])
        for prompt in prompts.values():
            self.assertTrue(prompt.endswith("\n\n" + marker))
            self.assertEqual(prompt.count(marker), 1)
            self.assertIn("不要使用工具", prompt)

    def test_codex_only_counts_completed_turn_once(self):
        event = json.dumps(dict(type="turn.completed", usage=dict(
            input_tokens=6969, cached_input_tokens=6016, output_tokens=12, reasoning_output_tokens=3)))
        wire = 'noise\n{"type":"turn.started","model":"gpt-6.3-astra"}\n' + event + "\n" + event
        result = usage.from_codex("summary", "alias", io.BytesIO(wire.encode()))
        self.assertEqual(result.model, ASTRA)
        self.assertEqual(result.usage, dict(input=6969, output=12, cached=6016, total=6981))

    def test_custom_api_uses_reported_model_and_total(self):
        reply = dict(model="model-v2", choices=[{"message": {"content": "summary"}}],
                     usage=dict(prompt_tokens=20, completion_tokens=4,
                                prompt_tokens_details={"cached_tokens": 9}, total_tokens=25))
        with patch.object(custom_api, "request", return_value=reply):
            result = custom_api.complete({}, "alias", "sample")
        self.assertEqual(result.model, "model-v2")
        self.assertEqual(result.usage, dict(input=20, output=4, cached=9, total=25))

    def test_missing_is_not_zero(self):
        for payload in [None, [], {}, {"input_tokens": -1, "total_tokens": True},
                        {"total_tokens": 10**100}, {"prompt_tokens": "0"}]:
            result = usage.completion("ok", SOL, None, payload)
            self.assertEqual(result.model, SOL)
            self.assertEqual(result.usage, dict(input=None, output=None, cached=None, total=None))
        self.assertEqual(usage.completion("ok", SOL, None, {"total_tokens": 0}).usage["total"], 0)
        self.assertIsNone(usage.from_codex("ok", SOL, io.BytesIO()).usage["total"])

    def test_by_local_day_exact_model_and_provider(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.row_factory = sqlite3.Row
        usage.setup(db)
        day = datetime(2026, 12, 12)
        for i, (model, provider, offset, total) in enumerate([
                (ASTRA, "codex", -1, 23), (ASTRA, "codex", 0, 7),
                (ASTRA, "api", 15, 49), ("gpt-6.2-astra", "codex", 22, 60),
                (SOL, "codex", 30, None), (ASTRA, "codex", 45, None)]):
            result = usage.completion("private summary", model, None, {"total_tokens":total})
            usage.record(db, str(i), (day+timedelta(seconds=offset)).timestamp(), provider, model, result)
        report = usage.report(db, day)
        today = {(r["model"], r["provider"]): r for r in report["today"]}
        self.assertEqual(len(today), 4)
        self.assertEqual(today[ASTRA, "codex"]["total"], 7)
        self.assertEqual(today[ASTRA, "codex"]["missing"], 1)
        self.assertEqual(today[ASTRA, "api"]["total"], 49)
        self.assertIsNone(today[SOL, "codex"]["total"])
        self.assertEqual(sum(r["total"] or 0 for r in report["all"]), 139)
        self.assertNotIn("private summary", json.dumps(report))
        self.assertNotIn("private summary", " ".join(db.iterdump()))


class LocalFixture(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        base = Path(temp.name)
        self.cli, self.codex, self.store = base/"codex-cli", base/"codex", base/"store"
        self.cli.touch()
        self.codex.mkdir()
        self.store.mkdir()
        swap = patch.multiple(sessions, CLI=str(self.cli), CODEX=self.codex, STORE=self.store)
        swap.start()
        self.addCleanup(swap.stop)
        self.shared = self.codex / "models_cache.json"
        self.shared.write_text(json.dumps({"models": [{"slug": SOL, "visibility": "list"}]}))

    def test_separate_catalog_replaces_stale_shared_view(self):
        (self.codex/"auth.json").write_text("mock")
        def fetch(args, **params):
            self.assertEqual(args[1:], ["debug", "models"])
            home = Path(params["env"]["CODEX_HOME"])
            self.assertNotEqual(home, self.codex)
            self.assertTrue((home/"auth.json").is_symlink())
            self.assertNotIn("OPENAI_API_KEY", params["env"])
            (home/"models_cache.json").write_text(json.dumps({"models": [
                dict(slug=ASTRA, visibility="list", extra="do not retain",
                     supported_reasoning_levels=[{"effort": "low"}]),
                dict(slug="internal", visibility="hide")
            ]}))
        with patch.object(codex_catalog.subprocess, "run", side_effect=fetch) as fetcher:
            self.assertEqual(list(sessions.available_models()), [ASTRA])
            db = sessions.connect()
            self.addCleanup(db.close)
            sessions.choose_model(db, "default", ASTRA)
            self.assertIn(ASTRA, sessions.available_models())
            self.assertEqual(fetcher.call_count, 1)
            self.assertNotIn("do not retain", (self.store/"codex-models.json").read_text())
            self.assertNotIn(ASTRA, self.shared.read_text())
        with patch.object(codex_catalog.subprocess, "run", side_effect=subprocess.TimeoutExpired("mock", 1)) as failed:
            with self.assertRaises(RuntimeError):
                sessions.available_models(force=True)
            self.assertIn(ASTRA, sessions.available_models())
            self.assertEqual(failed.call_count, 1)
            (self.codex/"auth.json").write_text("different login")
            self.assertEqual(list(sessions.available_models()), [SOL])
            self.assertEqual(failed.call_count, 2)

    def test_migration_does_not_invent_old_usage(self):
        with sqlite3.connect(self.store/"sessions.sqlite") as old:
            old.executescript("""CREATE TABLE chats (id TEXT PRIMARY KEY, saved TEXT);
                INSERT INTO chats VALUES('legacy','previous text');
                CREATE TABLE summary_usage (fingerprint TEXT PRIMARY KEY, generated REAL, provider TEXT,
                    model TEXT, requested TEXT, input INTEGER, output INTEGER, cached INTEGER, total INTEGER);""")
        old.close()
        for _ in range(2):
            db = sessions.connect()
            row = db.execute("SELECT * FROM chats").fetchone()
            self.assertEqual(row["saved"], "previous text")
            self.assertIsNone(row["saved_fingerprint"])
            self.assertEqual(usage.saved(db), {})
            self.assertEqual(usage.report(db), {"today": [], "all": []})
            self.assertIn("detail", [r[1] for r in db.execute("PRAGMA table_info(summary_usage)")])
            db.close()

    def test_detail_inheritance_persists_without_touching_models_or_switches(self):
        index = sqlite3.connect(self.codex/"state_5.sqlite")
        index.executescript("""CREATE TABLE projects(id TEXT); INSERT INTO projects VALUES ('project');
            CREATE TABLE threads(id TEXT); INSERT INTO threads VALUES ('demo');""")
        index.close()
        db = sessions.connect()
        self.addCleanup(db.close)
        def selected():
            return sessions.effective_choice(sessions.detail_preferences(db), "demo", "project", "standard")
        self.assertEqual(selected(), "standard")
        sessions.choose_detail(db,"default","memory")
        self.assertEqual(selected(), "memory")
        sessions.choose_detail(db,"project:project","brief")
        self.assertEqual(selected(), "brief")
        sessions.choose_detail(db,"chat:demo","standard")
        self.assertEqual(selected(), "standard")
        with self.assertRaises(ValueError):
            sessions.choose_detail(db,"chat:demo","unknown")
        sessions.choose_detail(db,"chat:demo","")
        self.assertEqual(selected(), "brief")
        sessions.choose_detail(db,"project:project","")
        self.assertEqual(selected(), "memory")
        another = sessions.connect()
        self.addCleanup(another.close)
        self.assertEqual(sessions.detail_preferences(another), {"default":"memory"})
        self.assertEqual(sessions.model_preferences(another), {})
        self.assertEqual(another.execute("SELECT COUNT(*) FROM chats").fetchone()[0], 0)

    def test_saving_retry_keeps_previous_badge_and_does_not_regenerate(self):
        db = sessions.connect()
        self.addCleanup(db.close)
        sid = str(uuid.uuid4())
        path = self.codex/"sessions"/("rollout-2026-12-12T19-12-30-"+sid+".jsonl")
        path.parent.mkdir()
        path.touch()
        index = sqlite3.connect(self.codex/"state_5.sqlite")
        self.addCleanup(index.close)
        index.executescript("""CREATE TABLE projects(id TEXT,name TEXT,position INTEGER);
            CREATE TABLE threads(id TEXT,name TEXT,title TEXT,cwd TEXT,project_id TEXT,
                archived INTEGER,source TEXT,has_user_event INTEGER,updated_at INTEGER,rollout_path TEXT);""")
        index.execute("INSERT INTO threads VALUES(?, 'Demo', '', '/tmp', NULL, 0,'desktop',1,0,?)", (sid,str(path)))
        index.commit()
        sessions.toggle(db,sid,True)
        self.shared.write_text(json.dumps({"models": [dict(slug=m,visibility="list") for m in (ASTRA,SOL)]}))
        def reply():
            with path.open("a") as log:
                print(json.dumps(dict(type="event_msg",payload=dict(type="task_complete",
                    started_at=time.time()+3, last_agent_message="sample"))),file=log)
        first = usage.completion("A",SOL,None,{"total_tokens":10})
        second = usage.completion("B",ASTRA,None,{"total_tokens":20})
        with patch.object(sessions,"generate",side_effect=[first,second]) as generate, \
             patch.object(sessions,"store_note",side_effect=[None,OSError("retry"),None]):
            reply()
            sessions.cycle(db,0,None)
            sessions.choose_model(db,"default",ASTRA)
            sessions.choose_detail(db,"default","memory")
            reply()
            sessions.cycle(db,0,None)
            current, = sessions.listing(db)
            self.assertTrue(current["retryPending"])
            self.assertEqual((current["saved"],current["usage"]["model"]),("A",SOL))
            self.assertEqual(current["usage"]["detail"], "standard")
            self.assertEqual(sum(m["total"] for m in usage.report(db)["all"]),30)
            db.execute("UPDATE chats SET retry=0")
            db.commit()
            sessions.choose_model(db,"default",SOL)
            sessions.choose_detail(db,"default","brief")
            sessions.cycle(db,0,None)
            current, = sessions.listing(db)
            self.assertEqual((current["saved"],current["usage"]["model"]),("B",ASTRA))
            self.assertEqual(current["usage"]["total"],20)
            self.assertEqual(current["usage"]["detail"],"memory")
            self.assertEqual(sum(m["count"] for m in usage.report(db)["all"]),2)
            self.assertEqual(generate.call_count,2)
            self.assertEqual([c.args[4] for c in generate.call_args_list],[SOL,ASTRA])
            self.assertEqual([c.args[6] for c in generate.call_args_list],["standard","memory"])
        row = db.execute("SELECT * FROM chats").fetchone()
        sessions.toggle(db,sid,False)
        self.assertFalse(sessions.save_draft(db,row,456,second,"codex",ASTRA))
        self.assertEqual(sum(m["count"] for m in usage.report(db)["all"]),2)


if __name__ == "__main__":
    unittest.main()
