# OS-25 — Store Release Checklist

Verify against **current** official Play Console / App Store Connect docs at release time. Do not invent requirement versions.

## Google Play

### Build

- [ ] Signed AAB produced from Godot export
- [ ] Package ID `com.mzglabs.reflexrush` (store app id; product IDs stay `onesecond_*`)
- [ ] Version code / name bumped intentionally
- [ ] Target SDK meets current Play requirement (confirm in console)
- [ ] Native libs include arm64-v8a
- [ ] 16 KB page-size compatibility checked with current Play tooling
- [ ] Play Billing Library **9.1.0** (or newer required) — present in Android plugin gradle
- [ ] Release build has **no** debug menu, test purchase bypass, mock online data, or test AdMob unit IDs

### Console declarations

- [ ] Data Safety form matches SDKs (Firebase Auth, Analytics if any, AdMob, Play Billing)
- [ ] Advertising ID declaration
- [ ] Account deletion URL / in-app path verified
- [ ] Privacy Policy + Terms URLs live and accurate
- [ ] Content rating questionnaire
- [ ] App access instructions for reviewers if online features gated

### Testing

- [ ] Internal testing track uploaded
- [ ] License testers configured
- [ ] Sandbox purchases: buy / restore / refund path observed
- [ ] Ads: production units only on release; mediation/UMP/ATT as applicable

### App Links

- [ ] Host `https://mzgstudio.com/.well-known/assetlinks.json` with **real** SHA-256 from upload key + Play App Signing
- [ ] Paths under `/app/reflex-rush` verified
- [ ] Do not invent fingerprints

## App Store

### Build

- [ ] Bundle ID `com.mzglabs.reflexrush`
- [ ] Signing + provisioning profiles
- [ ] Release archive / TestFlight build
- [ ] Privacy Manifest + Required Reason APIs reviewed
- [ ] ATT prompt copy approved (if tracking)

### IAP (BLOCKER today)

- [ ] StoreKit 2 native plugin binary integrated
- [ ] Server verification via App Store Server API
- [ ] App Store Server Notifications V2 + refund revoke
- [ ] Sandbox purchase / restore / refund tested

Until the IAP block is cleared: **App Store release = NO-GO**.

### Console

- [ ] App Privacy nutrition labels match SDKs
- [ ] Account deletion requirement satisfied
- [ ] Login services / Sign in with Apple rules reviewed if applicable
- [ ] Universal Links AASA published with real `TEAMID.com.mzglabs.reflexrush`

## Shared content

- [ ] Privacy Policy lists AdMob, Firebase, purchase verification, push (when enabled), analytics events (no purchase tokens / PII)
- [ ] Terms cover soft currency, seasons, competitive fairness limitations
- [ ] Feature flags for incomplete online surfaces remain off or gated

## Sign-off

Android internal testing ready: YES / NO  
Android production ready: YES / NO  
iOS TestFlight ready: YES / NO  
iOS production ready: YES / NO  

Blockers: ________________________________
