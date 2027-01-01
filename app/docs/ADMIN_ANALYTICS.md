# Administrator analytics — release checklist

The approved fourth AskTheVillage dashboard is implemented as a separate
responsive administrator screen, opened from Settings > Village Admin.
Existing content, event, suggested-question, Community Hub, moderation and
census management screens remain reachable and unchanged. Scheduled Village
Questions, existing billing/webhook behavior, and Firestore rules are unchanged.

## Sources and definitions

- Google Analytics 4 Data API, restricted to the configured web stream:
  sessions, distinct measured visitors, returning visitors (with prior
  sessions), daily traffic, session channel/source, engaged sessions, views
  per session, bounce and average session duration. New and returning user
  counts may overlap; do not add them. Prior-period comparisons use equally
  long preceding dates. Missing daily values are not replaced with zeros.
- GA4 sign_up events are recorded only after a new Firebase Auth account is
  created, if opted in. The session sign-up rate requires sign_up registered
  as a key event. It is not computed from two unrelated populations.
- GA4 member_session is recorded when entering the signed-in shell with
  opt-in. Active member browsers are not unique Firebase member accounts.
- Firebase users aggregation counts surviving member profiles, not the number
  of Auth accounts ever created. Date filter applies to createdAt, in UTC.
- Village Plus shows the server-managed Stripe-synchronized membership status
  snapshot, not dollars received. Active, trials, past due, scheduled
  cancellation and canceled statuses are separately labeled. Free Founding
  Village access is not counted as a paid subscription; canceled status is
  not period churn. Current totals are independent of the date filter.
- A dash means missing, unavailable, or not instrumented. GA4 may apply privacy
  thresholding, delay processing and undercount opted-out or blocked visits.
  An available Firebase count of zero is genuinely zero in that source.
- Revenue, MRR, historical churn, checkout-to-paid conversion, account-level
  retention and real-time presence require verified billing/event integrations.
  No fabricated figures, estimated revenue, search keywords or unsupported
  page-level attribution are shown.

## Before production

1. Verify the linked Google Analytics property and correct production web
   stream in GA Admin. The Firebase web configuration contains measurement
   ID G-2NGZF58F2Z; this is NOT the numeric property or stream ID.
2. Enable the Google Analytics Data API in the Firebase Google Cloud project.
   Grant the runtime service account of the new adminAnalytics callable Viewer
   access to only the appropriate GA4 property. Use Application Default
   Credentials; never store a service-account key or billing credentials in Git.
3. Set nonsecret Functions parameters VILLAGE_GA4_PROPERTY_ID and
   VILLAGE_GA4_WEB_STREAM_ID in the target project's Firebase configuration.
   Both are numeric IDs. Keep sandbox property and stream separate. Deploy
   only the new function, initially in a sandbox with an appropriate test
   property; do not redeploy existing functions or Firestore rules.

   ```sh
   cd app
   firebase deploy --only functions:adminAnalytics --project PROJECT_ID
   ```

   The callable repeats the existing active-admin and deletion-lock checks
   before any data access. It returns aggregates only, and does not change
   authentication, billing, scheduled publication or private data access.

4. The web analytics collector is disabled by default. Before enabling it,
   audit the GA4 stream: turn off enhanced measurement (including automatic
   history page views, form interactions, outbound links and site search),
   advertising features, Google signals, user-provided data collection,
   cross-domain linking and unnecessary integrations. Review the privacy
   disclosure and retention in GA4. Keep internal/admin traffic excluded
   where appropriate. Configure sign_up as a key event.
5. After that review, set GitHub repository variable
   VILLAGE_ANALYTICS_COLLECTION=true to enable the production web build.
   It can also be enabled by the Flutter build argument
   --dart-define=VILLAGE_ANALYTICS_COLLECTION=true. User opt-in is still
   required; no Google tag is loaded before an affirmative choice.
   The collector is restricted to the canonical production origin and the
   bare root URL, deliberately excludes any query string or hash (including
   recovery and shared-plan links), strips referrer paths and query strings,
   and sends only explicitly allowlisted signup/member-session events with no
   member IDs, private content, or profile details. This means tagged campaign
   URLs are not captured by this collector; do not claim campaign attribution.
   Settings and the welcome screen offer opt-out. Recheck the actual browser
   network payloads after enabling. Confirm no data on opt-out or sensitive
   URLs. Test signup, returning browser visits and sign-out before rollout.
6. Test a real admin and ordinary member against the deployed sandbox function:
   confirm non-admin and deletion-locked requests return permission-denied,
   and that all existing admin tools still work. Compare aggregate values
   against the GA4 property, Firestore and Stripe dashboard. Verify responsive
   layouts at desktop and phone sizes. Allow for GA reporting lag.
7. Run the full Flutter analyzer, widget suite, production web build and
   backend tests before publishing, then verify the deployed admin page as
   an authenticated admin. Existing production CI includes the new admin
   widget tests and backend regression tests. Do not deploy if verification
   is incomplete. No historical data can be reconstructed from this code.

## Local checks

```sh
cd app/functions
npm install --no-audit --no-fund
npm run lint
npm test
cd ..
flutter pub get
flutter test test/admin_dashboard_screen_test.dart
flutter analyze --no-fatal-warnings --no-fatal-infos
flutter build web --release --base-href / --pwa-strategy=none
```
