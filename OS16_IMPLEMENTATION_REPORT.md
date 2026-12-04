# OS-16 Implementation Report

Interactive onboarding redesign on the existing tutorial route, wallet, settings, mini-game registry, and localization stack. Package ID, Product IDs, and player save versioning are unchanged.

## Flow

1. **Welcome** — `app_icon` logo, short slogan, primary CTA (`ONBOARD_START`), Skip.
2. **Interactive tutorial** — registry games `odd_shape` → `color_choice` → `tap_target` with fixed seeds, retry on miss/timeout, timer arms only after first input, no score/high-score writes.
3. **Speed selection** — Relaxed 5s / Balanced 3s (default) / Extreme 1s via `SettingsService.set_round_duration`; Settings still keeps the full 1–5s ladder.
4. **Completion** — one-time **+100 SC** through `CosmeticService.earn("onboarding_welcome_bonus", …)` (idempotent ledger id); primary CTA starts Classic.

## Lifecycle

| Case | Behavior |
| --- | --- |
| First launch | Bootstrap → tutorial when `onboarding_complete` is false |
| Interrupted | `onboarding_step` persisted; resume on next open |
| Skip | Completes onboarding, **no** 100 SC reward |
| Settings → Tutorial | Replay mode; no reward; Skip returns to menu |
| Existing profiles | Still marked complete on load (pre-tutorial migration preserved) |
| Ads | Forced banner/interstitial suppressed until onboarding completes and through the first Classic run launched from the CTA (`suppress_ads_for_first_run`) |
| Consent / account / notifications | Unchanged — not prompted by onboarding |

## Key files

- `ui/tutorial_screen.gd` — 4-step flow UI
- `ui/onboarding/tutorial_challenge_runner.gd` — mini-game host
- `services/save_store.gd` — `onboarding_step`, `suppress_ads_for_first_run`
- `services/settings_service.gd` — `grant_onboarding_reward()`
- `services/monetization/monetization_service.gd` — onboarding ad suppression
- `i18n/en.po`, `i18n/tr.po` — OS-16 strings

## Tests

`./tests/run.sh` — **all green** (2026-12-03).

- `tests/os16_onboarding.gd` — **41 checks, 0 failures** (speed persistence, one-time reward, interrupted resume, existing-player migration, ad suppression, localization, tutorial retry host)
- `tests/os06_ui.gd` — updated for Skip-based replay

## Device checklist

1. Fresh install → Welcome → shape/color/tap challenges → speed → +100 SC → Classic starts; no ads during onboarding/first run.
2. Kill app mid-speed step → relaunch resumes at speed.
3. Skip from Welcome → menu, no +100 SC, starter 200 SC grant still present if applicable.
4. Settings → Tutorial replay → no second +100 SC.
5. EN/TR copy matches reference screenshots.
6. Accessibility: high contrast / reduced motion still apply via SafeScreen theme.
