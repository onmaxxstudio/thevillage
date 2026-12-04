# Village Plus billing

The Firebase projects `village-plus-payments-test` and `the-village-d7af4`
use separate Stripe credentials, prices, and webhook destinations. Checkout
validates the Stripe mode and an active USD 4.99 monthly recurring price.

| Firebase project | Stripe mode | Checkout return |
| --- | --- | --- |
| village-plus-payments-test | Sandbox | https://village-plus-payments-test.web.app |
| the-village-d7af4 | Live | https://askthevillage.app |

1. Configure `VILLAGE_PLUS_PRICE_ID` and `VILLAGE_PLUS_RETURN_URL` for the
   selected Firebase project. Store its Stripe restricted API key and webhook
   signing secret in that project's Secret Manager as `STRIPE_SECRET_KEY` and
   `STRIPE_WEBHOOK_SECRET`. Keep credential values out of Git and logs.
2. Create a Stripe event destination in the matching mode at
   `https://us-east1-PROJECT_ID.cloudfunctions.net/stripeVillagePlusWebhook`.
   Subscribe to `checkout.session.completed`, `customer.subscription.created`,
   `customer.subscription.updated`, `customer.subscription.deleted`,
   `invoice.paid`, `invoice.payment_failed`, `charge.dispute.created`,
   `charge.refunded`, and `radar.early_fraud_warning.created`.
   Refunds, disputes, and fraud warnings for known Village Plus customers
   create records with `reviewRequired` in `stripe_processed_events`.
3. Deploy the payment functions from `app` using the explicit project ID.
   Deploy the webhook first, verify Stripe delivery, then deploy checkout.

   ```sh
   firebase deploy --only functions:stripeVillagePlusWebhook --project PROJECT_ID
   firebase deploy --only functions:createVillagePlusCheckout --project PROJECT_ID
   ```

4. Confirm premium Firestore rules enforce the Village Plus claim, then verify
   sandbox checkout, cancellation, webhook delivery, and membership unlocking
   with a test account. On production, confirm that the button reaches Stripe
   Checkout with the live USD 4.99 monthly price before inviting subscribers.
