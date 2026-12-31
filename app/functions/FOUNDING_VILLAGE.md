# Founding Village 2027

Complimentary access applies to registered members from 2026-12-31 00:00 ET
(05:00 UTC) until 2027-04-01 00:00 ET (04:00 UTC, exclusive). Existing paid
subscriptions and permanent founder access remain independent. No Stripe
customer, checkout, subscription, or billing claim is created by the campaign.

## Change expiration

In the Firebase console or with Admin SDK, set the Firestore document
`app_config/founding_village` with a Firestore Timestamp field `endsAt`.
Choose the appropriate UTC instant for midnight Eastern following the last
free day. Missing document uses the default; a missing/invalid field disables
promotional access. A past timestamp ends the offer early. No client can write
this document. Do not change Stripe prices, claims, or subscription documents.

## Release order

1. Run Flutter tests, the Cloud Functions unit test and Firestore emulator tests.
2. Deploy **only** `functions:createVillagePlusCheckout` in the authorized
   production project before introducing the offer.
3. Deploy Firestore rules (review the full existing production rule diff first).
4. Publish the web client and confirm the deployed release on askthevillage.app.
5. Verify a registered unpaid test account has promotional access, an
   unauthenticated or anonymous account does not, and a paid account retains
   its entitlement. Confirm checkout is rejected during the promotion without
   generating Stripe objects. Do not create live payment sessions for QA.
6. Verify saved entries remain intact after the override expires. Premium
   screens revert to existing membership gates without deleting records.

Commands from `app/`:

```sh
firebase deploy --only functions:createVillagePlusCheckout --project the-village-d7af4
firebase deploy --only firestore:rules --project the-village-d7af4
```

Do not deploy other functions or overwrite production rules until authorized
and confirmed current. No new subscription automatically starts after expiry.
