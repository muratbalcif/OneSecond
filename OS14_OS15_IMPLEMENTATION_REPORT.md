# OS-14 & OS-15 Implementation Report

Production interstitial + adaptive banner monetization on the existing AdService / AdMob / IAP / entitlement stack. No rewrite of gameplay, theme, saves, package ID, or product IDs.

## Changes

### OS-14 — Interstitial ads
- `InterstitialController` (extends `AdService`): `ensure_loaded()` + `try_show()`; never waits when creative is missing.
- `AdFrequencyPolicy` + `ad_config.tres`: grace **2**, every **3** eligible runs, cooldown **120s**, practice/zen/duel excluded.
- `MonetizationService.show_game_over_interstitial()`: natural game-over only, preloads after init/dismiss/run, sets `owns_remove_ads` via `AdEntitlementPolicy`, continues results on miss/fail.
- Fullscreen coordinator still rejects duplicate concurrent shows; dismiss/fail releases it.
- Audio muted for interstitial/rewarded presentation and restored afterward; timer/input already idle on results.

### OS-15 — Adaptive banners
- `BannerController`: single banner ownership, reserve height before load, collapse on fail/entitlement, hide on background.
- `AdPlacementPolicy`: show on Home / Game Modes / Challenges / Profile; hide Gameplay, Shop, Settings, Results (and pause via gameplay scene).
- `SafeScreen` `BannerSlot` below bottom nav — reserved layout, no jump into content, safe-area margins unchanged.
- `AdMobAdProvider` + Android Kotlin bridge: adaptive anchored banner load/show/hide/destroy (no duplicates).

### Entitlements
- `AdEntitlementPolicy` gates banner + interstitial via `entitlement_remove_ads` (from `onesecond_remove_ads` / `onesecond_supporter_pack`), including `local-profile` offline path.
- Purchase verify / restore / entitlement refresh call `on_entitlements_changed()` so ads drop immediately.
- Rewarded SC amounts and daily limits untouched.

### Compliance / config
- Ads still require UMP consent refresh + audience classification before `can_request_ads()`.
- ATT remains tracked separately (`ConsentService.set_att_authorization`); denial does not block non-tracking ads after consent.
- Dev/debug uses Google test units; production units stay in `ad_config.tres` behind `production_ads_enabled`.
- Unsupported platforms keep `DisabledAdProvider` (fail closed, gameplay continues).

## Architecture map

| Responsibility | Implementation |
| --- | --- |
| AdService | Existing + used by InterstitialController |
| InterstitialController | `services/monetization/interstitial_controller.gd` |
| BannerController | `services/monetization/banner_controller.gd` |
| AdFrequencyPolicy | Extended cadence/cooldown/grace |
| AdPlacementPolicy | Screen allow/deny lists |
| AdEntitlementPolicy | Remove-ads gate |

Central knobs: `data/monetization/ad_config.tres`.

## Tests

`./tests/run.sh` — **all green** (2026-12-03).

Notable:
- `os12_ad_frequency.gd` — updated for OS-14 cadence/cooldown
- `os12_products.gd` — config assertions updated
- `os14_os15_ads.gd` — **40 checks, 0 failures** covering frequency, cooldown, remove-ads, supporter pack, restore path, banner visibility, load failure, duplicate callbacks, not-ready skip, consent lifecycle, offline gameplay

## Device verification checklist

Rebuild/install the Android monetization AAR (`plugins/monetization/android/build_plugin.sh`) before device runs.

1. **UMP**: fresh install shows consent when required; no ad requests before form completion.
2. **Interstitial**: first 2 classic runs clean; 3rd natural game-over shows test interstitial after ~1.2s on results; 120s cooldown; zen/practice never show.
3. **Not ready / fail**: with airplane mode, results flow never stalls.
4. **Banner**: visible on Home, Modes, Challenges, Profile; absent on Gameplay/Pause, Shop, Settings, Results; no layout jump; slot collapses if fill fails.
5. **Remove ads**: buy or restore `onesecond_remove_ads` / supporter pack — banner + interstitial stop immediately; rewarded shop bonus still available.
6. **Background**: send app to background during banner/interstitial — no crash; resume restores menu audio.
7. **iOS**: plugin still unavailable (see `plugins/monetization/ios/README.md`); confirm ATT prompt wiring when the iOS bridge ships; GDScript policies already ready.
8. Flip `production_ads_enabled` / `test_ads_enabled` only with real AdMob units and store listing compliance.

## Intentionally unchanged
Game mechanics, UI theme, local profile schema versioning, package ID, product IDs, rewarded SC amounts and daily caps.
