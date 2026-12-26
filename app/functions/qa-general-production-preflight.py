"""Read-only production inspection; local .env output for the two gated functions."""
import json, subprocess, sys, tempfile, urllib.request, urllib.error, zipfile
from pathlib import Path
PROJECT = "the-village-d7af4"
COMMIT = "87fd8a98af7c9a685c34919695b4aba0cd49398d"
if len(sys.argv) != 3 or sys.argv[1] != PROJECT:
    raise SystemExit("STOP: expected production project and temporary app/functions directory")
target = Path(sys.argv[2])
def command(args):
    return subprocess.check_output(args, text=True).strip()
def source(commit, path):
    return subprocess.check_output(["git", "show", commit + ":" + path], text=True).strip()
def checkout_info():
    return json.loads(command(["gcloud", "functions", "describe", "createVillagePlusCheckout",
                               "--gen2", "--region=us-east1", "--project=" + PROJECT, "--format=json"]))
info = checkout_info()
assert info["state"] == "ACTIVE", "STOP: Checkout is not active"
build = info["buildConfig"]
s = build.get("sourceProvenance", {}).get("resolvedStorageSource") or build["source"]["storageSource"]
uri = "gs://" + s["bucket"] + "/" + s["object"]
assert s.get("generation"), "STOP: Checkout source generation unavailable"
uri += "#" + str(s["generation"])
with tempfile.TemporaryDirectory() as tmp:
    archive = tmp + "/source.zip"
    subprocess.run(["gcloud", "storage", "cp", uri, archive], check=True)
    with zipfile.ZipFile(archive) as z:
        for file in ["index.js", "deletion-lock.js"]:
            names = [n for n in z.namelist() if n in [file, "functions/" + file]]
            assert len(names) == 1, "STOP: Checkout source layout differs"
            assert z.read(names[0]).decode().strip() == source(COMMIT, "app/functions/" + file), "STOP: Live checkout source differs from guarded candidate"
env = info["serviceConfig"]["environmentVariables"]
assert env["VILLAGE_PLUS_PRICE_ID"].startswith("price_")
assert env["VILLAGE_PLUS_RETURN_URL"] == "https://askthevillage.app"
secrets = info["serviceConfig"].get("secretEnvironmentVariables", [])
matches = [s for s in secrets if s.get("key") == "STRIPE_SECRET_KEY" and s.get("secret") == "STRIPE_SECRET_KEY"]
assert len(matches) == 1, "STOP: Checkout secret binding differs"
# A no-auth call must reject before any Stripe work. Do not create a session.
try:
    req = urllib.request.Request(
        "https://us-east1-" + PROJECT + ".cloudfunctions.net/createVillagePlusCheckout",
        data=b'{"data":{}}', headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30):
        raise SystemExit("STOP: Checkout did not reject unauthenticated request")
except urllib.error.HTTPError as e:
    assert e.code == 401 and json.load(e).get("error", {}).get("status") == "UNAUTHENTICATED", "STOP: Checkout health check requires review"
print("PASS: Active production checkout has exact guarded source and rejects unauthenticated requests.")
token = command(["gcloud", "auth", "print-access-token"])
def get(url, missing=False):
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token, "x-goog-user-project": PROJECT})
    try:
        with urllib.request.urlopen(req, timeout=45) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        if missing and e.code == 404:
            return None
        raise
root = "https://firebaserules.googleapis.com/v1/"
release = get(root + f"projects/{PROJECT}/releases/cloud.firestore")
files = get(root + release["rulesetName"])["source"]["files"]
assert len(files) == 1 and files[0]["content"].strip() in {
    source("f2a966507a65d150ebf3f7edfc607b3735986d10", "app/firestore.rules"),
    source("825629dff2010aa22e67c2f828d973d5fdcd21fa", "app/firestore.rules"),
    source(COMMIT, "app/firestore.rules")
}, "STOP: Live Firestore rules require review"
releases = get(root + f"projects/{PROJECT}/releases")["releases"]
storage = [r for r in releases if r["name"].endswith("/firebase.storage") or r["name"].endswith("/firebase.storage/" + PROJECT + ".firebasestorage.app")]
assert len(storage) == 1
files = get(root + storage[0]["rulesetName"])["source"]["files"]
assert len(files) == 1 and files[0]["content"].strip() == source(COMMIT, "app/storage.rules"), "STOP: Live Storage rules differ"
print("PASS: Production rules match reviewed source.")
db = f"https://firestore.googleapis.com/v1/projects/{PROJECT}/databases/(default)/documents"
pilot = get(db + "/account_deletion_release_controls/pilot")
fields = pilot["fields"]
assert fields["enabled"]["booleanValue"] is False
assert fields["uid"]["stringValue"].startswith("qa-release-")
assert get(db + "/account_deletion_release_controls/general", missing=True) is None, "STOP: General release control already exists"
assert not get(db + "/account_deletion_work_queue?pageSize=1").get("documents"), "STOP: General queue not empty"
uid = fields["uid"]["stringValue"]
for collection in ["account_deletion_requests", "account_deletion_locks"]:
    result = get(db + "/" + collection + "?pageSize=2")
    docs = result.get("documents", [])
    assert len(docs) == 1 and not result.get("nextPageToken") and docs[0]["name"].endswith("/" + collection + "/" + uid), "STOP: Existing deletion records require review"
    if collection.endswith("requests"):
        assert docs[0]["fields"]["status"]["stringValue"] == "completed"
assert command(["gcloud", "scheduler", "jobs", "describe", "firebase-schedule-runAccountDeletionPilot-us-east1", "--location=us-east1", "--project=" + PROJECT, "--format=value(state)"]) == "PAUSED"
print("PASS: Pilot remains disabled and paused; general control is absent and queue empty.")
assert target.is_dir()
(target / (".env." + PROJECT)).write_text("VILLAGE_PLUS_PRICE_ID=" + env["VILLAGE_PLUS_PRICE_ID"] + "\nVILLAGE_PLUS_RETURN_URL=" + env["VILLAGE_PLUS_RETURN_URL"] + "\n")
print("PASS: Existing nonsecret payment parameters copied locally. No production writes.")

# After staging, verify each general entry point against the reviewed runtime.
# The original preflight remains valid for checkout and the existing rules.
runtime = [p for p in subprocess.check_output(
    ["git", "ls-tree", "-r", "--name-only", COMMIT, "app/functions"], text=True
).splitlines() if p.endswith(".js") and not p.endswith(".test.js") and not Path(p).name.startswith("qa-")]
runtime.append("app/functions/package.json")
for name in ["requestMemberAccountDeletion", "runMemberAccountDeletion"]:
    function = json.loads(command(["gcloud", "functions", "describe", name,
        "--gen2", "--region=us-east1", "--project=" + PROJECT, "--format=json"]))
    assert function["state"] == "ACTIVE" and function["buildConfig"]["entryPoint"] == name
    build = function["buildConfig"]
    s = build.get("sourceProvenance", {}).get("resolvedStorageSource") or build["source"]["storageSource"]
    assert s.get("generation"), "STOP: General source generation missing"
    uri = "gs://" + s["bucket"] + "/" + s["object"] + "#" + str(s["generation"])
    with tempfile.TemporaryDirectory() as tmp:
        archive = tmp + "/source.zip"
        subprocess.run(["gcloud", "storage", "cp", uri, archive], check=True)
        with zipfile.ZipFile(archive) as z:
            for path in runtime:
                relative = path.removeprefix("app/functions/")
                names = [n for n in z.namelist() if n in [relative, "functions/" + relative]]
                assert len(names) == 1, "STOP: Deployed source missing " + relative
                assert z.read(names[0]).decode().strip() == source(COMMIT, path), "STOP: Deployed source differs: " + relative
    print("PASS: Active reviewed runtime verified for " + name)
assert command(["gcloud", "scheduler", "jobs", "describe", "firebase-schedule-runMemberAccountDeletion-us-east1",
    "--location=us-east1", "--project=" + PROJECT, "--format=value(state)"]) == "PAUSED"
print("PASS: General scheduler remains paused before synthetic canary.")
