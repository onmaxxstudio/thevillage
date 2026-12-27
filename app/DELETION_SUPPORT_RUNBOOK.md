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
Restricted deleted identities and verified content attribution expire after 365 days from
completed deletion, unless a legitimate hold applies. The hourly retention job revisits
held or review-required records; source-IP expiration logic is deployed but live source-IP
collection is not active. Never promise that copied third-party content or provider backups
are immediately erased. Do not restore deleted user material absent reviewed authorization.
Keep the pilot disabled. Do not bypass the general gate or deploy all functions from main.

## Monitoring
Check the production alert inbox daily and review failed scheduler executions, review queue
entries, and retention review counts. Verify the alert delivery test before general activation.
