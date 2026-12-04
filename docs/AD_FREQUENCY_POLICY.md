# Ad frequency policy

Defaults are data-driven in `data/monetization/ad_config.tres` (OS-14):

- Interstitial grace: skip the first **2** eligible completed runs
- Cadence: show on every **3rd** eligible completed run (3, 6, 9…)
- Minimum completed runs before any show: **3**
- Cooldown between interstitials: **120** seconds
- Session cap: **4** / day cap: **12**
- Zen / practice / duel modes never count toward or receive interstitials
- Rewarded ads: **8** per UTC day, **60** seconds between shows (unchanged)

Remove-ads (`onesecond_remove_ads`, `onesecond_supporter_pack` → `entitlement_remove_ads`) disables banner and interstitial only; rewarded stays opt-in.
