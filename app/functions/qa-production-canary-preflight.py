"""Read-only production canary preflight. No production writes."""
import json
import subprocess
import sys
import urllib.request

PROJECT = "the-village-d7af4"
BASELINE = "f2a966507a65d150ebf3f7edfc607b3735986d10"
CANDIDATE = "825629dff2010aa22e67c2f828d973d5fdcd21fa"
if len(sys.argv) != 2 or sys.argv[1] != PROJECT:
    raise SystemExit("STOP: explicitly select the production project")
token = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()
def get(url):
    req = urllib.request.Request(url, headers={
        "Authorization": "Bearer " + token,
        "x-goog-user-project": PROJECT,
    })
    with urllib.request.urlopen(req, timeout=45) as response:
        return json.load(response)
def source(commit, path):
    return subprocess.check_output(["git", "show", commit + ":" + path], text=True).strip()
root = "https://firebaserules.googleapis.com/v1/"
release = get(root + f"projects/{PROJECT}/releases/cloud.firestore")
firestore = get(root + release["rulesetName"])["source"]["files"]
if len(firestore) != 1 or firestore[0]["content"].strip() not in {
    source(BASELINE, "app/firestore.rules"), source(CANDIDATE, "app/firestore.rules")
}:
    raise SystemExit("STOP: production Firestore rules differ from reviewed rules")
print("PASS: Production Firestore rules match reviewed source")
releases = get(root + f"projects/{PROJECT}/releases")["releases"]
matches = [r for r in releases if r["name"].endswith("/firebase.storage")
           or r["name"].endswith("/firebase.storage/" + PROJECT + ".firebasestorage.app")]
if len(matches) != 1:
    raise SystemExit("STOP: production Storage release requires review")
storage = get(root + matches[0]["rulesetName"])["source"]["files"]
if len(storage) != 1 or storage[0]["content"].strip() != source(CANDIDATE, "app/storage.rules"):
    raise SystemExit("STOP: production Storage rules differ from reviewed rules")
print("PASS: Production Storage rules match reviewed source")
db = f"https://firestore.googleapis.com/v1/projects/{PROJECT}/databases/(default)/documents"
for name in ["account_deletion_requests", "account_deletion_locks", "account_deletion_release_controls"]:
    if get(db + "/" + name + "?pageSize=1").get("documents"):
        raise SystemExit("STOP: Existing production " + name + " requires review")
print("PASS: No existing deletion requests, locks, or pilot controls")
print("PASS: Read-only production preflight complete")
