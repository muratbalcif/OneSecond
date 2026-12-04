# OS-25 — Manual Device Test Plan

All items below are **NOT RUN** in the OS-25 agent session (no physical device / store account attached). Execute before GO.

## Devices

- Android phone + tablet (API covering minSdk and targetSdk used by export)
- iPhone (current shipping iOS) + iPad if Universal Links required

## A. Lifecycle

| # | Scenario | Expect |
|---|---|---|
| A1 | Cold start | No crash; reaches Home/onboarding |
| A2 | Background / foreground mid-gameplay | Timer monotonic; no double submit |
| A3 | Incoming call / screen lock | Pause; resume safe |
| A4 | Airplane mode toggle | Local modes play; online degrades cleanly |
| A5 | Process death + relaunch | Save restored; pending ranked queue recovers |
| A6 | Audio interruption | Music/SFX resume without leak |
| A7 | Low memory | No orphaned gameplay nodes after 20 mode switches |

## B. Push

| # | Scenario | Expect |
|---|---|---|
| B1 | Permission denied | App usable; no crash |
| B2 | Permission granted → token register | Device row + pushEnabled |
| B3 | Token refresh | Updates same device_id |
| B4 | Sign-out | Token cleared server-side |
| B5 | Account switch on same device | Token detached from previous player |
| B6 | Prefs off (duels) | No duel pushes delivered |
| B7 | Quiet hours | Outbox skipped |
| B8 | Each kind once | Friend/duel/daily/season kinds; no duplicates |

## C. Share & deep links

| # | Scenario | Expect |
|---|---|---|
| C1 | Android share friend code | System chooser; OS-XXXXXX intact |
| C2 | iOS share | UIActivity if plugin present; else clipboard |
| C3 | App closed + App Link | Opens correct screen; **no** auto friend accept |
| C4 | App background + link | Navigates without purchase |
| C5 | Malformed / foreign host | Ignored |

## D. IAP (license testers / sandbox)

| # | Scenario | Expect |
|---|---|---|
| D1 | ProductDetails + localized price | Matches Play Console |
| D2 | Purchase remove_ads | Grant then ack; ads stop immediately |
| D3 | Pending / cancel | No grant |
| D4 | Consumable coins | Grant SC once; consume after grant |
| D5 | Restore | Entitlements restored; no duplicate SC |
| D6 | Offline then online | Recovery without double grant |
| D7 | Refund (Play) | RTDN → revoke; ads return if no other remove-ads entitlement |
| D8 | iOS StoreKit | BLOCKED until plugin+server ready |

## E. Ads

| # | Scenario | Expect |
|---|---|---|
| E1 | Gameplay / ranked / daily / duel | No banner/interstitial |
| E2 | Home banner | Shows only without remove-ads |
| E3 | Natural interstitial transition | Never during active timer |
| E4 | First onboarding / first real run | No interrupt |
| E5 | Rewarded incomplete | No SC |
| E6 | Rewarded complete + SSV if enabled | Single credit |
| E7 | Ad load failure | UI continues |

## F. Competitive / social

| # | Scenario | Expect |
|---|---|---|
| F1 | Ranked full run + abandon | RP/ledger correct |
| F2 | Online daily single official attempt | Second blocked |
| F3 | Friends request accept | Presence + boards |
| F4 | Duel invite → complete | Both scores; push if enabled |
| F5 | Season activate (staging) | Ticket binds; soft reset rules |

## Sign-off

Tester: ________  Device: ________  Build: ________  Date: ________  
Result: PASS / FAIL — blockers: ________
