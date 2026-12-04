# Google Play Billing

Android uses **Play Billing Library 9.1.0** via `OneSecondMonetization` (`PlayBillingBridge`).

- Localized prices come only from `ProductDetails` (no mock/hardcoded TRY/USD).
- `supportsStore()` is true only when the native AAR bridge is present.
- Purchase tokens are forwarded to **MZG Studio** (`POST /api/v1/purchases/verify`) with the Firebase ID token.
- Acknowledge/consume are performed by MZG after the Reflex Rush grant succeeds — not by the client.
- See `OS17_IMPLEMENTATION_REPORT.md` and mzgstudio `PURCHASE_API_CONTRACT.md`.

References: [Play Billing integration](https://developer.android.com/google/play/billing/integrate), [release notes](https://developer.android.com/google/play/billing/release-notes).
