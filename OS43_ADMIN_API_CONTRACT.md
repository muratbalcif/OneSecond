# OS-43A — Yönetim API Sözleşmesi

Tarih: 2026-12-06. Makine tarafından okunur sözleşme: `OS43_ADMIN_OPENAPI.json` (OpenAPI 3, 95 işlem, her işlemde `x-permission` ve `x-roles`).

## Kapsam

- Taban yol: `/api/v1/admin`.
- İstemci: **yalnız MZG Studio gateway'i** (sunucudan sunucuya). Oyun istemcisi bu uçları çağırmaz. Firebase token'ı kabul edilmez.
- Bayrak: `FEATURE_ADMIN_API` (varsayılan `false`). Kapalıyken her uç `404 FEATURE_DISABLED` döner.
- `ADMIN_API_KEYS` boşsa her uç `503 ADMIN_AUTH_UNAVAILABLE` döner.

## Kimlik doğrulama (HMAC-SHA256)

Her istekte şu başlıklar zorunludur:

| Başlık | Biçim |
|---|---|
| `X-Admin-Key-Id` | `^[a-z0-9][a-z0-9_-]{2,31}$` — `ADMIN_API_KEYS` içindeki anahtar kimliği |
| `X-Admin-Timestamp` | Unix saniye (10 hane). Sunucu saatinden en fazla ±300 s farklı olabilir. |
| `X-Admin-Nonce` | `^[A-Za-z0-9_-]{16,64}$`, her istek için yeni. Tekrar kullanımı `401 ADMIN_REPLAY`. |
| `X-Admin-Actor` | Studio kullanıcısının kimliği, `^[A-Za-z0-9@._:-]{3,64}$`. Denetim kaydına yazılır. |
| `X-Admin-Role` | 7 rolden biri. Anahtarın izin verdiği rollerden olmalı. |
| `X-Admin-Signature` | 64 karakter hex HMAC. |
| `Idempotency-Key` | POST/PATCH için zorunlu, 8–96 karakter. |

İmzalanan metin (satır sonu `\n`, sonda satır sonu yok):

```
RRADMIN1
{X-Admin-Timestamp}
{X-Admin-Nonce}
{HTTP METHOD, büyük harf}
{yol + sorgu dizesi, istekte gönderildiği gibi; örn. /api/v1/admin/players?q=OS-ABC234}
{gövdenin ham baytlarının sha256 hex'i; gövde yoksa boş dizenin sha256'sı}
{X-Admin-Actor}
{X-Admin-Role}
```

`signature = hex(HMAC_SHA256(secret, metin))`. Sunucu karşılaştırmayı sabit zamanlı yapar (`timingSafeEqual`). Gövde, JSON ayrıştırılmadan önceki ham baytlar üzerinden doğrulanır; bu yüzden gateway imzaladığı baytları aynen göndermelidir.

### Örnek (Node.js, gizli anahtar örnek değerdir)

```js
const crypto = require('node:crypto');
const secret = process.env.MZG_ADMIN_SECRET;            // ADMIN_API_KEYS'teki gizli anahtar; asla loglanmaz
const body = JSON.stringify({ amount: 250, kind: 'GRANT', reason: 'Ticket #4821 telafi' });
const path = '/api/v1/admin/players/6f1c9d2e-0000-4000-8000-000000000001/wallet-adjustments';
const ts = String(Math.floor(Date.now() / 1000));
const nonce = crypto.randomBytes(16).toString('base64url');
const actor = 'studio:u_1042', role = 'PLAYER_SUPPORT';
const text = ['RRADMIN1', ts, nonce, 'POST', path, crypto.createHash('sha256').update(body).digest('hex'), actor, role].join('\n');
const signature = crypto.createHmac('sha256', secret).update(text).digest('hex');
await fetch('https://api.example.com' + path, { method: 'POST', body, headers: {
  'content-type': 'application/json', 'X-Admin-Key-Id': 'mzg-prod-2026a', 'X-Admin-Timestamp': ts, 'X-Admin-Nonce': nonce,
  'X-Admin-Actor': actor, 'X-Admin-Role': role, 'X-Admin-Signature': signature, 'Idempotency-Key': 'tkt-4821-grant-1' } });
```

### Anahtar rotasyonu

`ADMIN_API_KEYS` virgülle ayrılmış birden çok anahtar alır: `keyId:secret:ROL|ROL`. Rotasyon adımları:

1. Yeni kimlikle (örn. `mzg-prod-2026b`) ikinci anahtarı ekleyip deploy edin.
2. Gateway'i yeni anahtara geçirin.
3. Eski anahtarı kaldırıp deploy edin.

Gizli anahtar en az 32 karakterdir. `PURCHASE_GRANT_SECRET` ile aynı olmamalıdır.

## Yetkilendirme

Her uç tek bir izin ister. İzin tanımlanmamış bir uç varsa varsayılan olarak reddedilir. Rol, anahtarın rolleriyle sınırlıdır. Matris için `OS43_ADMIN_PERMISSION_MATRIX.md` dosyasına bakın.

Reddedilen istek `403 ADMIN_PERMISSION_DENIED` döner ve denetim kaydına `ACCESS_DENIED` / `DENIED` olarak yazılır.

Bazı işlemler servis içinde ek izin ister:

- Kalıcı askıya alma: `players.suspend.permanent`.
- `ADMIN_LARGE_GRANT_SC` üzerindeki SC: `economy.grant.large`.
- Düzeltme (negatif SC): `economy.correct`.
- E-posta ile arama ve görüntüleme: `players.pii`.
- Sezonu erken başlatma veya bitirme: `seasons.exceptional`.
- Live config yazma: alana özel `liveconfig.<alan>.write`.

## İdempotency

- POST ve PATCH isteklerinde `Idempotency-Key` zorunludur. Anahtar kimliği başına 24 saat saklanır.
- Aynı anahtar ve aynı istek gelirse kayıtlı yanıt döner; `Idempotent-Replay: true` başlığı eklenir.
- Aynı anahtarla farklı bir istek gelirse `422 IDEMPOTENCY_KEY_REUSED` döner.
- İlk istek sürerken aynı anahtar gelirse `409 IDEMPOTENCY_IN_PROGRESS` döner.
- Hata alan istekte anahtar serbest kalır ve yeniden denenebilir.
- Cüzdan işlemleri ayrıca `admin:{keyId}:{Idempotency-Key}` defter kimliğiyle kalıcı olarak tekilleştirilir; 24 saatten sonra bile çift yazmaz.

## Hız sınırı

Redis üzerinden `{keyId}:{actor}` başına dakikada `ADMIN_RATE_LIMIT_PER_MINUTE` istek (varsayılan 300). Aşımda `429 RATE_LIMITED` döner.

## Hata zarfı

```json
{ "error": { "code": "ADMIN_PERMISSION_DENIED", "message": "The administrative role lacks this permission.", "requestId": "…" } }
```

| Kod | HTTP | Anlam |
|---|---|---|
| `ADMIN_SIGNATURE_INVALID` | 401 | Başlık eksik veya hatalı, bilinmeyen anahtar ya da imza uyuşmuyor |
| `ADMIN_TIMESTAMP_INVALID` | 401 | ±300 s dışında |
| `ADMIN_REPLAY` | 401 | Nonce daha önce kullanıldı |
| `ADMIN_ROLE_NOT_ALLOWED` | 403 | Anahtar bu rolü taşıyamaz |
| `ADMIN_PERMISSION_DENIED` | 403 | Rolün izni yok |
| `ADMIN_AUTH_UNAVAILABLE` | 503 | `ADMIN_API_KEYS` boş |
| `IDEMPOTENCY_KEY_REQUIRED` | 400 | Mutasyonda anahtar yok |
| `IDEMPOTENCY_KEY_REUSED` / `IDEMPOTENCY_IN_PROGRESS` | 422 / 409 | Bkz. İdempotency |
| `INVALID_REQUEST` / `INVALID_ID` | 400 | DTO doğrulaması (bilinmeyen alanlar reddedilir) |
| `INSUFFICIENT_BALANCE` | 409 | Düzeltme bakiyeyi negatife düşürür |
| `CONFIG_INVALID` | 422 | Yayınlanan taslak doğrulamayı geçemedi |
| `CONFIRMATION_REQUIRED` | 400 | `confirm` alanı sezon kodu veya kampanya adıyla eşleşmiyor |
| `SEASON_FROZEN`, `SEASON_STARTED`, `SEASON_HAS_HISTORY` | 409 | Sezon durum kuralları |
| `REVOKE_UNSUPPORTED_GUEST` | 409 | Misafir hesabın oturumları iptal edilemez (askıya alın) |
| `NOT_A_TEST_PLAYER` | 403 | Kampanya testi yalnız `ADMIN_TEST_PLAYER_IDS` oyuncularına gider |
| `PLAYER_SUSPENDED` | 403 | (Oyuncu API'si) askıdaki hesap giriş yapamaz veya API kullanamaz |

## Uç listesi

| Yöntem | Yol (`/api/v1` sonrası) | İzin |
|---|---|---|
| GET | `/admin/me/permissions` | dashboard.read |
| GET | `/admin/dashboard` | dashboard.read |
| GET | `/admin/health` | dashboard.read |
| GET | `/admin/audit` | audit.read |
| GET | `/admin/players` | players.read |
| GET | `/admin/players/deletion-requests` | players.deletion.review |
| GET | `/admin/players/{id}` | players.read |
| GET | `/admin/players/{id}/{section}` | players.read |
| POST | `/admin/players/{id}/suspend` | players.suspend |
| POST | `/admin/players/{id}/unsuspend` | players.suspend |
| POST | `/admin/players/{id}/revoke-sessions` | players.sessions.revoke |
| POST | `/admin/players/{id}/wallet-adjustments` | economy.grant |
| POST | `/admin/players/{id}/cosmetics/grant` | cosmetics.grant |
| POST | `/admin/players/{id}/cosmetics/revoke` | cosmetics.grant |
| POST | `/admin/players/{id}/messages` | notifications.send |
| POST | `/admin/players/{id}/notes` | players.notes |
| POST | `/admin/players/{id}/rp-corrections` | ranked.correct |
| POST | `/admin/players/{id}/deletion-review` | players.deletion.review |
| GET | `/admin/seasons` | seasons.read |
| POST | `/admin/seasons` | seasons.write |
| GET | `/admin/seasons/{id}` | seasons.read |
| PATCH | `/admin/seasons/{id}` | seasons.write |
| GET | `/admin/seasons/{id}/reward-preview` | seasons.read |
| GET | `/admin/seasons/{id}/reward-failures` | seasons.read |
| GET | `/admin/seasons/{id}/leaderboard` | ranked.read |
| POST | `/admin/seasons/{id}/duplicate` | seasons.write |
| POST | `/admin/seasons/{id}/schedule` | seasons.write |
| POST | `/admin/seasons/{id}/start` | seasons.write |
| POST | `/admin/seasons/{id}/cancel` | seasons.write |
| POST | `/admin/seasons/{id}/finalize` | seasons.write |
| POST | `/admin/seasons/{id}/retry-rewards` | seasons.write |
| POST | `/admin/seasons/{id}/retry-finalization` | seasons.write |
| POST | `/admin/seasons/{id}/archive` | seasons.write |
| GET | `/admin/ranked` | ranked.read |
| GET | `/admin/leaderboards/global` | ranked.read |
| POST | `/admin/leaderboards/refresh` | ranked.correct |
| GET | `/admin/runs` | ranked.read |
| GET | `/admin/runs/{id}` | ranked.read |
| POST | `/admin/runs/{id}/review` | ranked.review |
| POST | `/admin/runs/{id}/invalidate` | ranked.correct |
| GET | `/admin/challenges/daily` | challenges.read |
| GET | `/admin/challenges/daily/preview` | challenges.read |
| GET | `/admin/bots` | bots.read |
| GET | `/admin/bots/list` | bots.read |
| GET | `/admin/bots/{id}` | bots.read |
| GET | `/admin/minigames/metrics` | analytics.read |
| GET | `/admin/config/{domain}` | liveconfig.read |
| GET | `/admin/config/{domain}/{version}/preview` | liveconfig.read |
| POST | `/admin/config/{domain}/drafts` | liveconfig.read |
| POST | `/admin/config/{domain}/{version}/publish` | liveconfig.read |
| POST | `/admin/config/{domain}/rollback` | liveconfig.read |
| POST | `/admin/config/{domain}/{version}/discard` | liveconfig.read |
| GET | `/admin/economy` | economy.read |
| GET | `/admin/economy/transactions` | economy.read |
| GET | `/admin/economy/cosmetics` | economy.read |
| PATCH | `/admin/economy/cosmetics/{id}` | economy.catalog.write |
| GET | `/admin/purchases` | purchases.read |
| GET | `/admin/purchases/reconciliation` | purchases.read |
| GET | `/admin/purchases/{id}` | purchases.read |
| GET | `/admin/ads/metrics` | analytics.read |
| GET | `/admin/notifications/settings` | notifications.read |
| GET | `/admin/notifications/templates` | notifications.read |
| POST | `/admin/notifications/kill-switch` | notifications.campaign |
| GET | `/admin/notifications/campaigns` | notifications.read |
| POST | `/admin/notifications/campaigns` | notifications.campaign |
| GET | `/admin/notifications/campaigns/{id}/preview` | notifications.read |
| GET | `/admin/notifications/metrics` | analytics.read |
| POST | `/admin/notifications/campaigns/{id}/test` | notifications.campaign |
| POST | `/admin/notifications/campaigns/{id}/status` | notifications.campaign |
| GET | `/admin/moderation/reports` | moderation.read |
| GET | `/admin/moderation/reports/{id}` | moderation.read |
| PATCH | `/admin/moderation/reports/{id}` | moderation.write |
| POST | `/admin/moderation/reports/{id}/notes` | moderation.write |
| GET | `/admin/moderation/appeals` | moderation.read |
| POST | `/admin/moderation/suspensions/{id}/appeal` | moderation.write |
| POST | `/admin/moderation/suspensions/{id}/appeal-decision` | players.suspend |

## Ölçüm etiketleri

Panodaki her metrik şu yapıdadır:

```
{ value, status: measured | estimated | unavailable, source, note? }
```

- **measured:** Doğrudan sunucu kaydından gelir (örn. kayıt sayısı, satın alma sayısı).
- **estimated:** Vekil veriden hesaplanır. DAU/WAU/MAU, ranked koşu, eşleşme bileti, giriş zamanı ve bildirim etkileşim olaylarının birleşiminden türetilir. Oturum süresi ve tam aktivite bilinmez.
- **unavailable:** Sunucuda veri yoktur. Oturum sayısı, reklam gösterimi ve reklam geliri bu gruptadır; bu değerler AdMob konsolundan okunur.

Tarih aralığı en fazla 92 gündür. `tz` IANA adı olmalıdır. Sorgular `statement_timeout = 8s` ile sınırlıdır.

## Örnek yanıtlar (temizlenmiş)

`GET /admin/me/permissions`:

```json
{ "actor_id": "studio:u_1042", "role": "PLAYER_SUPPORT", "key_id": "mzg-prod-2026a",
  "permissions": ["dashboard.read", "players.read", "players.pii", "players.suspend", "…"] }
```

`POST /admin/players/{id}/wallet-adjustments` (`{"amount":250,"kind":"GRANT","reason":"Ticket #4821 telafi"}`):

```json
{ "duplicate": false, "balance": 1450,
  "transaction": { "id": "admin:mzg-prod-2026a:tkt-4821-grant-1", "transactionType": "CREDIT", "amount": 250, "sourceType": "ADMIN_GRANT" } }
```

`POST /admin/config/ads/{version}/publish` (`{"reason":"Interstitial sıklığını azalt"}`):

```json
{ "previous": { "domain": "ads", "version": 3, "status": "SUPERSEDED" },
  "published": { "domain": "ads", "version": 4, "status": "PUBLISHED", "payload": { "interstitial_min_interval_seconds": 300 }, "publishedBy": "studio:u_7" } }
```

`GET /admin/dashboard` (kısaltılmış):

```json
{ "range": { "from": "2026-11-29T00:00:00.000Z", "to": "2026-12-06T00:00:00.000Z", "tz": "Europe/Istanbul" },
  "players": { "total": { "value": 18234, "status": "measured", "source": "Player (not deleting)" } },
  "activity": { "dau": { "value": 2311, "status": "estimated", "source": "activity union", "note": "…" },
                "active_sessions": { "value": null, "status": "unavailable", "source": "none", "note": "The client does not report sessions to the server." } } }
```

## OS-43F.1 — Bot, AI and managed challenge operations

All paths below are relative to `/api/v1/admin`. Mutations require the existing RRADMIN1 authentication, a reason (3–500 characters) and an `Idempotency-Key`. Existing bot reads and legacy daily and weekly reads retain their paths.

| Method and path | Permission | Input or result |
|---|---|---|
| POST `/bots/{id}/status` | `bots.write` | `{status, reason}`; status is ACTIVE, INACTIVE or RETIRED. Retirement is permanent. |
| GET `/matchmaking/metrics` | `analytics.read` | `days` 1–90 (default 7). Counts real and AI session kinds and AI difficulties. Matched search milliseconds and fallback rate cover versioned tickets. |
| GET `/challenges/templates` | `challenges.read` | Reusable rule presets. |
| GET `/challenges/managed` | `challenges.read` | UUID `cursor`, `limit` 1–100 (default 25); `items`, `next_cursor`. |
| POST `/challenges/managed` | `challenges.write` | `{definition, reason}`; creates version 1 in DRAFT. |
| GET `/challenges/managed/{id}` | `challenges.read` | Challenge, up to 50 recent revisions, measured participation, run outcomes and reward states. |
| PATCH `/challenges/managed/{id}` | `challenges.write` | `{definition, reason}`; replaces a draft with a new revision. |
| GET `/challenges/managed/{id}/reward-preview` | `challenges.read` | SC and cosmetics per qualifying completion and ceiling on SC exposure. Exact eligible audience is unavailable. |
| GET `/challenges/managed/{id}/reward-failures` | `challenges.rewards.retry` | UUID player `cursor`, fixed page size of 50. |
| POST `/challenges/managed/{id}/duplicate` | `challenges.write` | `{definition: {title, starts_at, ends_at}, reason}`; copies kind and rules to a new draft. |
| POST `/challenges/managed/{id}/status` | `challenges.write` | `{status, reason}`; commands are SCHEDULED, CANCELLED and ARCHIVED. |
| POST `/challenges/managed/{id}/retry-reward` | `challenges.rewards.retry` | `{player_id, reason}`; queues a failed grant. |

Configuration history, drafts, preview, publish, discard and rollback accept the new `bots` and `ai` domains. Writes require the corresponding domain permission. See [configuration keys](OS43_LIVEOPS_CONFIGURATION_SCHEMA.md) and the [managed definition contract](OS43F_CHALLENGE_CONFIGURATION_SCHEMA.md).

## OS-43G.1 analytics, moderation and integrity

Paths below are relative to `/api/v1/admin`. All writes use RRADMIN1, idempotency and an audit reason. See [analytics semantics](OS43G_ANALYTICS_EVENT_SCHEMA.md) and [moderation policy](OS43G_MODERATION_POLICY.md).

| Method and path | Permission | Purpose |
|---|---|---|
| GET `/analytics/overview` | `analytics.read` | Client aggregates and separate server ledger metrics. |
| GET `/analytics/minigames` | `analytics.read` | Per-game outcomes, percentiles, repetition, difficulty and advisory recommendations. |
| GET `/integrity/signals` | `integrity.read` | Recent signals with optional code, review status, date window and cursor. |
| POST `/integrity/signals/{id}/review` | `ranked.review` | Signal code, CLEAR or CONFIRM, and reason. The path ID identifies a run. |
| GET `/integrity/reward-activity` | `integrity.read` | Groups repeated verified ad reward limit refusals. |
| GET `/moderation/reports/{id}/evidence/{type}/{entityId}` | `moderation.read` | Scoped inspection of a linked RUN, DUEL, NOTE or MESSAGE. |
| POST `/moderation/reports/{id}/warnings` | `moderation.warn` | Localized inbox warning and requested push; `confirm` must be the report ID. |

The existing report list supports `priority`. Report closure requires a short resolution code and report-ID confirmation. Reopening also requires confirmation. Report notes and appeal intake require a reason. Appeal decisions require the suspension ID in `confirm`. Permanent suspensions require the player ID in `confirm`. Existing run details return chunk evidence only to integrity readers and omit signing seed and submission keys. Exact key shapes and enums are in the OpenAPI file. Client telemetry is accepted separately on `POST /api/v1/analytics/events`.

## OS-43E.1 advertisement and notification operations

Paths below are relative to `/api/v1/admin`. Writes use RRADMIN1, an `Idempotency-Key` and an audit reason. All additions are new routes or new optional values, so existing MZG Studio gateway calls are unchanged.

| Method and path | Permission | Purpose |
|---|---|---|
| GET `/ads/transactions` | `ads.read` | Verified SSV rewards. Filters: `status` (GRANTED, LIMIT_REACHED, PENDING), `reward_type`, `player_id`, `request_id` (also matches the provider transaction ID), UUID `cursor`, `limit` 1–100. Duplicate callbacks are answered from the existing row and are never stored twice. |
| GET `/ads/ssv-failures` | `ads.read` | `days` 1–90. Rejected callbacks by error code (measured from this release onwards) and accepted outcomes by status. |
| GET `/ads/reconciliation` | `ads.read` | Last 30 days: `granted_without_ledger`, `ledger_without_grant` and `consistent`. Both lists are expected to be empty. |
| GET `/ads/compatibility` | `ads.read` | Published ads version, `min_client_version`, kill-switch state and 30-day device counts by platform and app version. `applied_by_clients` is `unavailable` because clients do not report the version they applied. |
| POST `/ads/kill-switch` | `liveconfig.ads.write` | `{active, reason}`. On publishes a new `ads` version with every client surface off and `kill_switch: true`, keeping other settings. Off restores the most recent version without the kill switch. Repeating the current state returns `changed: false`. AdMob SSV keeps accepting callbacks so ads already watched still pay out. |
| GET `/notifications/worker-runs` | `notifications.read` | `limit` 1–60. Worker ticks that processed rows or failed: counts, hook errors and the error name. Idle ticks are not stored. 30-day history. |
| GET `/notifications/outbox` | `notifications.read` | Retry and dead-letter inspection. `status` (default DEAD), `kind`, `campaign_id`, cursor. Returns delivery metadata and status counts, never payload text or device tokens. |
| POST `/notifications/outbox/{id}/retry` | `notifications.campaign` | `{reason}`. Moves one unexpired DEAD or BLOCKED row back to PENDING with zero attempts. Preferences, quiet hours and frequency caps still apply at dispatch. Otherwise `409 OUTBOX_NOT_RETRYABLE`. |

Changed behaviour:

- `POST /notifications/campaigns/{id}/status` also accepts `EXPIRED` from SCHEDULED, ACTIVE, PAUSED or COMPLETED. Like cancellation, pending rows stop (`lastError = CAMPAIGN_EXPIRED`), but the state stays distinct for reporting.
- `GET /notifications/templates` now returns `editable: true`, the published template and policy versions, each type's `variables`, `override` and `automation_enabled`.
- `GET /notifications/settings` returns `live_policy`.
- Configuration history, drafts, preview, publish, discard and rollback accept the new `notifications` and `templates` domains. See [configuration keys](OS43_LIVEOPS_CONFIGURATION_SCHEMA.md).
