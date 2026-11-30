# Purchase Verification

The backend has feature-gated product and entitlement reads plus a purchase verification route. All purchase and reward features are disabled by default. The route deliberately remains unavailable because Google Play Developer API and App Store Server API credentials and verifier implementations are not present. No purchase token is stored in the client save or logged.

Before enabling: verify app/bundle ID, environment, product and transaction ownership with the platform; bind to the authenticated player; enforce unique platform transaction IDs; atomically apply entitlements/currency; support pending/refund/revocation and restore; retain audit data without exposing raw tokens.
