# Username password recovery

The signed-out recovery dialog accepts an email or a Village username. Username
requests call `requestUsernamePasswordReset` in us-east1. The function reads the
private Firebase Auth email and asks Firebase to send its standard reset email.
It never returns an email address, reset code, or account-existence result.

## Deployment

Deploy the function before publishing the web client:

```sh
cd app
firebase deploy --only functions:requestUsernamePasswordReset --project the-village-d7af4
```

The deployment needs an authorized Firebase CLI session and a project that
supports Cloud Functions. The function uses the public Firebase web API key
from this project's configuration. Confirm that its API restrictions allow
Identity Toolkit requests from the function environment. Enable Email/Password
in Firebase Authentication and check the configured password-reset email template.

Test with a dedicated email/password account and its username. Confirm delivery
and completion of the reset link. Also test an unknown username and a
Google-only account for the same generic response. Check function logs for
delivery errors without logging identifiers or reset links.

Requests are limited per IP and per account using private Firestore documents.
Configure a Firestore TTL policy on `password_reset_limits.expiresAt` to remove
expired rate-limit records. Client access to that collection is denied by the
existing default-deny rules.

Run local unit tests with `npm test` from this directory. These tests do not
exercise real Firebase email delivery.
