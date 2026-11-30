# Ad Frequency Policy

Defaults are data-driven in `data/monetization/ad_config.tres`: an interstitial waits for at least five completed eligible runs, has a three-run first-session grace period, a 180-second minimum interval, a maximum of four per session and twelve per UTC day. Rewarded ads are limited to eight per UTC day and sixty seconds between shows. Rewarded limits are separate from forced interstitial caps.

Clock rollback does not reset a saved UTC day counter. Moving to a later UTC day clears daily counts, not the process session cap. Session and monotonic cooldown state reset on process start. This is a local frequency policy, not a security boundary; server-side reward grants must use SSV.
