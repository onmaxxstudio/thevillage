"""Activate ordinary-member deletion only after the production canaries and web release."""
import datetime, json, re, subprocess, sys, tempfile, urllib.request, urllib.error, urllib.parse, uuid, zipfile
from pathlib import Path
PROJECT = "the-village-d7af4"
NUMBER = "696766963629"
COMMIT = "87fd8a98af7c9a685c34919695b4aba0cd49398d"
WEB = "0804c13844b9fb35ca7fbd72e3fa6a3ae3874a11"
if sys.argv[1:] != [PROJECT, "--enable-general"]:
    raise SystemExit("STOP: Explicit production activation required")
if not __debug__:
    raise SystemExit("STOP: Python assertions must be enabled")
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
assert command(["gcloud","projects","describe",PROJECT,"--format=value(projectNumber)"]) == NUMBER
db = f"https://firestore.googleapis.com/v1/projects/{PROJECT}/databases/(default)/documents"
general_url = db+"/account_deletion_release_controls/general"
pilot_url = db+"/account_deletion_release_controls/pilot"
general = get(general_url)
pilot = get(pilot_url)
def value(doc,key,kind="stringValue"):
    return doc.get("fields",{}).get(key,{}).get(kind)
for d in [general,pilot]:
    assert value(d,"enabled","booleanValue") is False, "STOP: Deletion gate not disabled"
    assert value(d,"projectId")==PROJECT and value(d,"projectNumber")==NUMBER
assert value(general,"mode")=="canary" and value(general,"releaseVersion")=="general-v1"
assert value(general,"billingInterlockVerified","booleanValue") is True
assert value(general,"closedAt","timestampValue"), "STOP: General canary not closed"
assert value(pilot,"verifiedAt","timestampValue"), "STOP: Pilot canary not verified"
assert value(pilot,"reviewRequired","booleanValue") is not True
uids = [value(pilot,"uid"),value(general,"uid")]
assert re.fullmatch(r"qa-release-[a-f0-9]{32}",uids[0]) and re.fullmatch(r"qa-general-[a-f0-9]{32}",uids[1])
for root in ["account_deletion_requests","account_deletion_locks"]:
    page=get(db+"/"+root+"?pageSize=3")
    rows=page.get("documents",[])
    assert len(rows)==2 and not page.get("nextPageToken"), "STOP: Unexpected deletion records"
    assert {d["name"].rsplit("/",1)[1] for d in rows}==set(uids), "STOP: Unexpected deletion identities"
    if root.endswith("requests"):
        assert all(value(d,"status")=="completed" for d in rows), "STOP: Canary incomplete"
assert not get(db+"/account_deletion_work_queue?pageSize=1").get("documents"), "STOP: Deletion queue not empty"
print("PASS: Only the two completed production canaries exist; queue empty; both controls disabled.")
job="firebase-schedule-runMemberAccountDeletion-us-east1"
pilot_job="firebase-schedule-runAccountDeletionPilot-us-east1"
retention_job="firebase-schedule-runModerationRetention-us-east1"
def scheduler(action, name=job):
    return command(["gcloud","scheduler","jobs",action,name,"--location=us-east1","--project="+PROJECT]+(["--format=value(state)"] if action=="describe" else []))
assert scheduler("describe")==scheduler("describe",pilot_job)=="PAUSED"
assert scheduler("describe",retention_job)=="ENABLED"
rc=get(db+"/moderation_retention_controls/worker")
assert value(rc,"enabled","booleanValue") is True and value(rc,"version")=="retention-v1" and value(rc,"projectId")==PROJECT
for kind in ["identity","attribution","ip"]:
    state=get(db+"/moderation_retention_worker_state/"+kind)
    assert value(state,"kind")==kind and value(state,"version")=="retention-v1" and value(state,"projectId")==PROJECT
    updated=datetime.datetime.fromisoformat(value(state,"updatedAt","timestampValue").replace("Z","+00:00"))
    age=datetime.datetime.now(datetime.timezone.utc)-updated
    assert datetime.timedelta(seconds=-60)<=age<datetime.timedelta(hours=2), "STOP: Retention worker checkpoint stale"
    assert value(state,"review","integerValue")=="0", "STOP: Retention review pending"
print("PASS: Pilot paused; retention running without reported review; general scheduler paused.")
monitor="https://monitoring.googleapis.com/v3/projects/"+PROJECT+"/"
def pages(path,key):
    all_items=[]
    token=""
    while True:
        page=get(monitor+path+"?pageSize=100"+token)
        all_items.extend(page.get(key,[]))
        if not page.get("nextPageToken"):return all_items
        token="&pageToken="+urllib.parse.quote(page["nextPageToken"],safe="")
channels=[c for c in pages("notificationChannels","notificationChannels") if c.get("type")=="email" and c.get("enabled",True) and c.get("labels",{}).get("email_address")=="support@askthevillage.app"]
assert len(channels)==1
policies=[p for p in pages("alertPolicies","alertPolicies") if p.get("displayName")=="Village deletion and retention operations"]
assert len(policies)==1 and policies[0].get("enabled") is True and channels[0]["name"] in policies[0].get("notificationChannels",[])
filters=" ".join(c.get("conditionMatchedLog",{}).get("filter","") for c in policies[0].get("conditions",[]))
assert all(s in filters for s in ["runmemberaccountdeletion","runmoderationretention","review-required","firebase-schedule-runMemberAccountDeletion-us-east1"])
print("PASS: Production monitoring policy and support notification channel enabled.")
req=urllib.request.Request("https://askthevillage.app/?release="+WEB[:12],headers={"Cache-Control":"no-cache","User-Agent":"Village release verification"})
with urllib.request.urlopen(req,timeout=45) as response:
    html=response.read().decode()
assert "flutter_bootstrap.js?v="+WEB[:12] in html, "STOP: Reviewed website release not confirmed live"
print("PASS: Exact reviewed website release is live.")
# No write until all checks above pass. Resume while gate is closed, then conditionally replace the control.
assert get(general_url)["updateTime"]==general["updateTime"], "STOP: General control changed"
assert not get(db+"/account_deletion_work_queue?pageSize=1").get("documents"), "STOP: Queue changed"
run=str(uuid.uuid4())
fields={k:{"stringValue":v} for k,v in {
    "mode":"general","releaseVersion":"general-v1","projectId":PROJECT,
    "projectNumber":NUMBER,"activationRun":run}.items()}
fields.update({"enabled":{"booleanValue":True},"billingInterlockVerified":{"booleanValue":True}})
url=general_url+"?"+urllib.parse.urlencode({"currentDocument.updateTime":general["updateTime"]})
try:
    scheduler("resume")
    assert scheduler("describe")=="ENABLED", "STOP: General scheduler not enabled"
    assert scheduler("describe",pilot_job)=="PAUSED", "STOP: Pilot scheduler changed"
    assert not get(db+"/account_deletion_work_queue?pageSize=1").get("documents"), "STOP: Queue changed"
    request=urllib.request.Request(url,method="PATCH",data=json.dumps({"fields":fields}).encode(),headers={"Authorization":"Bearer "+token,"x-goog-user-project":PROJECT,"Content-Type":"application/json"})
    with urllib.request.urlopen(request,timeout=45) as response:
        json.load(response)
    current=get(general_url)
    assert value(current,"activationRun")==run and value(current,"enabled","booleanValue") is True and value(current,"mode")=="general", "STOP: Activation not verified"
except Exception:
    # If the write outcome is unclear, do not blindly overwrite any changed control.
    try:
        current=get(general_url)
        if current["updateTime"]==general["updateTime"] and value(current,"enabled","booleanValue") is False:
            if scheduler("describe")=="ENABLED": scheduler("pause")
            print("STOP: Gate remains disabled; scheduler returned to paused.")
        elif value(current,"activationRun")==run:
            print("STOP: Activation may have succeeded; inspect control and scheduler before retrying.")
        else:
            print("STOP: Control changed independently; inspect before retrying.")
    except Exception:
        print("STOP: Activation state uncertain; inspect before retrying.")
    raise
print("PASS: Ordinary-member account deletion ENABLED; pilot remains paused.")
print("PASS: No existing member records were modified by activation.")
