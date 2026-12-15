"""Local accounting for completed owl summaries, never the source conversation."""
from datetime import datetime, timedelta
import json
from typing import NamedTuple


class Completion(NamedTuple):
    text: str
    model: str
    usage: dict


def _count(value):
    # Ignore missing or invalid measurements, including JSON booleans.
    if type(value) is int and 0 <= value <= 2**53 - 1:
        return value


def _object(value):
    return value if isinstance(value, dict) else {}


def completion(text, requested, reported, raw):
    model = reported.strip() if isinstance(reported, str) else ""
    if not model or len(model) > 256 or not model.isprintable():
        model = requested
    raw = _object(raw)
    inputs = _count(raw.get("input_tokens", raw.get("prompt_tokens")))
    outputs = _count(raw.get("output_tokens", raw.get("completion_tokens")))
    details = _object(raw.get("input_tokens_details", raw.get("prompt_tokens_details")))
    cached = _count(raw.get("cached_input_tokens", details.get("cached_tokens")))
    if cached is not None and inputs is not None and cached > inputs:
        cached = None
    total = _count(raw.get("total_tokens"))
    if total is None and inputs is not None and outputs is not None:
        # Cached input and reasoning output are subsets of their respective counts.
        total = inputs + outputs
    return Completion(text, model, dict(input=inputs, output=outputs, cached=cached, total=total))


def from_codex(text, requested, stream):
    # One ephemeral exec per summary. A terminal event can repeat on reconnect.
    model = usage = None
    stream.seek(0)
    for line in stream:
        try:
            event = _object(json.loads(line))
        except (ValueError, RecursionError):
            continue
        if event.get("type") in ("thread.started", "turn.started", "turn.completed"):
            model = event.get("model") or model
            if event["type"] == "turn.completed" and isinstance(event.get("usage"), dict):
                usage = event["usage"]
    return completion(text, requested, model, usage)


def setup(db):
    db.execute("""CREATE TABLE IF NOT EXISTS summary_usage (
        fingerprint TEXT PRIMARY KEY, generated REAL NOT NULL,
        provider TEXT NOT NULL, model TEXT NOT NULL, requested TEXT NOT NULL,
        input INTEGER, output INTEGER, cached INTEGER, total INTEGER, detail TEXT)""")
    if "detail" not in {r[1] for r in db.execute("PRAGMA table_info(summary_usage)")}:
        with db:
            db.execute("BEGIN IMMEDIATE")
            if "detail" not in {r[1] for r in db.execute("PRAGMA table_info(summary_usage)")}:
                db.execute("ALTER TABLE summary_usage ADD COLUMN detail TEXT")
    db.execute("CREATE INDEX IF NOT EXISTS summary_usage_date ON summary_usage(generated)")


def record(db, key, when, provider, requested, result, detail=None):
    # Same transaction as the draft. A retry of the local save has no model cost.
    db.execute("""INSERT OR IGNORE INTO summary_usage
        (fingerprint, generated, provider, model, requested, input, output, cached, total, detail)
        VALUES (:key,:when,:provider,:model,:requested,:input,:output,:cached,:total,:detail)""",
        dict(key=key, when=when, provider=provider, model=result.model, requested=requested,
             detail=detail, **result.usage))


def saved(db):
    # Match the displayed text even when a newer draft is still waiting to save.
    return {row["fingerprint"]: {k: row[k] for k in row.keys() if k != "fingerprint"}
            for row in db.execute("""
                SELECT u.fingerprint, u.provider, u.requested, u.model, u.input, u.output, u.cached, u.total, u.detail
                FROM chats c JOIN summary_usage u ON c.saved_fingerprint = u.fingerprint""")}


def report(db, now=None):
    day = (now or datetime.now()).replace(hour=0, minute=0, second=0, microsecond=0)
    query = """SELECT provider, model, COUNT(*) AS count, COUNT(*) - COUNT(total) AS missing,
        SUM(total) AS total,
        CASE WHEN COUNT(input) = COUNT(*) THEN SUM(input) END AS input,
        CASE WHEN COUNT(output) = COUNT(*) THEN SUM(output) END AS output,
        CASE WHEN COUNT(cached) = COUNT(*) THEN SUM(cached) END AS cached
        FROM summary_usage"""
    group = " GROUP BY provider,model ORDER BY total DESC,count DESC,model,provider"
    today = db.execute(query + " WHERE generated >= ? AND generated < ?" + group,
                       (day.timestamp(), (day + timedelta(days=1)).timestamp()))
    return dict(today=[dict(row) for row in today],
                all=[dict(row) for row in db.execute(query + group)])
