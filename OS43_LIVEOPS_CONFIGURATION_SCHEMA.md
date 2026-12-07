# OS-43A — Live Ops Yapılandırma Şeması

Kaynak kod: `backend/src/admin/live-config.ts` (saf doğrulama) ve `live-config.service.ts` (sürümleme). Live config **veridir, kod değildir**: hiçbir alanda betik, URL veya ifade kabul edilmez. Bilinmeyen her alan reddedilir.

## Yaşam döngüsü

```
POST /admin/config/{domain}/drafts            → DRAFT  (vN)
GET  /admin/config/{domain}/{vN}/preview      → { valid, errors[], changes[] }  (yayındaki sürüme göre fark)
POST /admin/config/{domain}/{vN}/publish      → vN PUBLISHED, önceki yayın SUPERSEDED
POST /admin/config/{domain}/rollback          → eski içerikle YENİ sürüm (vN+1) oluşturulur ve yayınlanır; hiçbir sürüm yeniden yazılmaz
POST /admin/config/{domain}/{vN}/discard      → DISCARDED
GET  /admin/config/{domain}                   → geçmiş (son 100) ve current_version
```

- **Kaynak:** Doğruluk kaynağı PostgreSQL'deki `LiveConfigVersion` tablosudur. Her API örneği önbelleğini 30 sn'de bir yeniler; yayın yapan örnek kendi önbelleğini anında yeniler.
- **Yazma kilidi:** Aynı alana aynı anda tek yazıcı yazar. Bunu `pg_advisory_xact_lock(hashtext('os43:liveconfig:<alan>'))` sağlar.
- **Yayın kontrolü:** Yayın anında doğrulama yeniden çalışır. Geçersiz taslak `422 CONFIG_INVALID` döner.
- **Denetim:** Taslak, yayın, geri alma ve silme işlemlerinin her biri, önceki ve sonraki içerikle birlikte denetim kaydına yazılır.
- **İstemci sürümü:** `min_client_version` (`MAJOR.MINOR.PATCH`) bilgi amaçlıdır ve `GET /config` ile istemciye iletilir.

İstemciler yayındaki değeri `GET /api/v1/config` ile görür:

```json
{ "features": { "FEATURE_PUSH_NOTIFICATIONS": true, "…": false },
  "live": { "minigames": { "version": 4, "payload": { "games": {} }, "min_client_version": null, "published_at": "…" },
            "ads": { "version": 7, "payload": { "interstitial_min_interval_seconds": 300 }, "…": "…" } } }
```

`flags` alanı `live` içinde gösterilmez; etkisi `features` değerlerine zaten yansımıştır.

## Alan: `minigames` (yazma izni `liveconfig.minigames.write`)

```json
{ "games": {
    "tap_target": { "enabled": true, "weight": 60, "modes": ["classic", "zen"], "min_difficulty": 1, "max_difficulty": 8,
                    "round_durations_ms": [1000, 2000], "tutorial_key": "OS30_TUT_TAP", "guide_key": "OS30_GUIDE_TAP",
                    "min_client_version": "1.4.0" } } }
```

| Alan | Kural |
|---|---|
| anahtar | `data/game_rules.tres` içindeki 30 kayıtlı kimlikten biri. Liste unit testte dosyayla karşılaştırılır. |
| `enabled` | boolean |
| `weight` | 0–100 tamsayı (0 = seçilmez) |
| `modes` | `classic`, `survival`, `zen`, `focus`, `marathon`, `practice` alt kümesi |
| `min_difficulty` ≤ `max_difficulty` | 1–10 |
| `round_durations_ms` | `[1000, 2000, 3000, 4000, 5000]` alt kümesi, boş olamaz |
| `tutorial_key`, `guide_key` | `^[A-Z0-9_]{3,64}$` (yalnız çeviri anahtarı, serbest metin değil) |
| `min_client_version` | `MAJOR.MINOR.PATCH` |

**Boş katalog koruması:** Her casual modda en az 4 oynanabilir oyun kalmalıdır. Aksi halde `EMPTY_CATALOG:<mod>` hatası döner.

**Rekabet modları etkilenmez.** Ranked, düello, resmi günlük meydan okuma ve AI Battle imzalı `RANKED_CATALOG` ile deterministik seed kullanır. Live config bunlara ulaşmaz; yayın sırasında süren rekabetçi koşular değişmez.

> **Engel:** Godot istemcisi `live.minigames` değerini **henüz okumuyor**. Sunucu doğruluyor ve yayınlıyor, ancak oyun içi etki için istemci entegrasyonu gerekir (bkz. rapor).

## Alan: `ads` (yazma izni `liveconfig.ads.write`)

Uzaktan politika, OS-39'da gönderilen `ad_config.tres` tabanından **yalnız daha sıkı** olabilir:

| Alan | Taban | Kural |
|---|---|---|
| `interstitial_min_completed_runs` | 3 | ≥ taban |
| `interstitial_every_n_completed_runs` | 3 | ≥ taban |
| `interstitial_min_interval_seconds` | 120 | ≥ taban |
| `first_session_grace_runs` | 2 | ≥ taban |
| `rewarded_cooldown_seconds` | 60 | ≥ taban |
| `interstitial_max_per_session` | 4 | 0…taban |
| `interstitial_max_per_day` | 12 | 0…taban |
| `rewarded_max_per_day` | 8 | 0…taban |
| `banner_enabled`, `interstitial_enabled`, `rewarded_continue`, `rewarded_double_score`, `shop_bonus`, `daily_bonus` | — | boolean (yalnız kapatma anlamlıdır) |
| `rewarded_daily_limits` | sunucu kuralı | `{ <ödül tipi>: 0…min(kural.perDay, 5) }`. **Sunucuda uygulanır:** SSV ödül sayacı bu değeri kullanır. |
| `placements` | — | `menu_banner`, `result_interstitial`, `result_continue`, `result_double_score`, `shop_bonus`, `daily_bonus` alt kümesi. Ranked, düello ve tur ortası yerleşimler tanımlı değildir. |

Ödüllü reklam tutarları (SC miktarı) yalnız deploy ile değişir.

> **Engel:** `rewarded_daily_limits` dışındaki alanlar istemci tarafında uygulanır; Godot istemcisi `live.ads` değerini henüz okumuyor.

## Alan: `flags` (yazma izni `liveconfig.flags.write`, yalnız SUPER_ADMIN)

```json
{ "disabled": ["FEATURE_NOTIFICATION_CAMPAIGNS", "FEATURE_PUSH_NOTIFICATIONS", "FEATURE_NOTIFICATION_RETENTION"] }
```

- Bu alan **yalnız kapatabilir (kill switch).** Etkin değer `env bayrağı && !disabled` olarak hesaplanır; env'de kapalı bir özellik buradan açılamaz.
- **Yalnız deploy ile değişen bayraklar** listeye eklenemez: `FEATURE_ONLINE_AUTH`, `FEATURE_ADMIN_API`, `FEATURE_AI_RANKED_MATCHES`. Eklenirse `FLAG_NOT_RUNTIME_SAFE` döner.
- **Bağımlılıklar:** Bir ön koşul bayrağı kapatılırken ona bağlı ve şu an açık olan bayraklar da listede olmalıdır. Aksi halde `FLAG_DEPENDENCY:<bağımlı>_REQUIRES_<ön koşul>` döner.

| Bağımlı | Ön koşul |
|---|---|
| `FEATURE_COSMETIC_SHOP` | `FEATURE_SOFT_CURRENCY` |
| `FEATURE_COSMETIC_BUNDLES` | `FEATURE_COSMETIC_SHOP` |
| `FEATURE_ADMOB_SSV` | `FEATURE_SOFT_CURRENCY` |
| `FEATURE_REWARDED_CONTINUE`, `FEATURE_REWARDED_DOUBLE_SCORE` | `FEATURE_REWARDED_ADS` |
| `FEATURE_SEASONS` | `FEATURE_RANKED_PLAY` |
| `FEATURE_BOT_LEADERBOARDS`, `FEATURE_BOT_DYNAMIC_SCORES` | `FEATURE_BOT_PLAYERS` |
| `FEATURE_AI_MATCHMAKING_FALLBACK` | `FEATURE_QUICK_MATCH` |
| `FEATURE_NOTIFICATION_CAMPAIGNS`, `FEATURE_NOTIFICATION_RETENTION` | `FEATURE_PUSH_NOTIFICATIONS` |

**Bildirim kill switch'i:** `POST /admin/notifications/kill-switch {active, reason}` (`notifications.campaign`) push bayrağını ve ona bağlı bayrakları tek yayında `flags` alanına ekler veya çıkarır. Etki en geç 30 sn içinde tüm örneklere yayılır.

## Sezon kuralları (`CompetitiveSeason.rulesConfig`)

Taslak veya planlanmış sezonda `rules` alanıyla verilir. ACTIVE sezonda değiştirilemez (`SEASON_FROZEN`).

```json
{ "min_verified_matches": 10, "reset_factor": 0.6,
  "rewards": { "bronze": { "sc": 50, "cosmetics": [] }, "silver": { "sc": 100, "cosmetics": ["season_02_badge_silver"] }, "…": {} } }
```

| Alan | Kural |
|---|---|
| `min_verified_matches` | 1–200 |
| `reset_factor` | 0–1 |
| `rewards` | **Her lig** için `{sc: 0–10000, cosmetics: en çok 5 kimlik ^[a-z0-9_]{3,64}$}` |

`rulesConfig` boşsa `season-config.ts` varsayılanları geçerlidir; bu, mevcut sezonların davranışının değişmediği anlamına gelir. Uygunluk, ödül ve RP sıfırlama hesaplarının hepsi sezonun kendi kurallarını kullanır.

## Değişmeyenler (yalnız deploy)

- Ekonomi ödül miktarları: günlük meydan okuma SC'si, seri kilometre taşları, düello ödülleri, ödüllü reklam SC'si.
- Bildirim şablonları; EN/TR metinler kodda sürümlüdür.
- Bildirim sıklık sınırları ve sessiz saatler (`NOTIFICATION_*`).
- `ADMIN_*` sınırları.

## OS-43F.1 runtime domains

`live.bots` and `live.ai` in `GET /api/v1/config` use the existing envelope (`version`, `payload`, `min_client_version`, `published_at`). Version 0 uses deployment defaults. Rollback republishes previous data with a new version. Unknown fields are rejected.

| Domain | Fields |
|---|---|
| `bots` switches | `enabled`, `leaderboards`, `dynamic_scores`, `auto_reduction` (booleans) |
| `bots` sizing | `target` and `leaderboard_target` integers 0–500, `score_interval_minutes` integer 1–1440 |
| `bots` distribution | Integer percentage for each of BEGINNER, AMATEUR, INTERMEDIATE, PROFESSIONAL and ELITE, summing to 100. Used for provisioning. |
| `ai` switches | `quick_match`, `ai_battle`, `adaptive_difficulty`, `fallback` (booleans) |
| `ai` timing | `timeout_seconds` and `fallback_seconds` must be supplied together if changed, integers 5–120, fallback at or below timeout. `rounds` is an integer 3–10. |
| `ai` presets | `default_difficulty` and optional `presets` keyed by easy, normal, hard, expert or legendary. Each preset has ordered pairs `reaction_ms` (integers 130–2500) and `accuracy` (0.1–0.99). |
| `ai` catalog | `categories` is a nonempty unique subset of reaction, color, shape, logic and direction. It selects only server-supported games. |

Feature switches are subject to environment flags and dependency restrictions. Deployment owns authentication, secrets and the feature environment ceiling. `FEATURE_AI_RANKED_MATCHES` is permanently false. Shipped clients retain the fixed battle recipe. Clients that implement the variable recipe opt in with `ai_policy_version: 1` and a compatible `client_version`; they use the returned `round_manifest`. Tickets and sessions keep the policy captured at admission. Bot settings apply to subsequent inventory and score reconciliation.

## OS-43E.1 domains and ads additions

`notifications` and `templates` use the same versioned lifecycle (draft, preview, publish, history, rollback) but are server-side only: they are **not** part of `GET /api/v1/config`. Unknown fields are rejected.

| Domain | Field | Rule |
|---|---|---|
| `ads` | `rewarded_amounts` | Object keyed by `shop_bonus` or `daily_bonus`; integer from 1 up to the reviewed server payout (25 and 50). Lowers the SSV payout; it can never raise it. |
| `ads` | `kill_switch` | Boolean set by `POST /admin/ads/kill-switch` together with every surface off and `placements: []`. |
| `notifications` | `max_daily_reminders` | Integer 0–10. The worker uses the lower of this and `NOTIFICATION_MAX_DAILY_REMINDERS`. |
| `notifications` | `max_weekly_engagement` | Integer 0–50. Lower of this and `NOTIFICATION_MAX_WEEKLY_ENGAGEMENT`. |
| `notifications` | `min_interval_hours` | Integer 1–168. Higher of this and `NOTIFICATION_MIN_REMINDER_INTERVAL_HOURS`. |
| `notifications` | `automations` | Object of `{TYPE: boolean}` for automated catalog types (all except `CAMPAIGN_ANNOUNCEMENT` and `SUPPORT_MESSAGE`). `false` pauses that automation: queued rows finish as `SKIPPED / AUTOMATION_DISABLED`. Covers daily rewards, daily and weekly challenges, friend requests, duel invitations and reminders, season start and ending, season rewards and the `RETENTION_DAY_*` inactivity reminders. |
| `templates` | `overrides` | Object of `{TYPE: {en, tr}}` for the same automated types. Both locales are required, 1–160 characters each. Only placeholders already present in that type's code template are allowed (for example `{league}` for `RANK_PROMOTION`). Text containing `http:`, `https:`, `://`, `www.`, `<`, `>` or control characters is rejected. Destination, deep link, category and TTL stay fixed in `catalog.ts`. |

Quiet hours, retention stage timing and the worker interval remain deployment settings (`NOTIFICATION_*`). A published policy can only tighten frequency, never loosen it. The notification kill switch (`flags`) still overrides everything.
