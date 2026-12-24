# Launch stabilization — release gates

This branch builds on the pending private username recovery change (#384). Do not merge the website until the functions and Firestore rules have been deployed in a sandbox and validated. The privacy notice is proposed product copy; review it against actual operational retention, data sharing, support and applicable requirements before publishing.

## Deploy in order
1. Run release regression workflow (Flutter unit/widget/build, Firestore emulator, Node tests).
2. Deploy to a non-production Firebase project; configure Stripe test-mode keys and price, callable functions, rules and storage. Test using dedicated synthetic accounts, not founder accounts or live payments.
3. Test the requirements below. Deploy production functions requestUsernamePasswordReset, exportPrivateAccountData and requestAccountDeletion; deploy Firestore rules. Ensure the deployed code matches this branch. Do not deploy billing webhooks or change secrets unnecessarily.
4. Verify the deployed functions with dedicated accounts; ensure reset email reaches the registered email without revealing it to others. Merge/publish the web client only after backend validation.
5. Repeat smoke tests on production before inviting 25 people.

## Sandbox recovery configuration
Set VILLAGE_SANDBOX_AUTH_WEB_API_KEY in app/functions/.env.village-plus-payments-test using the sandbox WEB app configuration (verify projectId is village-plus-payments-test). Never copy the production key. Unknown projects, a missing/invalid sandbox key and the known production key in sandbox are rejected. This does not independently validate the ownership of an arbitrary key, so derive it only from the verified sandbox project's SDK configuration. Use a dedicated test mailbox you control to verify receipt; do not send reset mail to third parties.

## Approved deletion policy — automatic cleanup required before release
- Remove the login/profile and account-owned check-ins, cycle data, journals, attachments, budgets, goals and plans after support completes the request. Retain shared messages and posts for other participants; replace the deleted member's display name/avatar with a neutral Deleted Member presentation, where technically possible. Do not promise anonymity of self-identifying text, screenshots, previously downloaded copies or identifiers needed for moderation.
- The temporary sandbox-only callable requestAccountDeletion records a server-only pending request keyed by the authenticated UID after recent reauthentication; it does not delete anything or cancel a subscription. Duplicate requests preserve their original timestamp/state. No client Firestore permissions are granted; the deny-all fallback applies.
- The owner chose automatic deletion; do not release a manual-only request flow. If a request encounters billing or exceptional retention issues, a staffed operator must monitor account_deletion_requests in the Firebase console, acknowledge and review each request, verify identity and billing status, handle subscription cancellation separately, inventory shared and private data, and contact the requester before marking completion. This is a proposed process, not automatic deletion; do not release the request interface until the owner accepts this responsibility and a tested support process exists.
- Automated deletion remains disabled. `shared-content-anonymization.js` implements pure, locally tested transformations for Village posts, embedded replies and peer Circle membership display metadata; it is not connected to a deletion worker. Ownership mapping, verified aliases, transaction-scoped writes, chat display handling, new-message prevention and remaining shared collection coverage are required before use. Before enabling it, map all retained identity-bearing records (post authors, embedded named/anonymous replies, daily-question responses and replies, peer Circle members/activity, notifications, conversation excerpts and cached profiles); implement and test anonymized display and account write/checkout locks with two synthetic accounts. Conversation membership UID references may be required to preserve other participants' access and must be treated as restricted internal identifiers.
- Test the request callable with own and other UID inputs, unauthenticated and stale auth, duplicate/concurrent calls, paid and unpaid accounts, and no destructive effects.

## Account privacy limitations
- The disabled experimental cleanup helper recursively cleans explicitly account-owned private roots and storage prefixes, own weekly plan share links and username reservations; authentication is removed last. If cleanup errors occur, retry or contact support. It never deletes another member’s private records or shared conversations wholesale. Shared posts/replies, messages, moderation/financial records and copies held by others need their own documented retention and support workflow. This is not a guarantee of total erasure.
- Accounts with any billing record or an admin role require support-assisted deletion (to avoid orphaning a paid subscription or accidentally deleting an admin). Test billing cancellation and retention procedures before enabling paid launch. The founder is protected from automated deletion.
- The export contains private Firestore account roots, own plan shares, own posts (without other members’ replies) and device check-in cache. Attachment paths are references; files, shared messages and billing records need a separate support export. Large exports fail with an explicit support message.
- Before production, add a server-side deletion-in-progress lock and prevent concurrent writes/checkout during cleanup; review any existing data-deletion extension or operational policy. Use staging actual Firebase test accounts to validate recursive cleanup, auth revocation, and shared content retention. Do not use real user data.
- Verify the support channel is staffed and the user-facing privacy notice is accurate.

## Test matrix
- iPhone Safari and Android Chrome: cold start, slow cellular connection, keyboard, scroll, larger text, back navigation, no layout jump. Run Lighthouse or equivalent mobile lab audit and record metrics.
- Two separate dedicated accounts: email and Google registration/login, same username collision, valid/invalid recovery, refresh, logout and relogin. Apple authentication is currently marked unavailable, not claimed working.
- Alice: save dummy mood/health notes, journal, budget, planner and premium reflection; log out, reopen and log in on a separate browser. Bob: verify Alice’s private records are inaccessible. Verify Bob’s own data is unchanged.
- Alice and Bob: community joining, posting, replying, anonymous display, private messages, blocking, reporting, moderation, notifications. Test with fake nonsensitive content in sandbox only.
- Export Alice: confirm expected private record paths and data; verify no other member private records. Exercise over-limit response and actual support process.
- Delete dedicated unpaid test account A: verify recent login prompt, private Firestore descendants, files, shares, username claim, device cache and auth cleanup are gone; verify B intact. Simulate cleanup failure; auth must remain. Do not delete real accounts.
- Stripe test-only: new checkout, cancel checkout, valid subscription, portal cancellation, failed payment, entitlement refresh, duplicate checkout, billing-account deletion refusal; verify no actual charges.
- January challenge: verify start after release, 20 activities, journal save, completion, December archive and access control.
- Record outcomes and screenshots; proceed to 25-person beta only after critical gates pass.

## Founder-led discussion prompts (drafts, not impersonated members)
Publish as the actual founder account after review. The app already contains 33 clearly labeled editorial starter questions; avoid creating fake conversations.
- Relationships: What do you wish people understood about maintaining a long-term relationship?
- Parenting: What is a small win you had as a parent this week?
- Friendship: What does showing up for a friend really look like?
- Mental wellness: What helps you slow down after an overwhelming day?
- Women: What would you tell a woman going through a season of starting over?
- Men: What makes it easier to ask for help?
- Work: What is one lesson your career has taught you?
- Budgeting: What is one money habit that changed your life?
- Faith: What keeps you hopeful during change?
- Caregivers: What type of practical support would make your week easier?
- Wellness: What is a small, realistic way you care for yourself?
- Life changes: What is one thing you want to leave behind this year?
- Growth: What boundary are you learning to practice?
- Community: What is one question you would love another Village member to answer?
- Village welcome: Introduce yourself with one thing you hope to receive and one thing you can offer.

## Automatic deletion: staging checkpoint (December 24)
The founder selected an automated flow that removes private account data but preserves other members' shared conversation history, displaying the original sender as Deleted Member. The request-only callable is not sufficient to release this experience.

- A server-only account deletion lock and transactional billing reservation are staged. A pending deletion request or lock prevents the updated checkout callable from creating new Stripe objects. Any existing billing or admin document prevents lock acquisition. The lock is not acquired by any exposed callable.
- Six backend logic tests passed using a serializable transaction fake. Firestore rules and peer-chat retention tests are added but emulator CI must pass. Storage rules require a separate sandbox test, including limits/permissions. Existing session tokens, offline writes, server-side writers and other inbound paths need review.
- Do not deploy these rules or the checkout change by themselves. No automatic cleanup worker is exposed. Before enabling locks, implement durable resumable cleanup, founder protection, stale token handling, shared chat display/anonymization, verified storage configuration, and billing reconciliation (including checkout reservations that failed before creating a Stripe customer). Never erase a real billing account or cancel a real subscription during QA. Keep the lock as a tombstone after completion to prevent stale clients from recreating records.
- Production backend export, username recovery and portal were deployed individually; the deletion request function was only deployed/tested in the sandbox. Automatic deletion is not live.

## Deleted-member history presentation (staged)
- Circle member documents marked deleted are parsed without copying stale profile information. The active Circle excludes archived members; Private chats retains the routing UID and displays Deleted Member with a neutral avatar. The archived conversation view disables sending and check-in controls. Existing Firestore rules enforce the actual write restriction. Flutter tests are staged; the UI must still be tested in a two-account sandbox, including open-screen stale states.
- Community-origin private messages and other denormalized identity fields still require implementation or explicit retention review. No production deletion worker is exposed.

- Community and Village-origin chats now have a staged server-only deleted-participant marker and reactive read-only history UI. The pure transformation preserves actual message text and participant routing IDs while clearing copied source previews. Firestore tests verify peer read access and no forged markers or new messages. This is not an active worker; sandbox end-to-end checks and retention inventory remain required.

## Shared-chat archive adapter (staged)
- The backend archive adapter verifies the matching server lock, processing request, and absence of billing/admin records before writing and in each transaction. It transforms only exact peer Circle membership paths and private conversations containing the UID, retains existing message text, and is idempotent. It does not alter another member's community membership. Four local transaction-fake tests passed.
- Query indexes and real Firestore transactions still need sandbox verification. Queries are explicitly capped at 500 matches and fail before mutation rather than silently truncate; a paginated version is required for larger accounts. The adapter is not invoked by a deployed function. Community posts/replies, other denormalized identity references, attachments, private roots, billing reconciliation, and durable phase checkpoints remain release gates.

## Deletion coordinator (staged)
- Six fixed phases enforce archival, external-reference cleanup, storage cleanup, private-data cleanup, verification, and authentication removal in that order. A Firestore transaction claims each phase; after a successful phase it advances the cursor. A caught failure releases the claim for retry, and concurrent attempts cannot advance the same phase. Four local logic tests passed. Unexpected process termination deliberately preserves the held attempt for verified recovery rather than blindly timing it out; automatic crash recovery is not complete.
- Actual phase adapters must all be supplied and verified in sandbox before connecting the coordinator to a trigger. No callable invokes it. A current-format anonymous alias test was added; the server must obtain aliases from immutable identity data, never the client's request.

- Private cleanup phase adapters now remove only exact owned storage prefixes, account document trees, plan shares and username claims. They check the current phase claim, verify the explicit application bucket name, and verify documents/descendants/files before the separate authentication step. Three local adapter tests passed. These adapters are not yet wired to the coordinator; external/shared data verification and storage sandbox checks are mandatory. Never treat this private-only verification as full deletion verification.


## Shared post archival and production storage checkpoint
- Production bucket `the-village-d7af4.firebasestorage.app` was provisioned in US-EAST1 and existing main storage rules deployed. A controlled two-account production storage test passed upload, read after relogin, denial to a second account and unauthenticated access, then removed the test object and accounts. The owner confirmed images persist in My Entries. Active object removal is not immediate permanent erasure: bucket soft-delete retention is seven days. Disclose that recovery window and verify storage deletion in the sandbox.
- All deletion eligibility checks now also reject UID-keyed records in legacy `app_admins` as a conservative safeguard; its actual historical document-ID schema and custom claims still require verification.
- The pure Village post transformation now refuses contradictory ownership receipts and only accepts exact immutable-format aliases. The bounded, paginated `archive-village-posts.js` adapter corroborates short alias reservations, verifies the active phase claim and eligibility transactionally, and preserves post/reply text. Forty local logic tests passed across the affected modules. No worker invokes the adapter. Cursor persistence, real Firestore sandbox tests, ownership receipt reconciliation, daily-question responses/replies, other external references, shared-content verification, and failure recovery remain required before deployment.
- PR #389 separately stages a community post ownership rules hardening on main to prevent standalone claims of existing posts; existing client batching was confirmed in source. It must pass emulator tests, legacy-data review and separately verified production rules deployment. The deletion branch must incorporate only the tested ownership hardening without overwriting other main fixes.

## Daily-question archive (staged)
- A bounded server-only adapter archives responses and nested replies by exact author UID, verifies the active deletion claim, rejects unrelated collection-group paths, removes the author UID and adds a deleted-author marker without changing body text or peer replies. Repeated pages leave archived records out of the next query. Four local transaction-fake tests passed. UI changes render Deleted Member for archived responses and replies. Real collection-group indexes, server-side locks, coordinator repeat/verification, and sandbox integration remain release gates.

## Production ownership and export checkpoint (December 24)
- PR #389 rules deployed after confirming exact live baseline and one existing post with zero missing, orphaned or conflicting ownership records. The active release was verified against the patched source. PR #390 export deployed to sandbox; nine Node tests and controlled two-account export isolation/incorrect receipt checks passed. Production export was then updated and unauthenticated access was rejected. Artifact Registry cleanup policy remains an operational task; authenticated production export still needs a scoped smoke test. Reconcile #390 into draft before release; no automated deletion trigger is live.
- The staged external-reference adapter removes only schema-verified outgoing Circle requests, notifications attributable to the member, owned community/resource membership records and daily helpful receipts. Four local tests pass, including peer-history retention, mismatches, protected accounts and retry. Collection-group indexes, bounded query limit recovery, retained moderation and peer block metadata, post ownership receipts, community creator records, census votes, Circle activity/comments and complete verification remain outstanding. No production data was changed by this adapter.

## Restricted deleted-member moderation identity (owner-approved requirement)
- Preserve only necessary original account UID, registered email from Firebase Auth, verified original username, creation/deletion timestamps, and attributable retained public/shared content references for safety investigations; preserve relevant moderation records separately. Do not retain private journals, health records, private attachments, authentication secrets or the complete profile in this archive.
- Public/shared content continues to use Deleted Member without exposing an email or identity link. Server-owned per-content attribution must be written atomically with redaction and must never trust a client-supplied identity. Deny direct client reads/writes; require a narrowly authorized server lookup by content with audited access, no broad exports, and an explicit retention/expiry configuration plus a reviewed exception process. No default indefinite retention. Policy wording and expiry duration must be approved and tested before production. These are acceptance requirements, not implemented capabilities yet.
- Potential additional requirement under discussion: server-observed source IP for future public/community posts only, with separately defined short retention, restricted/audited access and accurate proxy handling. Never claim an IP conclusively identifies a person or backfill unknown historical addresses. Do not add IP collection until scope and retention are approved and current direct-to-Firestore writers are reviewed.

- Owner approved planned 90-day source-IP retention for future community posts/comments only; investigation exceptions require review. No IP writer has been deployed or added yet.
- Staged `moderation-identity.js` captures minimal Auth-derived identity and a corroborated username during a verified phase-zero deletion claim. Its internal read helper requires fresh Auth-record custom privilege plus active admin status, refuses locked administrators and expired records, and transactionally audits authorized lookup attempts. Six local tests pass; explicit direct-client deny rules added (not emulator-tested). No callable, content lookup mapping, worker wiring, deletion-completion marker, retention purge/hold handling, audit retention policy or production deployment yet. Identity duration is separately configurable and still needs approval. Verify account email again before final auth removal, authorize audited request context, validate current Firestore IAM, and test all paths before enabling.
