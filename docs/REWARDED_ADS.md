# Rewarded Ads

Implemented local reward grants: daily bonus 50 SC once per UTC day and shop bonus 25 SC up to three times daily. Double coins and cosmetic trial are reserved in configuration but are not claimable until persisted eligible-run reward evidence and expiry-aware temporary entitlements exist. Each currency request is profile/run/placement bound and persisted before presentation. A dismissal without an earned event gives no reward.

The current local callback path is for provider-contract testing and remains disabled in production. Server-side callback verification is not implemented yet. Do not enable these placements or count the local callback as server-confirmed until AdMob SSV signature and opaque server-issued request validation are implemented.
