# Production deletion release gate — December 25, 2026
This branch is based on main (production source), with the tested account-deletion and shared-content work reconciled. Do not merge to main or publish the staged Flutter UI yet. The normal website release pipeline may publish main.
 
## Canary deployment
Deploy only requestAccountDeletion and runAccountDeletionPilot to the-village-d7af4. No live payment, recovery, storage-rule or hosting changes are needed for this isolated pilot. Verify the currently deployed Firestore and Storage rules against the reviewed production baseline before enabling the pilot. The scheduled job does nothing without an explicitly enabled server-only control. It permits only one newly created synthetic account with a qa-release UID, dedicated email, exact Auth creation time and dedicated claim; actual members and accounts with any billing or administrator record are rejected.
 
The qa-production-deletion-pilot.js script creates the disposable account, private journal and attachment, sends an authenticated request to the deployed callable, checks authentication and private cleanup, verifies the retained synthetic identity and expiry, and disables the control. It does not seed public content or delete any real account. If setup fails, the operator should review the printed disposable UID; if deletion fails, the control is disabled for manual review. Never clear a stranded worker claim until the earlier execution is proven stopped.
 
## Before normal member rollout
- Pass the actual production canary and review its output. The previous 111 backend tests and 17 emulator tests passed in Cloud Shell; new local tests do not prove deployed functionality.
- Resolve full schema coverage, anonymous-alias final verification, peer content in deleted member-owned circles, stuck claims and bounded scan progress. Verify the production billing reservation and checkout behavior before enabling any general account lock. Billing/admin accounts remain review-only.
- Test the complete Flutter client, including the replacement of the legacy direct authentication deletion flow. Merge/publish only after the complete backend is ready and normal-member acceptance and recovery are implemented.
- Provide case-scoped, audited administrator identity lookup and automatic expiration, with subject holds, and verify the privacy notice and access controls. IP records are not yet collected: an authenticated server writer and trusted ingress policy must be verified before activation. Do not claim past IPs can be recovered.
- Production pilot is not equivalent to general rollout. No real member's account is authorized by this release candidate.
