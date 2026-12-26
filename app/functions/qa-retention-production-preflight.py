"""Read-only staging preflight. Writes only temporary nonsecret function parameters."""
import json, subprocess, sys, urllib.request
from pathlib import Path
PROJECT="the-village-d7af4"
if len(sys.argv)!=3 or sys.argv[1]!=PROJECT:
    raise SystemExit("STOP: expected explicit production project and temp function path")
target=Path(sys.argv[2])
def cmd(*args):
    return subprocess.check_output(args,text=True).strip()
def source(commit,path):
    return cmd("git","show",commit+":"+path)
assert cmd("gcloud","projects","describe",PROJECT,"--format=value(projectNumber)")=="696766963629"
token=cmd("gcloud","auth","print-access-token")
def get(url):
    req=urllib.request.Request(url,headers={"Authorization":"Bearer "+token,"x-goog-user-project":PROJECT})
    with urllib.request.urlopen(req,timeout=45) as r:
        return json.load(r)
root="https://firebaserules.googleapis.com/v1/"
release=get(root+f"projects/{PROJECT}/releases/cloud.firestore")
files=get(root+release["rulesetName"])["source"]["files"]
assert len(files)==1 and files[0]["content"].strip() in {
    source("f2a966507a65d150ebf3f7edfc607b3735986d10","app/firestore.rules"),
    source("825629dff2010aa22e67c2f828d973d5fdcd21fa","app/firestore.rules"),
    source("87fd8a98af7c9a685c34919695b4aba0cd49398d","app/firestore.rules")
},"STOP: Live rules require review"
assert "match /{document=**}" in files[0]["content"],"STOP: Missing deny-by-default rule"
db=f"https://firestore.googleapis.com/v1/projects/{PROJECT}/databases/(default)/documents"
for name in ["pilot","general"]:
    control=get(db+"/account_deletion_release_controls/"+name)["fields"]
    assert control["enabled"]["booleanValue"] is False,"STOP: Deletion control enabled"
for collection in ["account_deletion_work_queue","moderation_retention_controls","moderation_retention_worker_state"]:
    assert not get(db+"/"+collection+"?pageSize=1").get("documents"),"STOP: Existing "+collection+" requires review"
for job in ["runAccountDeletionPilot","runMemberAccountDeletion"]:
    assert cmd("gcloud","scheduler","jobs","describe","firebase-schedule-"+job+"-us-east1","--location=us-east1","--project="+PROJECT,"--format=value(state)")=="PAUSED"
print("PASS: Production security baseline; deletion schedulers paused and retention control absent.")
info=json.loads(cmd("gcloud","functions","describe","createVillagePlusCheckout","--gen2","--region=us-east1","--project="+PROJECT,"--format=json"))
assert info["state"]=="ACTIVE"
env=info["serviceConfig"]["environmentVariables"]
assert env["VILLAGE_PLUS_PRICE_ID"].startswith("price_") and env["VILLAGE_PLUS_RETURN_URL"]=="https://askthevillage.app"
assert target.is_dir()
(target/(".env."+PROJECT)).write_text("VILLAGE_PLUS_PRICE_ID="+env["VILLAGE_PLUS_PRICE_ID"]+"\nVILLAGE_PLUS_RETURN_URL="+env["VILLAGE_PLUS_RETURN_URL"]+"\n")
print("PASS: Nonsecret payment parameters copied locally; no production writes.")
