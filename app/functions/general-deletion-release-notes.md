# General-member deletion candidate — not enabled

Base: production pilot commit 66dd13ef25bd6929744a6beaa1b2810df5fe88f3.
The disposable real-production pilot completed six phases on Dec 26, 2026; its control is disabled and its scheduler paused. Leave its retained lock and restricted audit record intact.

This candidate adds separate callable/scheduler names, explicit confirmation, fresh authentication, an exact production-project guard, and a server-only queue with one operation per member. Existing checkout reservation and deletion locks must be live before ordinary requests are enabled. All billing records (even historical), nonordinary claims, legacy/current admin records and the founder require support review. No automatic cancellation, refund or Stripe mutation is performed by deletion. Ambiguous or failed operations stop in a restricted review queue; do not clear a held claim without proving the old worker has stopped. The candidate is intentionally disabled by default.

## Required before deployment/enablement

- Reconcile candidate vs current main and actual deployed Hosting/Functions/rules/indexes. No broad Firebase deploy.
- Verify new release control and work queue are denied to clients, including admins; confirm query indexes.
- Run unit tests using Node 22 and a full disposable sandbox integration of ordinary-member submission, interlock contention, all six real cleanup operations, queue isolation, and stale/failed recovery. The local fixture invokes stubbed phase operations, not Firebase.
- Review the currently deployed checkout source, deploy and verify its reservation guard separately without changing production Stripe credentials or charging anyone. Check webhook/billing linkage, including existing subscriptions and open sessions; accounts with any billing record must go through support.
- Provide a support workflow for billing/protected or review-required requests; blocked/locked accounts need a monitored recovery path. Define alerting for failed scheduled jobs and queue review entries.
- Review production storage soft-delete/backups and user-facing retention disclosures. Verify historical shared-data coverage and scan bounds (bounded scans intentionally stop on large/ambiguous datasets).
- Build and test Flutter web deletion flow, reauthentication, confirmation, sign-out and error states.
- Verify the general control is absent or disabled before deploying the new callable and scheduler only. Preserve the disabled pilot scheduler. Test with one dedicated disposable account under a restricted allowlist before general activation; no actual member deletion in QA.
- Implement and separately test/deploy the hold-aware retained identity/IP purge coordinator; this candidate does not activate retention purge or live IP capture.

Do not enable the general control until the gates above are verified. Deployment is not activation.
