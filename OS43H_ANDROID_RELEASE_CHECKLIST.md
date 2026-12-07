# OS‑43H.1 Android release checklist

**Status — blocked on signed bundle and physical-device evidence.**

- [x] Reviewed the Android Godot preset and generated Gradle defaults. Package `com.mzglabs.reflexrush`, version name `1.0.10`, version code `12`, min SDK 24, compile and target SDK 36. The preset includes arm64-v8a and armeabi-v7a, networking, Play Billing and the Gradle build path. Project and iOS short versions now match Android's version name.
- [x] Exported an offline debug APK in a scratch workspace with synthetic Firebase configuration and cached Gradle dependencies. Verified the local debug signature, manifest identity, SDK levels, ARM ABIs and declared networking, billing and notification permissions.
- [ ] Compare code 12 with the highest code already uploaded to Play before signing. Validate the final merged manifest, ABI contents, required permissions, provider metadata, signing fingerprint and installed billing/SSV package identity.
- [ ] Export the release AAB with the existing signing workflow and protected signing credentials. Inspect the artifact with `bundletool validate --bundle=ReflexRush.aab`. Use an isolated internal test track only after release authorization.
- [ ] Run on a representative ARM phone and approved Android versions. Verify cold start, background/foreground, offline cache and rollback, first-run EN/TR, and low-memory resume. Repeat relevant lifecycle flows on a physical iOS test device.
- [ ] Verify consent refusal, Remove Ads, first-games exemption, cooldown and supported rewarded placements with approved test ads. Confirm one SSV credit per legitimate transaction and rejection of repeats and wrong ad units.
- [ ] Verify test-device push permissions, quiet hours, preferences, allowed notification deep links, fresh install/upgrade, invalid token and process restart. Provider acceptance and device receipt must be recorded separately.
- [ ] Test suspension, expiry, session revocation, offline sign-in recovery, presence of the existing season, and server-authoritative challenge and ranked behavior. Keep managed content gated pending client support.
- [ ] Confirm bounded telemetry persistence, offline recovery and account deletion clearing on physical devices. Review gameplay frame-time and memory behavior under event batching.

The audit did not use a release signing key, publish a test-track release or send a live campaign. The debug APK used an isolated debug key and synthetic configuration.
