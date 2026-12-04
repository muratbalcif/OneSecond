# OS-21 — Online Daily Challenges & Daily Leaderboards

## 1. Executive summary

Online Daily Challenges now run on the **OS-20.1 catalog v2** competitive engine: shared UTC seed, 10 distinct mini-games, one official attempt per day, unlimited practice (no board/rewards), SC completion + streak milestone grants via the existing wallet ledger, and per-challenge score leaderboards. Ranked RP is untouched. Production was **not** deployed; feature flags were **not** flipped.

## 2. Existing infrastructure analysis

Reused:

- Competitive tickets / begin / evidence / submit / abandon / network grace (`competition.service.ts`)
- Catalog v2 SHA-256 contracts (`catalog.ts` ↔ `RankedCatalog`)
- `DailyCompetitionCompletion` first-of-day gate
- Score partitions + Redis leaderboard invalidation
- Currency wallet + `CurrencyTransaction` idempotent ledger
- Competition Hub daily module slot + `FEATURE_ONLINE_DAILY_CHALLENGES`

Replaced / upgraded:

- Legacy tap-only daily `v1` issue path → forced **v2 / 3000 ms / catalog** for new tickets
- Thin `/challenges/daily` stub → full daily service (lazy idempotent generation, `/me`, `/history`)
- Online daily lobby → dedicated dashboard / result screens

## 3. Implemented features

- UTC 00:00 daily challenge with idempotent `OnlineDailyChallenge` row (unique `utcDate`)
- Shared seed + identical 10-round order for all players
- Official participation consumed on **begin** (not ticket issue)
- Practice via `category_id=practice` (separate partition, no SC, no completion row)
- Server-authoritative score validation (catalog replay)
- Completion reward **50 SC** + streak milestones **3/7/14/30 → 50/150/300/750 SC**
- Online streak (`current`, `longest`, `lastUtcDate`) independent of local daily streak
- Daily leaderboards by challenge partition (global / country / friends-ready)
- Ad suppression on daily gameplay / dashboard / result

## 4. Daily challenge lifecycle

| Challenge status | Meaning |
|---|---|
| `UPCOMING` | Before UTC day start |
| `ACTIVE` | Current UTC day |
| `COMPLETED` / `ARCHIVED` | Past day (lazy archive of yesterday) |

| Player participation | Meaning |
|---|---|
| `NOT_STARTED` | No official start (or RELEASED after cancel/server restore) |
| `IN_PROGRESS` | Official begin consumed |
| `VERIFIED` | Accepted official completion |
| `ABANDONED` | Intentional leave after begin (no new official right) |
| `EXPIRED` | Ticket expired without completion |
| `PENDING_VERIFICATION` / `REJECTED` | Mapped via competitive run receipt statuses |

Generation: lazy `ensureToday()` + unique PK race-safe create. Cron optional; not required.

## 5. Participation rules

- Ticket issue alone does **not** consume the official right
- PENDING cancel / leave before begin → right restored (no attempt lock)
- Begin → `OnlineDailyAttempt.status=STARTED`
- Network abandon → grace resume (OS-20.1); slot stays started
- `server_error` abandon → attempt `RELEASED` (right restored, idempotent)
- Intentional abandon after begin → `ABANDONED` (no second official)
- No ad/SC purchase for a second official attempt
- Midnight: tickets remain valid until their 30‑minute TTL and score the **challenge_id day** partition; new UTC day uses a new challenge id

## 6. Reward configuration

Central file: `backend/src/challenges/daily-rewards.ts`

| Event | SC | Ledger id |
|---|---|---|
| Verified completion | 50 | `daily:{utcDate}:completion` |
| Streak 3 | 50 | `daily:milestone:streak:3` |
| Streak 7 | 150 | `daily:milestone:streak:7` |
| Streak 14 | 300 | `daily:milestone:streak:14` |
| Streak 30 | 750 | `daily:milestone:streak:30` |

Milestones claim once per player lifetime (ledger uniqueness). Practice grants nothing. Client never grants SC. Placement rewards scaffold left for later (no top-10 payouts in OS-21).

## 7. Streak rules

- Backend UTC challenge date only (`lastUtcDate` consecutive with `previousUtcDate`)
- Local login / local daily streaks unchanged
- Gap day resets current streak to 1 on next completion

## 8. API endpoints

| Method | Path | Notes |
|---|---|---|
| GET | `/challenges/daily` | Today manifest + rounds |
| GET | `/challenges/daily/me` | Participation, streak, rewards, participants |
| GET | `/challenges/daily/history` | Verified days |
| GET | `/challenges/daily/:id/leaderboard` | Alias |
| GET | `/challenges/:id` | Historical / today by id |
| GET | `/challenges/:id/leaderboard` | Partition board |
| POST | `/competitive-runs/start\|:id/begin\|evidence\|submit\|abandon` | Reused |

Responses include `server_time` and `next_reset_at` / `ends_at`.

## 9. Database changes

Additive migration `20261204160000_online_daily_os21`:

- `OnlineDailyChallenge`
- `OnlineDailyAttempt`
- `OnlineDailyStreak`
- Nullable enrichment columns on `DailyCompetitionCompletion`

No rewrites of prior migrations.

## 10. Changed files (high level)

**Backend:** `rules.ts`, `competition.service.ts`, `competition.controller.ts`, `competition.module.ts`, `challenges/*`, `leaderboards.dto.ts`, prisma models + migration, tests  
**Godot:** `ranked_ticket.gd`, `ranked_screen.gd`, `daily_dashboard_screen.gd`, `daily_result_screen.gd`, scenes, `scene_router.gd`, hub, ads, i18n, `tests/os21_daily.gd`

## 11. UI screens

- Competition Hub → Daily module → **Daily Dashboard**
- Gameplay: OS-20.1 `ranked_screen` catalog path + begin/abandon
- **Daily Result**: verified score, stats, SC, streak (no RP)
- Completed state: score + leaderboard CTA; Practice remains available

## 12. Security limitations

Server validation proves challenge consistency, not human authorship. Practice partitions are isolated but clients could still play them for training. Flag-off leaves local daily intact.

## 13. Test results

| Suite | Result |
|---|---|
| Backend unit (`npm test`) | **27/27 pass** |
| Isolated PostgreSQL e2e | **6/6 pass** (daily + OS-19/20 regression) |
| Fresh / upgrade migrations | **pass** (9 migrations) |
| Godot OS-19 / OS-20 / OS-20.1 / OS-21 | **pass** |

## 14. Regression results

- Ranked RP / abandon path green
- Classic competitive score boards green
- Local daily progression not wired into online streak
- Friends / Duels / Seasons flags untouched

## 15. Deployment commands (not executed)

```bash
cd /opt/reflexrush/infra/production
bash deploy.sh --apply
curl -fsS https://reflexrush-api.mzgstudio.com/api/v1/health/ready
```

Feature flag activation (manual, after health check):

```bash
# In production Compose env for the API service:
FEATURE_ONLINE_AUTH=true
FEATURE_ONLINE_DAILY_CHALLENGES=true
FEATURE_GLOBAL_LEADERBOARDS=true
FEATURE_COUNTRY_LEADERBOARDS=true
# Then re-apply compose / restart API container via deploy.sh
```

Host port **3601**. API `https://reflexrush-api.mzgstudio.com/api/v1`.

## 16. Known limitations

- Historical `v1` tap-only daily boards remain readable via old partitions; new play is v2-only
- Friends scope depends on OS-22 social graph quality
- No placement/top-N SC rewards yet (config-ready later)
- Full `./tests/run.sh` smoke can hang on editor import in some headless environments; targeted OS scripts are authoritative here

## 17. OS-22 Friends preparation

- Leaderboard `scope=friends` already accepted for daily partitions
- Hub Friends module remains feature-gated
- Next: deepen friend graph UX without conflating online daily streaks or RankedRating
