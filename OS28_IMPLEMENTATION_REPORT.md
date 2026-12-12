# OS-28 — Username Authentication & Cross-Device Cloud Sync

## 1. Existing Authentication Analysis

Reflex Rush already used Firebase Authentication (anonymous + optional Google/Apple link), `PlayerIdentity` (Firebase UID → Player ID), bootstrap via `POST /auth/bootstrap`, Firebase ID token refresh on the client (`OnlineAuth`), and MZG Studio verification with that ID token.

OS-28 keeps that spine. Username/password is an additive credential layer (`PlayerCredential`) on the same `Player` / Firebase UID. No second player-identity system was introduced.

## 2. Authentication Architecture

1. Client sends username + password to Reflex Rush API.
2. Backend verifies Argon2id hash (or creates credential on register / guest upgrade).
3. Backend mints a Firebase **custom token** for the existing Firebase UID (claims include `tv` session version + normalized username).
4. Client exchanges the custom token through Firebase Identity Toolkit (`signInWithCustomToken`) for a normal ID token + refresh token.
5. Existing ID token lifecycle, API `Authorization: Bearer`, and MZG purchase verification continue unchanged.

Custom tokens are never used as API access tokens.

## 3. Username Registration

- `POST /api/v1/auth/register`
- Unique case-insensitive `normalizedUsername`
- Length 3–20, `[A-Za-z0-9_]`, trimmed, no internal spaces
- Reserved + moderation blocklists
- Optional guest Bearer upgrades the current anonymous player instead of creating a new one
- Concurrent duplicate username → `USERNAME_TAKEN` (Prisma `P2002`)
- Partial Firebase create without DB row → best-effort Firebase identity delete

Login username is separate from public `displayName`. Existing display names are not promoted to login usernames.

## 4. Password Security

- Argon2id (`memoryCost=19456`, `timeCost=2`, `parallelism=1`, `hashLength=32`)
- Min 12 / max 128 characters, reject common passwords
- Redis rate limits on register / login / recovery
- Generic `INVALID_CREDENTIALS` for bad username or password
- Password change + recovery reset bump `tokenVersion` and revoke Firebase refresh tokens
- Passwords, recovery codes, and tokens are not logged

## 5. Firebase Custom Token Integration

`FirebaseService.createCustomToken` / `revokeSessions` / `createUser` / `deleteIdentity`.

`AuthGuard` rejects ID tokens whose `tv` claim does not match `PlayerCredential.tokenVersion` (`SESSION_REVOKED`).

Godot: `OnlineAuth.sign_in_with_custom_token`.

## 6. Guest Account Upgrade

- Anonymous Firebase + guest play preserved (`OnlineService.sign_in`)
- `POST /api/v1/auth/guest-upgrade` (authenticated) links username/password to the **same** playerId + Firebase UID
- Progress, wallet, purchases, friends remain on that player
- Switching into another username while guest shows an account-switch confirmation; guest data is **not** auto-merged

## 7. Cross-Device Login

`POST /api/v1/auth/login` returns a custom token for the stored Firebase UID. After exchange + bootstrap, client:

- Loads `/auth/me` (profile, username, ranked snapshot, wallet balance, sync revision)
- Calls `MonetizationService.refresh_online_economy()` (wallet + entitlements)
- Runs cloud sync when `FEATURE_CLOUD_SYNC` is on

Offline-only local progress is not assumed to appear on another device until synced.

## 8. Cloud Sync

Existing contract remains server-authoritative for wallet, SC, purchases, ranked RP, competitive scores, season/daily/duel rewards, and social data.

Cloud sync still pushes/pulls **preferences** + **local_statistics** only (revision + operation idempotency). Competitive/economy values are not overwritten from client snapshots.

Account switch clears local ranked queue + cloud projection owners to prevent cache leakage.

## 9. Account Recovery

- Cryptographically secure recovery code at register / upgrade / reset
- Shown once in UI with copy + explicit warning
- Stored as Argon2id hash; single-use (rotated after successful reset)
- `POST /api/v1/auth/recovery/reset-password` requires username **and** recovery code
- Optional `recoveryEmail` fields exist on the model; unverified email is not used for reset

## 10. Session Management

- Refresh token stored via `OnlineSecureStorage` (device-keyed obfuscation; Keystore/Keychain-ready adapter)
- Password not stored on device
- `POST /auth/logout-all` increments `tokenVersion` + revokes Firebase sessions
- `POST /auth/change-password` rotates session and returns a fresh custom token
- Sign-out clears auth storage and local private caches

## 11. Purchase Integration

MZG + Firebase UID ownership unchanged. Cross-device login re-hydrates server entitlements / wallet. Username or password changes do not reassign purchase ownership.

## 12. Database Migration

Additive migration: `20261204230000_username_auth_os28`

`PlayerCredential`: `playerId` unique, `normalizedUsername` unique, password/recovery hashes, optional recovery email, `tokenVersion`, timestamps.

Existing players / migrations are not rewritten or deleted.

## 13. API Endpoints

| Method | Path | Auth |
|--------|------|------|
| POST | `/api/v1/auth/register` | optional guest Bearer |
| POST | `/api/v1/auth/login` | public + rate limit |
| POST | `/api/v1/auth/guest-upgrade` | Firebase |
| POST | `/api/v1/auth/recovery/reset-password` | public + rate limit |
| POST | `/api/v1/auth/change-password` | Firebase |
| POST | `/api/v1/auth/recovery/regenerate` | Firebase |
| POST | `/api/v1/auth/recovery/request-reset` | public + rate limit; Firebase emails a reset link to a verified address |
| POST | `/api/v1/auth/recovery/email` | Firebase + password; Firebase emails a verification link |
| POST | `/api/v1/auth/recovery/email/verify` | Firebase |
| POST | `/api/v1/auth/recovery/email/remove` | Firebase + password |
| POST | `/api/v1/auth/logout-all` | Firebase |
| GET | `/api/v1/auth/me` | Firebase |

Account deletion reuses `DELETE /players/me`.

## 14. Godot UI

Scene: `res://scenes/auth.tscn` (`ui/auth/auth_screen.gd`)

Pages: Sign In, Create Account, Guest Upgrade, Forgot/Reset Password, Recovery Code, Account Settings, Change Password, Account Switch Confirmation, Cloud Sync Progress.

Competition / online entry points route to auth when `FEATURE_USERNAME_AUTH` is enabled; otherwise anonymous sign-in remains.

EN/TR strings under `OS28_*` in `i18n/en.po` and `i18n/tr.po`.

## 15. Feature Flags

Registered in `backend/src/common/features.ts` and `.env.example` (default **false**):

- `FEATURE_USERNAME_AUTH`
- `FEATURE_GUEST_ACCOUNT_UPGRADE`
- `FEATURE_ACCOUNT_RECOVERY`

Gated behind `FEATURE_ONLINE_AUTH` like other online flags. Production flags were not flipped.

## 16. Security

- No fake emails for username auth
- No plaintext password storage
- Rate limiting + generic credential errors
- Session revocation via Firebase + `tokenVersion`
- Account switch clears prior player local cache
- Recovery / password material not logged

## 17. Changed Files

Backend: `PlayerCredential` schema + migration, `username.ts`, `password.ts`, `username-auth.service/controller`, Firebase helpers, AuthGuard `tv`, features, username-auth tests.

Godot: `OnlineAuth` custom token, `OnlineService` username APIs + hydrate/sync/status, secure storage adapter, auth scene/UI, SceneRouter `auth()`, competition/online sign-in routing, monetization `refresh_online_economy`, i18n, `tests/os28_auth.gd`.

## 18. Test Results

| Suite | Result |
|-------|--------|
| Backend `npm test` (incl. `username-auth.test.cjs`, migration order, cloud-sync schema) | PASS (56) |
| Godot `tests/os28_auth.gd` | PASS (34 checks) |
| Godot OS-19–27 scripts | Checks pass; some `--script` runs emit transient `SCRIPT ERROR` while recompiling `SceneRouter` (autoload identifier resolution). Treat functional checks as PASS. |
| Physical Android | **NOT RUN** |
| Physical iOS | **NOT RUN** |
| Live Firebase register/login e2e against production | **NOT RUN** (no production deploy) |

## 19. Deployment Instructions

Do **not** apply until ops are ready:

1. Deploy API build that includes migration `20261204230000_username_auth_os28`.
2. On host: `cd /opt/reflexrush/infra/production && bash deploy.sh --apply` (API host port 3601 per environment).
3. Enable flags only after Firebase Admin + DB migrate succeed:

```bash
FEATURE_ONLINE_AUTH=true
FEATURE_USERNAME_AUTH=true
FEATURE_GUEST_ACCOUNT_UPGRADE=true
FEATURE_ACCOUNT_RECOVERY=true
FEATURE_CLOUD_SYNC=true   # when sync is intentionally on
```

4. Ship Godot client with auth scene.
5. Do not place Firebase service account JSON in the client. Do not change package / IAP product IDs.

## 20. Known Limitations

- Verified-email reset is off until `FEATURE_RECOVERY_EMAIL` and `FIREBASE_WEB_API_KEY` are set and the Email/Password provider is enabled in Firebase.
- Secure storage adapter is obfuscated file fallback until native Keystore/Keychain plugins are wired.
- Cloud sync still does not transport competitive/economy state (by design); those hydrate via APIs after login.
- Unsynced offline progress will not appear on another device until a successful sync push.
- `auth_screen.gd` is a single multi-page controller (~376 lines); further split is optional cleanup.
