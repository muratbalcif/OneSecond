# Rewarded Ads

Implemented local reward grants: daily bonus 50 SC once per UTC day; shop bonus 25 SC up to three times daily; eligible-run coin doubling is capped at 100 SC and once per run. Cosmetic trial is reserved in configuration but is not claimable until timed entitlements are implemented. Each currency request is profile/run/placement bound and persisted before presentation. A dismissal without an earned event gives no reward.

The current local callback path is for provider-contract testing and remains disabled in production. Server-side callback verification is not implemented yet. Do not enable these placements or count the local callback as server-confirmed until AdMob SSV signature and opaque server-issued request validation are implemented.
