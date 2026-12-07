# OS-43A — Yetki Matrisi

Kaynak kod: `backend/src/admin/permissions.ts`. Bu tablo koddan üretildi.

`test/os43-admin.test.cjs` iki şeyi doğrular:

- Her uç bir izin tanımlar.
- Hassas izinler dar tutulur.

## Roller

| Kısa | Rol | Amaç |
|---|---|---|
| SA | `SUPER_ADMIN` | Her şey: bayrak/kill switch, istisnai sezon işlemleri, denetim kaydı okuma |
| GA | `GAME_ADMIN` | Sezon, ranked, mini oyun live config, reklam politikası |
| PS | `PLAYER_SUPPORT` | Oyuncu arama ve PII, askıya alma, küçük SC telafisi, kozmetik verme, destek mesajı |
| MOD | `MODERATOR` | Raporlar, itirazlar, kalıcı askıya alma, koşu incelemesi |
| EM | `ECONOMY_MANAGER` | Ekonomi okuma, büyük SC hibesi ve düzeltmesi, katalog fiyatı |
| MM | `MARKETING_MANAGER` | Kampanyalar, reklam politikası |
| AV | `ANALYTICS_VIEWER` | Yalnız okuma (pano, metrikler, sezon ve ranked okuma) |

## Matris

| İzin | SA | GA | PS | MOD | EM | MM | AV |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| `dashboard.read` | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| `players.read` | ✓ | ✓ | ✓ | ✓ | ✓ |  |  |
| `players.pii` | ✓ |  | ✓ |  |  |  |  |
| `players.suspend` | ✓ | ✓ | ✓ | ✓ |  |  |  |
| `players.suspend.permanent` | ✓ |  |  | ✓ |  |  |  |
| `players.sessions.revoke` | ✓ |  | ✓ | ✓ |  |  |  |
| `players.notes` | ✓ | ✓ | ✓ | ✓ |  |  |  |
| `players.deletion.review` | ✓ |  | ✓ |  |  |  |  |
| `economy.read` | ✓ | ✓ | ✓ |  | ✓ |  | ✓ |
| `economy.grant` | ✓ |  | ✓ |  | ✓ |  |  |
| `economy.grant.large` | ✓ |  |  |  | ✓ |  |  |
| `economy.correct` | ✓ |  |  |  | ✓ |  |  |
| `economy.catalog.write` | ✓ |  |  |  | ✓ |  |  |
| `cosmetics.grant` | ✓ |  | ✓ |  | ✓ |  |  |
| `purchases.read` | ✓ |  | ✓ |  | ✓ |  |  |
| `seasons.read` | ✓ | ✓ | ✓ | ✓ | ✓ |  | ✓ |
| `seasons.write` | ✓ | ✓ |  |  |  |  |  |
| `seasons.exceptional` | ✓ |  |  |  |  |  |  |
| `ranked.read` | ✓ | ✓ | ✓ | ✓ |  |  | ✓ |
| `ranked.review` | ✓ | ✓ |  | ✓ |  |  |  |
| `ranked.correct` | ✓ | ✓ |  |  |  |  |  |
| `challenges.read` | ✓ | ✓ | ✓ |  |  |  | ✓ |
| `bots.read` | ✓ | ✓ |  |  |  |  | ✓ |
| `liveconfig.read` | ✓ | ✓ |  |  | ✓ | ✓ | ✓ |
| `liveconfig.minigames.write` | ✓ | ✓ |  |  |  |  |  |
| `liveconfig.ads.write` | ✓ | ✓ |  |  |  | ✓ |  |
| `liveconfig.flags.write` | ✓ |  |  |  |  |  |  |
| `notifications.read` | ✓ |  | ✓ |  |  | ✓ | ✓ |
| `notifications.send` | ✓ |  | ✓ |  |  | ✓ |  |
| `notifications.campaign` | ✓ |  |  |  |  | ✓ |  |
| `moderation.read` | ✓ |  | ✓ | ✓ |  |  |  |
| `moderation.write` | ✓ |  |  | ✓ |  |  |  |
| `analytics.read` | ✓ | ✓ |  |  | ✓ | ✓ | ✓ |
| `audit.read` | ✓ |  |  |  |  |  |  |

## Kurallar

- **Varsayılan ret:** `@RequirePermission` olmayan bir uç `403` döner. Unit test, controller'larda izinsiz uç bırakılmasını engeller.
- **Rol tavanı:** Gateway bir rol beyan eder (`X-Admin-Role`). Rol, anahtarın `ADMIN_API_KEYS` içindeki rol listesinde değilse `403 ADMIN_ROLE_NOT_ALLOWED` döner. Bir anahtara yalnız gerektiği kadar rol verin; örneğin analitik paneli için ayrı bir `ANALYTICS_VIEWER` anahtarı.
- **Servis içi ek kontroller:**
  - Kalıcı askıya alma ve kalıcı askıyı kaldırma: `players.suspend.permanent`.
  - `ADMIN_LARGE_GRANT_SC` (5000) üzerindeki hibe: `economy.grant.large`.
  - Her işlem `ADMIN_MAX_GRANT_SC` (100000) ile sınırlıdır.
  - Negatif düzeltme: `economy.correct`.
  - E-posta ile arama veya e-postayı açık görme: `players.pii`. Diğer rollere e-posta maskeli döner (`a***@alan`).
  - Sezonu `starts_at` öncesi başlatma veya `ends_at` öncesi bitirme: `seasons.exceptional` ve `confirm` = sezon kodu.
  - Live config yazma: `liveconfig.read` artı alanın yazma izni (`minigames` / `ads` / `flags`).
- **Denetim:** Reddedilen her istek `AdminAuditLog` tablosuna `outcome = DENIED` olarak yazılır. Kayıtta aktör, rol, anahtar ve uç bulunur.
- **Gizlilik:** Denetim kayıtlarındaki `token`, `secret`, `password`, `hash`, `receipt`, `credential`, `signature` ve `recovery` alanları `[redacted]` olarak yazılır. E-postalar maskelenir.

## OS-43F.1 additions

| Permission | SA | GA | PS | MOD | EM | MM | AV |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| `bots.write` | ✓ | ✓ |  |  |  |  |  |
| `challenges.write` | ✓ | ✓ |  |  |  |  |  |
| `challenges.rewards.retry` | ✓ |  |  |  | ✓ |  |  |
| `liveconfig.bots.write` | ✓ | ✓ |  |  |  |  |  |
| `liveconfig.ai.write` | ✓ | ✓ |  |  |  |  |  |

`challenges.read` covers template, list, detail and reward preview. Failure inspection and retry share the narrower reward permission. `analytics.read` covers matchmaking metrics.

## OS-43G.1 additions

| Permission | SA | GA | PS | MOD | EM | MM | AV |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| `integrity.read` | ✓ | ✓ |  | ✓ |  |  |  |
| `moderation.warn` | ✓ |  |  | ✓ |  |  |  |

`analytics.read` covers the new aggregate reports. `ranked.review` covers signal decisions. Existing `ranked.correct` owns score invalidation, RP correction and leaderboard refresh. Evidence inspection requires both `moderation.read` and a valid reference on the specific report.

## OS-43E.1 additions

| Permission | SA | GA | PS | MOD | EM | MM | AV |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| `ads.read` | ✓ | ✓ | ✓ |  | ✓ | ✓ |  |
| `liveconfig.notifications.write` | ✓ |  |  |  |  | ✓ |  |
| `liveconfig.templates.write` | ✓ |  |  |  |  | ✓ |  |

`ads.read` covers transactions, SSV failures, reconciliation and compatibility; transactions include player IDs, so `ANALYTICS_VIEWER` is excluded. The ads kill switch reuses `liveconfig.ads.write`. Worker history and the outbox reuse `notifications.read`; outbox retry reuses `notifications.campaign`. Template and policy reads stay under `liveconfig.read` and `notifications.read`.
