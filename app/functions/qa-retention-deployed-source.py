"""Verify exact deployed retention code before the first production run."""
import json,subprocess,sys,tempfile,zipfile
from pathlib import Path
PROJECT="the-village-d7af4"
COMMIT="d71133a7596b9c0c55511f55135e0bcde26c4b81"
if len(sys.argv)!=2 or sys.argv[1]!=PROJECT: raise SystemExit("Explicit production project required")
def cmd(*a): return subprocess.check_output(a,text=True).strip()
info=json.loads(cmd("gcloud","functions","describe","runModerationRetention","--gen2","--region=us-east1","--project="+PROJECT,"--format=json"))
assert info["state"]=="ACTIVE" and info["buildConfig"]["entryPoint"]=="runModerationRetention"
assert info["buildConfig"]["runtime"]=="nodejs22"
build=info["buildConfig"]
s=build.get("sourceProvenance",{}).get("resolvedStorageSource") or build["source"]["storageSource"]
assert s.get("generation")
uri="gs://"+s["bucket"]+"/"+s["object"]+"#"+str(s["generation"])
with tempfile.TemporaryDirectory() as tmp:
    archive=tmp+"/source.zip"
    subprocess.run(["gcloud","storage","cp",uri,archive],check=True)
    with zipfile.ZipFile(archive) as z:
        for name in ["index.js","moderation-retention-worker.js","moderation-purge.js","moderation-retention.js","package.json"]:
            matches=[n for n in z.namelist() if n in [name,"functions/"+name]]
            assert len(matches)==1, "STOP: Missing deployed runtime file"
            assert z.read(matches[0]).decode().strip()==cmd("git","show",COMMIT+":app/functions/"+name),"STOP: Deployed runtime differs"
print("PASS: Production retention runtime matches reviewed source.")
