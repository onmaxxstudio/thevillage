# Account deletion operations (restricted)

Support inbox: support@askthevillage.app (forwarding confirmed by owner, Dec 26).
Owner monitors this inbox and Cloud Monitoring; target review within one business day.
Do not put private journal text, files, raw IPs, access tokens or identity archives in email or alerts.

## Normal free-member requests
A recently authenticated user explicitly confirms through Profile. A single request queues a
server-controlled deletion; the worker verifies private cleanup before removing Auth.
Shared content may remain without identifying fields. Never ask for a password or code.
If members need status, verify identity through a trusted account-authentication process first.
If verification is not possible, escalate to the owner rather than revealing account information.

## Billing and protected accounts
All membership documents (including historical checkout reservations), nonordinary custom claims,
admin records, and the founder are deliberately blocked from the ordinary worker.
Direct subscribers to the Village Plus billing portal; cancellation is separate from account deletion.
Check actual subscription and open checkout status in Stripe using authorized operator access.
Do not remove or alter billing records merely to bypass the deletion eligibility guard.
Escalate to the owner for a separately reviewed, verified support fulfillment process.
No automated paid-member deletion or refund is implemented by this release.

## Failure / review
Check the restricted account_deletion_work_queue and the corresponding request/lock in Firebase.
Read only the minimum needed; do not paste member IDs or records into public channels.
A review state, failed phase, stuck activeAttempt, or scheduler failure requires diagnosis.
Never clear the active attempt or durable lock before establishing execution stopped and
reviewing checkpoints. Never manually delete Auth as a shortcut. Stop intake if needed by
disabling the general control, then pause the general scheduler; note that an in-flight
phase may need time to finish. Re-enable only after a reviewed repair and verified test.
Do not alter the completed synthetic canary tombstones.

## Retention and recovery
Storage soft-deleted files recoverable for seven days under current bucket policy.
Production Firestore `(default)` in `the-village-d7af4` has database deletion protection and
seven-day point-in-time recovery enabled (verified Dec 27, 2026). Daily backup schedule
retains each backup for seven days; first successful backup still requires verification.
Restricted deleted identities and verified content attribution expire after 365 days from
completed deletion, unless a legitimate hold applies. The hourly retention job revisits
held or review-required records; source-IP expiration logic is deployed but live source-IP
collection is not active. Never promise that copied third-party content or provider backups
are immediately erased. Do not restore deleted user material absent reviewed authorization.
Keep the pilot disabled. Do not bypass the general gate or deploy all functions from main.

## Database incident recovery (restricted)
1. Stop and document the incident, affected collections, UTC timestamps, operator, and incident owner. Preserve evidence; never paste member data, tokens, or credentials into tickets or email. For suspected sensitive-data exposure, escalate promptly to the owner for incident assessment and applicable notification review.
2. Inspect recovery availability read-only: `gcloud firestore databases describe --project=the-village-d7af4 --database='(default)'`; `gcloud firestore backups list --project=the-village-d7af4 --location=nam5`. Check backup state and snapshot time. Verify the first scheduled backup, then regularly check backup freshness. Do not remove database deletion protection to perform recovery.
3. For a small corruption, prefer a narrowly scoped point-in-time read and reviewed repair. If a full snapshot is needed, obtain owner approval for additional storage/restore costs, then restore to a separate non-serving database in the same region. Do not restore over the live database, point the public app at the restored database, or enable workers or client access to it. Restrict recovery access to designated operators; check IAM, deny client rules, TTL and index configuration separately.
4. Before any data is returned to production, compare the incident snapshot to current authoritative deletion requests, locks, completed tombstones, Auth status, retention holds, and the current billing state. Preserve current audit/idempotency markers and deletion controls. Exclude deleted, pending-deletion, or unresolved identities and related private material, shared identifiers, storage objects, settings, and membership records. If deletion history cannot be reliably reconciled (including when the incident affects that history), **stop**; do not restore member-level data by guessing. Do not resurrect accounts, expired records, or revoked subscriptions. Never replay a billing webhook or restore a premium custom claim from a snapshot.
5. Approve a written, minimal repair plan; document affected document counts without contents, review with a second authorized operator where possible, test against synthetic data, and verify the relevant app and security controls before any live writes. Do not replace whole collections or the live database. Verify current deletion/retention scheduler states and payment configuration after the repair.
6. Keep the restore isolated and delete temporary recovery copies when no longer required, subject to approved holds. Record verification, incident resolution, and follow-up actions. A backup schedule is not evidence that a restore has been tested; use synthetic sandbox fixtures for a recovery drill and document its outcome.

## Monitoring
Check the production alert inbox daily and review failed scheduler executions, review queue
entries, and retention review counts. Verify the alert delivery test before general activation.
