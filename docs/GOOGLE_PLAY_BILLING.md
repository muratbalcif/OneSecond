# Google Play Billing

The intended Android product catalog uses stable IDs in `data/monetization/product_catalog.tres`; localized pricing must come from Play Billing product details. No mock price is shown. Purchases remain disabled until a Godot Android plugin and Google Play Developer API verifier are built and configured.

Verify purchase tokens on a trusted server, bind each token to an authenticated player, make transaction application idempotent, grant only after server confirmation, and acknowledge/consume only after verification. Never trust client price or product metadata.

References: [Play Billing integration](https://developer.android.com/google/play/billing/integrate), [release notes](https://developer.android.com/google/play/billing/release-notes?hl=en).
