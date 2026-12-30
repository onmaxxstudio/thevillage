# Journey Partner release
This release introduces full-page Circle navigation and the Journey Partners UI.
The real anonymous matching system is a callable-only backend (us-east1). It is
disabled by default and must **not** be enabled until all server deployment checks
are complete.

## Privacy and safety
- Opt-in, adults only, seven-day listings, goal and check-in rhythm only.
- No client access to journey_profiles, journey_rooms, or journey_pairs. They
  are protected by the existing catch-all deny rule. Clients use the callable;
  its response allowlists exclude account UIDs, profile names, and avatars.
- Participant-only rooms; accepting an invitation is necessary before chat.
- End, block, and report-and-block are server-enforced. Reports enter the
  existing moderator-only reports queue with real account IDs for safety review.
- Account deletion locks prevent access immediately. The general deletion
  worker cleans up journey profiles, rooms (including messages), and pairs;
  normal moderation-report retention remains in force.

## Deployment sequence
1. Confirm the production Firestore rules still deny direct client access to the
   three journey collections; run the rule and backend tests.
2. Deploy the updated general account deletion worker as well as the new
   journeyPartner callable, with JOURNEY_PARTNERS_ENABLED=false. Do not deploy
   unrelated billing or webhook functions. Verify updated deletion cleanup in a
   sandbox and verify the callable is disabled.
3. With the founder's approval, enable JOURNEY_PARTNERS_ENABLED=true and deploy
   the callable. Verify with two explicitly authorized test accounts that the
   recipient can accept, both can exchange messages anonymously, a third account
   cannot read them, and block/report stop the conversation.
4. Verify live website rendering and monitor the moderation queue.

The Flutter page fails closed with an honest unavailable message until the
callable is enabled. No sample people, fake invites, or client-only match records.

## Life Together extension
The same callable now advertises `lifeTogetherVersion: 1`. The community and Circle use the shared screen; a server without that capability keeps the original anonymous journeys available without silently submitting new-format posts. Requests are anonymous, expire in seven days, and have a 240-character goal, interest category, check-in rhythm and individual/group preference. Matching uses the interest category and prioritizes the same rhythm. Group organizers approve join requests; group size is capped at five total participants. New members see messages from their joining time onward. Group members can leave, block or report another member (report/block also leaves the group); the organizer leaving ends the group. Direct client reads remain denied. The existing deletion worker deletes any journey room involving the deleted account, including group rooms, to avoid retaining their chat content; this also removes the room for its other participants. No identifying information is intentionally exposed; free-text contact/link screening is best-effort, not a guarantee.

Before merging to main, run the full Flutter builds, Journey Partners tests, backend regression suite and rules emulator. Verify the deployed member deletion worker includes cleanupJourneyData; deploy the updated callable using the existing enabled/disabled configuration, never enabling it before the documented safety checks. Smoke-test using authorized adult test accounts (including group capacity, membership, report and block), then release the website. The git Pages workflow does not deploy Firebase Functions.
