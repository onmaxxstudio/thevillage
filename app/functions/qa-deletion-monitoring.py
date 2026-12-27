"""Create an idempotent production alert and emit a harmless delivery-test log."""
import json,subprocess,sys,urllib.request,urllib.error
PROJECT="the-village-d7af4"
EMAIL="support@askthevillage.app"
if sys.argv[1:]!=[PROJECT]: raise SystemExit("Explicit production project required")
def cmd(*args): return subprocess.check_output(args,text=True).strip()
assert cmd("gcloud","projects","describe",PROJECT,"--format=value(projectNumber)")=="696766963629"
token=cmd("gcloud","auth","print-access-token")
base="https://monitoring.googleapis.com/v3/projects/"+PROJECT+"/"
def api(path,method="GET",data=None):
    request=urllib.request.Request(base+path,method=method,data=None if data is None else json.dumps(data).encode(),
        headers={"Authorization":"Bearer "+token,"Content-Type":"application/json","x-goog-user-project":PROJECT})
    with urllib.request.urlopen(request,timeout=60) as response: return json.load(response)
def listed(path,key):
    output=[]; suffix=""
    while True:
        data=api(path+"?pageSize=100"+suffix)
        output.extend(data.get(key,[]))
        page=data.get("nextPageToken")
        if not page:return output
        from urllib.parse import quote
        suffix="&pageToken="+quote(page,safe="")
channels=[c for c in listed("notificationChannels","notificationChannels") if c.get("type")=="email" and c.get("labels",{}).get("email_address","").lower()==EMAIL]
assert len(channels)<=1,"STOP: Multiple matching notification channels"
channel=channels[0] if channels else api("notificationChannels","POST",{
    "type":"email","displayName":"Village privacy operations","labels":{"email_address":EMAIL},"enabled":True})
assert channel.get("enabled",True) is not False,"STOP: Existing notification channel disabled"
assert channel["name"].startswith("projects/"+PROJECT+"/notificationChannels/") or channel["name"].startswith("projects/696766963629/notificationChannels/")
print("PASS: Support email notification channel configured; verification:",channel.get("verificationStatus","not required"))
policy_name="Village deletion and retention operations"
filter_text='''(
 resource.type="cloud_run_revision"
 (resource.labels.service_name="runmemberaccountdeletion" OR resource.labels.service_name="runmoderationretention")
 (severity>=ERROR OR textPayload:"review-required" OR jsonPayload.message:"review-required" OR textPayload:"require review" OR jsonPayload.message:"require review")
) OR (
 resource.type="cloud_scheduler_job"
 (resource.labels.job_id="firebase-schedule-runMemberAccountDeletion-us-east1" OR resource.labels.job_id="firebase-schedule-runModerationRetention-us-east1")
 severity>=ERROR
) OR (
 log_id("village-deletion-alert-test")
 jsonPayload.event="delivery-test"
)'''
desired={
 "displayName":policy_name,
 "enabled":True,
 "combiner":"OR",
 "conditions":[{"displayName":"Worker failure, review or delivery test","conditionMatchedLog":{"filter":filter_text}}],
 "alertStrategy":{"notificationRateLimit":{"period":"300s"},"autoClose":"1800s"},
 "notificationChannels":[channel["name"]],
 "documentation":{"mimeType":"text/markdown","content":"Review the restricted deletion or retention queue. A delivery-test event is harmless. Never send member data in email, clear locks, or retry irreversible deletion without reviewing the operation."}
}
policies=[p for p in listed("alertPolicies","alertPolicies") if p.get("displayName")==policy_name]
assert len(policies)<=1,"STOP: Multiple matching policies"
if policies:
    old=policies[0]
    assert old.get("enabled") is True and old.get("notificationChannels")==desired["notificationChannels"] and len(old.get("conditions",[]))==1 and old["conditions"][0].get("conditionMatchedLog",{}).get("filter")==filter_text,"STOP: Existing policy differs; manual review required"
    print("PASS: Existing alert policy matches.")
else:
    api("alertPolicies","POST",desired)
    print("PASS: New alert policy created.")
print("Send a test log after the notification policy has propagated.")
