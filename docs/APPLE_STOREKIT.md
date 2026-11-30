# Apple StoreKit

StoreKit 2 transaction verification and restore are not wired into the game. Any future implementation must send the signed transaction JWS to the backend, validate it with Apple, use App Store Server Notifications for revocations/refunds, and only grant server-confirmed entitlements. Client-only receipt state is not an authority.

References: [StoreKit Transaction](https://developer.apple.com/documentation/storekit/transaction?changes=_1), [receipt validation guidance](https://developer.apple.com/documentation/storekit/validating-receipts-with-the-app-store).
