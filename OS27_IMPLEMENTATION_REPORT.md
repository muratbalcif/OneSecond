# OS-27 Implementation Report — Game Result Redesign, Rewarded Continue & Double Score

## 1. Executive Summary

OS-27 redesigns the local Game Over / result screen into a compact neon arcade layout and adds two optional rewarded placements:

- `game_over_continue` — resume the same local session from the current raw score (once per session)
- `game_over_double_score` — display a 2× rewarded score while preserving raw performance for records / achievements

Competitive online modes remain excluded. Progression finalization is deferred while continue/double are still available so XP / missions / achievements are not double-granted.

## 2. Existing Result Screen Analysis

Before OS-27:

- `MenuScreen._build_game_over()` built a tall hero + 2×2 stats + restart actions
- `GameplayScreen._finish()` flushed progression and recorded the run **before** opening results
- Interstitial could fire after first presentation
- No continue/revive path; `GameState.GAME_OVER` was terminal

## 3. UI Redesign

New layout helper: `ui/result/game_result_layout.gd`

Order:

1. Result hero (record / game over, score, reason, mode · duration, best line)
2. Three equal stats (highest level, longest streak, avg reaction)
3. Compact rewards row (XP / missions / achievements when non-zero)
4. Rewarded actions (continue / double) when eligible
5. Play Again (primary)
6. Change Mode / Main Menu
7. Existing bottom navigation via `SafeScreen`

## 4. Rewarded Continue

- Placement: `game_over_continue`
- Reward type: `game_over_continue` (amount `1`, no SC grant)
- Modes: classic, survival, extreme, category_master
- Blocked: zen, marathon, ranked / duel / daily / practice / seasonal competitive
- Survival restores **1 life** after a successful reward
- Same `session_id` is retained; streak is **not** artificially restored after a wrong answer

## 5. Gameplay State Restoration

`ResultSession` + `ResultSessionService` capture score, difficulty, lives, settled rounds, performance export, and progression baseline. After a granted continue ad, `SceneRouter.play` resumes with `GameController.begin(..., resume)` applying state before the next challenge prepares (countdown then play).

## 6. Rewarded Double Score

- Placement: `game_over_double_score`
- `raw_score` immutable; `rewarded_score = raw_score * 2`
- Personal best / achievements / leaderboard-eligible recording use **raw_score**
- XP / SC are not doubled by the ad
- After double score, continue is locked and the session finalizes

## 7. Session Lifecycle

Provisional path while continue or double remains available → finalize on Play Again / Menu / Change Mode / double grant / second death without offers.

Persist path: `user://result-session-v1.json` for crash-safe provisional state.

## 8. Score Integrity

| Field | Source |
|---|---|
| Display score | `rewarded_score` when multiplier &gt; 1 |
| Personal best | `raw_score` |
| Achievements / run completion score | `raw_score` |
| Stats (level / streak / reaction) | unchanged by ads |

## 9. Reward Deduplication

- `RUN_COMPLETED` is deferred until finalize (`GameController.emit_run_completed_if_needed` / `ResultSessionService._emit_run_completed`)
- Event id remains `run:{session_id}:completion`
- Round progression still flushes during play; resume keeps the original progression baseline for delta UI

## 10. AdMob Integration

Uses existing `RewardedAdService` + `AdMobAdProvider.rewards_by_placement` map. Grant handler acknowledges continue/double without SC; `ResultSessionService` applies gameplay effects on `reward_finished`.

## 11. Advertisement Frequency Policy

Interstitial after any rewarded ad requires **max(120s, interstitial_min_interval_seconds)**. Interstitial also waits until the result session is finalized (`note_result_finalized`).

## 12. Feature Flags

| Flag | Where |
|---|---|
| `AdConfig.feature_rewarded_continue` / `feature_rewarded_double_score` | Local resource (default true in project `ad_config.tres`) |
| `FEATURE_REWARDED_CONTINUE` / `FEATURE_REWARDED_DOUBLE_SCORE` | Backend `features.ts` (ops must enable; not flipped by this change) |
| Depends on | `rewarded_enabled` and online `FEATURE_REWARDED_ADS` when online is configured |

Production activation: enable backend features + ensure AdMob rewarded unit serves these placements; do not rely on local-only flags for store builds that pull remote config.

## 13. Changed Files

- `core/result_session.gd` (new)
- `core/game_controller.gd`
- `core/monetization/ad_config.gd`
- `data/monetization/ad_config.tres`
- `services/result_session_service.gd` (new, autoload)
- `services/monetization/monetization_service.gd`
- `services/monetization/rewarded_ad_service.gd`
- `services/monetization/ad_frequency_policy.gd`
- `services/online/online_service.gd` (`has_feature`)
- `ui/gameplay_screen.gd`
- `ui/menu_screen.gd`
- `ui/result/game_result_layout.gd` (new)
- `backend/src/common/features.ts`
- `docs/AD_PLACEMENTS.md`
- `i18n/en.po`, `i18n/tr.po`
- `tests/os27_result_session.gd`, `tests/run.sh`
- `project.godot` (autoload)

## 14. Localization

OS27_* keys added for EN/TR (New Record, Watch Ad & Continue / Double Score, unavailable, stats, navigation, score breakdown).

## 15. Test Results

| Suite | Result |
|---|---|
| `tests/os27_result_session.gd` | 45 checks, 0 failures |
| `tests/os12_ad_frequency.gd` | PASS |
| `tests/os25_ads_placement.gd` | PASS |

## 16. Regression Results

- Competitive interstitial / banner hide list unchanged for ranked/daily/duels/seasons
- Shop bonus rewarded path untouched
- Remove Ads still blocks forced interstitial/banner; optional rewarded continue/double remain user-initiated

## 17. Physical Device Test Status

**NOT RUN** in this delivery for live AdMob fill / reward / dismiss ordering. Sideload APK verification recommended before store push.

## 18. Known Limitations

- Mock/disabled providers return “Ad Unavailable” until a rewarded ad is ready
- Marathon explicitly excluded (no timer extension advantage)
- Double score is display + local finalize only; never submitted as competitive verified score
- Full UI matrix (all phone sizes) covered by responsive containers; dedicated visual snapshot tests not added

## 19. Production Activation Instructions

1. Confirm AdMob rewarded unit IDs already configured in `ad_config.tres`
2. Enable `FEATURE_REWARDED_ADS`, `FEATURE_REWARDED_CONTINUE`, `FEATURE_REWARDED_DOUBLE_SCORE` on the API `/config` feature map when ready
3. Ship client build that includes OS-27
4. Verify on device: classic continue → second death → double score → finalize; ranked never shows CTAs
5. Confirm interstitial does not appear during provisional results or immediately after rewarded ads
