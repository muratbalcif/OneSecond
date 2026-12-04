# OS-17 — Production In-App Purchases

Production IAP on the existing MonetizationService / PurchaseProvider / Shop / Wallet stack. Store verification is owned by **MZG Studio** (`https://api.mzgstudio.com`); Reflex Rush owns wallet + entitlements via an HMAC grant endpoint. No mock success path in production.

## Delivered

| Area | Change |
|------|--------|
| Android Billing 9.1.0 | `PlayBillingBridge.kt` + plugin signals; `supportsStore()=true` |
| GDScript provider | `AndroidPurchaseProvider` (DisabledPurchaseProvider remains fallback) |
| Flow state machine | `DISABLED → CONNECTING → LOADING_PRODUCTS → READY → PURCHASING → PENDING → VERIFYING → GRANT_PENDING → COMPLETED/FAILED` |
| MZG client | `MzgPurchaseClient` → `/api/v1/purchases/verify` (+ poll/restore) |
| Reflex Rush S2S grant | `POST /internal/v1/purchases/grant` with HMAC + idempotent wallet/entitlement TX |
| Shop UI | Cosmetics / SC Packs / Premium; store prices only; Best Value from micros |
| PurchaseSheet | Insufficient SC → balance / need / missing + Get More SC → SC Packs |
| Ads | Existing `entitlement_remove_ads` gate (banner/interstitial off; rewarded opt-in) |
| Sync | Online cosmetic buy → `/shop/purchases`; IAP credit → ledger `iap:<tx>` + wallet reconcile |
| Tests | `tests/os17_purchases.gd` + backend grant tests; `os12_ui` updated for new shop |

## Product IDs (unchanged)

Non-consumable: `onesecond_remove_ads`, `onesecond_premium_themes`, `onesecond_premium_cosmetics`, `onesecond_supporter_pack`  
Consumable SC: 500 / 1500 / 4000 / 10000

## Lifecycle

1. User selects SC/premium → native Play Billing flow  
2. Pending → no reward  
3. Token → MZG verify (Firebase ID token)  
4. MZG → Google verify → outbox grant → Reflex Rush HMAC grant  
5. MZG ack/consume after grant  
6. Client polls grant, applies entitlements / `apply_iap_credit`, refreshes wallet  
7. Unfinished tokens queued in monetization save for next launch  

## Tests run

- Backend: `npm test` — 13 pass (includes grant HMAC / registry)  
- Godot: `os17_purchases`, `os12_purchase_*`, `os12_entitlements`, `os12_products`, `os12_monetization_service`, `os14_os15_ads`, `os16_onboarding`  
- Full `./tests/run.sh` should be re-run locally after AAR rebuild (editor import is slow in CI-like sandboxes)

## Device / Play Console / backend deployment (not done here)

These require physical devices, console access, or production deploy:

1. **Rebuild AAR** — `plugins/monetization/android/build_plugin.sh` then export Android with Billing 9.1.0 deps  
2. **Package ID** — align APK / Play app id with MZG registry (`com.mzglabs.onesecond` vs current export `com.mzglabs.reflexrush`)  
3. **Play Console** — create IAPs with exact product IDs; license testers; RTDN → MZG webhook  
4. **Cloudflare secrets (MZG)** — `FIREBASE_PROJECT_ID`, `PURCHASE_TOKEN_SECRET`, `PURCHASE_GRANT_SECRET`, `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`, `GOOGLE_RTDN_PUSH_SECRET`  
5. **D1 migration** — apply `0002_purchases.sql` on MZG  
6. **Reflex Rush** — set `PURCHASE_GRANT_SECRET`, `FEATURE_PURCHASE_VERIFICATION=true`, run migration `20260304080000_purchase_grant_products`, set MZG `grant_base_url` to this API origin  
7. **Client setting** — `online/mzg_purchase_api_base_url` (default `https://api.mzgstudio.com`)  
8. **Device QA** — connect, localized prices, purchase, cancel, pending, restore, kill during verify, remove-ads ads off, TR/EN strings  

## Explicit non-goals / deferred

- iOS StoreKit 2 native implementation (interface/provider abstraction kept; fail-closed without bridge)  
- Production mock purchase success  
- Changing package ID / product IDs / save schema version in this change set  
