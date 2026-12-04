# Android Monetization Plugin

Godot Android plugin for AdMob (rewarded/interstitial/banner), UMP consent, and Google Play Billing Library **9.1.0**.

- `supportsAds()` / ad APIs — Mobile Ads + UMP
- `supportsStore()` — true when this bridge is packaged
- Billing: connection + auto-reconnect, `ProductDetails` query, one-time offers, purchase flow, pending purchases, restore/query owned, purchase-token forwarding

Build: `./build_plugin.sh` → `addons/onesecond_ads/bin/onesecond-monetization-release.aar`.

Acknowledge/consume stay on MZG Studio after server grant; the native layer does not finish purchases locally.
