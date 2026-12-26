#!/usr/bin/env python3
"""Read-only production deletion preflight. Outputs collection shapes/counts, never document IDs or fields."""
import collections
import json
import subprocess
import sys
import urllib.request
import urllib.parse
import urllib.error

PROJECT = "the-village-d7af4"
ROOT = f"projects/{PROJECT}/databases/(default)/documents"
BASE = "https://firestore.googleapis.com/v1/"
# Collections with possible user-owned or shared nested records. Other root
# collections are still listed for review, but are not traversed.
NESTED = {
    "users", "check_ins", "private_journals", "weekly_plans", "notifications",
    "circle_requests", "circles", "private_conversations", "conversations",
    "community_members", "resource_votes", "village_daily_questions",
    "village_census_questions", "member_communities", "village_posts",
}
MAX_DOCS = 500
MAX_DEPTH = 5
MAX_ROOT_DOCS = 100

def inventory(api):
    counts = collections.Counter()
    missing = collections.Counter()
    gaps = set()
    total = 0

    def ids(parent):
        page = ""
        while True:
            body = {"pageSize": 100}
            if page:
                body["pageToken"] = page
            result = api(parent + ":listCollectionIds", body=body)
            yield from result.get("collectionIds", [])
            page = result.get("nextPageToken", "")
            if not page:
                break

    def walk(parent, collection, shape, depth, budget):
        nonlocal total
        counts.setdefault(shape, 0)
        page = ""
        while True:
            remaining = min(MAX_DOCS - total, MAX_ROOT_DOCS - budget[0])
            if remaining <= 0:
                gaps.add(shape + " (document scan limit)")
                return
            params = {"pageSize": min(remaining, 50), "showMissing": "true",
                      "mask.fieldPaths": "deletionPreflightUnusedField"}
            if page:
                params["pageToken"] = page
            result = api(parent + "/" + urllib.parse.quote(collection, safe=""), params=params)
            for doc in result.get("documents", []):
                if total >= MAX_DOCS or budget[0] >= MAX_ROOT_DOCS:
                    gaps.add(shape + " (document scan limit)")
                    return
                name = doc["name"]
                if not name.startswith(parent + "/" + collection + "/"):
                    raise RuntimeError("Unexpected document path")
                total += 1
                budget[0] += 1
                counts[shape] += 1
                if "createTime" not in doc:
                    missing[shape] += 1
                children = sorted(set(ids(name)))
                for child in children:
                    next_shape = shape + "/{id}/" + child
                    if depth >= MAX_DEPTH:
                        gaps.add(next_shape + " (depth limit)")
                    else:
                        walk(name, child, next_shape, depth + 1, budget)
            page = result.get("nextPageToken", "")
            if not page:
                break

    roots = sorted(set(ids(ROOT)))
    print("Production project:", PROJECT, flush=True)
    print("Root collections:", ", ".join(roots) or "(none)", flush=True)
    for root in roots:
        if root in NESTED:
            print("Scanning collection structure:", root, flush=True)
            walk(ROOT, root, root, 1, [0])
    print("Scanned document paths:", total)
    for shape, count in sorted(counts.items()):
        print(f"{shape}: {count} paths; {missing[shape]} missing-parent paths")
    print("Untraversed root collections:", ", ".join(sorted(set(roots) - NESTED)) or "(none)")
    print("Scan limits reached:", "; ".join(sorted(gaps)) or "none")
    for name in ["account_deletion_requests", "account_deletion_locks"]:
        result = api(ROOT + "/" + name, params={"pageSize": 1, "showMissing": "true",
                     "mask.fieldPaths": "deletionPreflightUnusedField"})
        print(name + ": " + ("PRESENT - review required" if result.get("documents") or result.get("nextPageToken") else "none found"))
    print("DONE: Metadata-only preflight; no production writes. Not an exhaustive deletion verification.")

def main():
    if sys.argv[1:] != [PROJECT]:
        raise SystemExit("STOP: explicitly pass the production project ID")
    token = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()
    def api(path, body=None, params=None):
        url = BASE + urllib.parse.quote(path, safe="/:()")
        if params:
            url += "?" + urllib.parse.urlencode(params)
        req = urllib.request.Request(url,
            data=json.dumps(body).encode() if body is not None else None,
            headers={"Authorization": "Bearer " + token, "Content-Type": "application/json",
                     "x-goog-user-project": PROJECT},
            method="POST" if body is not None else "GET")
        with urllib.request.urlopen(req, timeout=30) as response:
            return json.load(response)
    try:
        inventory(api)
    except urllib.error.HTTPError as exc:
        raise SystemExit(f"STOP: Firestore metadata request returned HTTP {exc.code}; no writes made") from None
    except Exception as exc:
        raise SystemExit(f"STOP: {type(exc).__name__}; no writes made") from None

if __name__ == "__main__":
    main()
