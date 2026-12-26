#!/usr/bin/env python3
"""Read-only by default. One atomic commit, pinned to the reviewed plan.
Only this production collection is touched; past documents and children are never written.
"""
import argparse
import datetime as dt
import hashlib
import json
import re
import subprocess
import urllib.request
from zoneinfo import ZoneInfo

PROJECT = "the-village-d7af4"
ROOT = f"projects/{PROJECT}/databases/(default)/documents"
COLLECTION = "village_daily_questions"
ET = ZoneInfo("America/New_York")
UTC = dt.timezone.utc
MIGRATION = "mwf-v1"

def timestamp(s):
    return dt.datetime.fromisoformat(s.replace("Z", "+00:00"))

def utcstamp(t):
    return t.astimezone(UTC).isoformat(timespec="seconds").replace("+00:00", "Z")

def value(doc, key, kind="stringValue"):
    return doc.get("fields", {}).get(key, {}).get(kind)

def normalized(s):
    return " ".join(s.casefold().split())

def slots(now):
    day = now.astimezone(ET).date() + dt.timedelta(days=1)
    while True:
        if day.weekday() in (0, 2, 4):
            yield dt.datetime.combine(day, dt.time(), ET)
        day += dt.timedelta(days=1)

def plan(docs, now):
    known = {}
    published = []
    for doc in docs:
        doc_id = doc["name"].rsplit("/", 1)[-1]
        if doc_id in known or doc["name"] != f"{ROOT}/{COLLECTION}/{doc_id}":
            raise ValueError("Unexpected question document path")
        known[doc_id] = doc
        if value(doc, "status") != "published":
            continue
        raw = value(doc, "publishAt", "timestampValue")
        question = value(doc, "question")
        # Known legacy record: its document ID establishes the calendar date,
        # not an exact publication time. Use local midnight only for ordering;
        # never write this inferred timestamp back to the historical record.
        if raw is None and doc_id == "2026-11-18" and "publishAt" not in doc.get("fields", {}):
            raw = utcstamp(dt.datetime.combine(dt.date.fromisoformat(doc_id), dt.time(), ET))
        if not raw or not isinstance(question, str) or not question.strip() or not re.fullmatch(r"\d{4}-\d{2}-\d{2}", doc_id):
            raise ValueError("Published question missing required date or text; no changes")
        published.append((timestamp(raw), doc_id, doc))
    if not published:
        raise ValueError("No scheduled/published questions found; refusing to guess")
    published.sort(key=lambda item: (item[0], item[1]))
    old = [item for item in published if item[0] <= now]
    upcoming = [item for item in published if item[0] > now]
    if upcoming and upcoming[0][0] - now < dt.timedelta(minutes=30):
        raise ValueError("Next original question publishes within 30 minutes; retry after publication")
    if not old:
        raise ValueError("No published question to keep active during cutover")
    if any(value(item[2], "cadenceMigration") == MIGRATION for item in upcoming):
        raise ValueError("Cadence migration already present; refusing to reschedule again")
    current = old[-1]
    dates = slots(now)
    writes = []
    scheduled = []
    seen = {normalized(value(item[2], "question")) for item in upcoming}
    # Future question IDs and all their subcollections stay exactly where they are.
    for _, doc_id, doc in upcoming:
        slot = next(dates)
        fields = {
            "publishAt": {"timestampValue": utcstamp(slot)},
            "scheduledDate": {"stringValue": slot.date().isoformat()},
            "cadenceMigration": {"stringValue": MIGRATION},
        }
        writes.append({"update": {"name": doc["name"], "fields": fields},
                       "updateMask": {"fieldPaths": list(fields)},
                       "currentDocument": {"updateTime": doc["updateTime"]}})
        scheduled.append(slot.date().isoformat())
    reused = 0
    # Reuse older question text, never member content or old conversation documents.
    for _, old_id, doc in old[:-1]:
        prompt = value(doc, "question")
        key = normalized(prompt)
        if key in seen:
            continue
        seen.add(key)
        slot = next(dates)
        new_id = slot.date().isoformat()
        if new_id in known:
            raise ValueError("Rebank date collides with an existing document; stop")
        fields = {
            "question": {"stringValue": prompt},
            "category": {"stringValue": value(doc, "category") or "community"},
            "conversationPrompt": {"stringValue": value(doc, "conversationPrompt") or ""},
            "status": {"stringValue": "published"},
            "date": {"stringValue": new_id},
            "scheduledDate": {"stringValue": new_id},
            "publishAt": {"timestampValue": utcstamp(slot)},
            "cadenceMigration": {"stringValue": MIGRATION},
            "rebankedFrom": {"stringValue": old_id},
        }
        writes.append({"update": {"name": f"{ROOT}/{COLLECTION}/{new_id}", "fields": fields},
                       "currentDocument": {"exists": False}})
        scheduled.append(new_id)
        reused += 1
    if not writes or len(writes) > 450:
        raise ValueError("No changes or more than 450 writes; refusing unsafe batch")
    summary = {
        "current_question_id": current[1],
        "published_questions_preserved": len(old),
        "future_questions_rescheduled": len(upcoming),
        "old_prompts_rebanked_at_end": reused,
        "first_scheduled_dates": scheduled[:6],
        "last_scheduled_date": scheduled[-1],
        "writes": len(writes),
    }
    return writes, summary

def request(path, token, payload=None):
    data = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request("https://firestore.googleapis.com/v1/" + path,
                                 data=data, headers={"Authorization": "Bearer " + token,
                                 "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as res:
        return json.load(res)

def list_docs(token):
    from urllib.parse import urlencode
    docs = []
    cursor = None
    while True:
        query = {"pageSize": 300}
        if cursor:
            query["pageToken"] = cursor
        page = request(f"{ROOT}/{COLLECTION}?" + urlencode(query), token)
        docs.extend(page.get("documents", []))
        cursor = page.get("nextPageToken")
        if not cursor:
            return docs

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", metavar="REVIEWED_PLAN_SHA256")
    args = parser.parse_args()
    token = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()
    docs = list_docs(token)
    writes, summary = plan(docs, dt.datetime.now(UTC))
    digest = hashlib.sha256(json.dumps(writes, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
    print(json.dumps(summary, indent=2))
    print("PLAN_SHA256:", digest)
    if not args.apply:
        print("DRY RUN: no database changes.")
        return
    if args.apply != digest:
        raise SystemExit("STOP: plan changed; review new dry run first.")
    result = request(ROOT + ":commit", token, {"writes": writes})
    if len(result.get("writeResults", [])) != len(writes):
        raise SystemExit("Unexpected commit response; inspect before retrying.")
    print("PASS: Atomic question schedule updated; previous conversations unchanged.")

if __name__ == "__main__":
    main()
