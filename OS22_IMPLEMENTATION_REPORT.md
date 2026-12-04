# OS-22 — Friends & Social System

## 1. Executive Summary

Production Friends & Social is complete on top of the existing OS-10 social stack (no duplicate friendship/duel models). Players keep stable `OS-XXXXXX` friend codes, can search/add/accept/decline/cancel/remove/block, manage privacy, share Redis presence with accepted friends, view public profiles, and use player-scoped friends leaderboards (score / RP / daily). Competition Hub and Profile/menu entry points open a dedicated Friends Dashboard. EN/TR localization is in place. Additive migration `20261204180000_friends_os22` ships privacy columns + in-app `SocialNotification`. Production was **not** deployed; `FEATURE_FRIENDS` was **not** flipped.

## 2. Existing Infrastructure Analysis

Reused (extended, not replaced):

- `FriendRequest` / `Friendship` / `PlayerBlock` / `PlayerReport` / `Duel*` Prisma models
- `SocialService` + `FriendsController` / `DuelsController`
- Player `publicCode` generation (`OS-` + Crockford alphabet, unique, collision retry on create)
- Moderation block/report endpoints
- Leaderboard `scope=friends` SQL filters (score + RP)
- Feature policy `FEATURE_FRIENDS`
- Competition Hub friends module slot
- Online account privacy toggles (`publicProfile`, `friendRequests`, `duelInvites`)

Added:

- Redis presence service (heartbeat / TTL / privacy-safe UNKNOWN fallback)
- Enriched friends list (league, RP, level, presence, sort)
- Search, code, privacy, notifications, public-profile, block-list APIs
- Friends Dashboard Godot scene + hub badges
- Friends leaderboard cache versioning per player
- Social notification dedupe table

## 3. Implemented Features

- Stable friend codes + copy/share
- Exact code search + exact display-name search (case-insensitive)
- Friend request lifecycle with cross-request auto-accept
- Remove friend, block/unblock (clears friendship + pending requests)
- Decline cooldown (24h), outgoing pending cap (20), daily request cap (30), max friends (100)
- Privacy: friend requests, online status, country, public stats
- Redis presence ONLINE / OFFLINE / IN_GAME / UNKNOWN
- Public profile with ranked public stats + friendship actions (Duels Coming Soon)
- Friends leaderboards for competitive score, ranked RP, online daily
- In-app notifications for request + accept (deduped; no fake push)
- Competition Hub friend/request counts
- EN/TR strings for dashboard, presence, privacy, errors

## 4. Architecture

```
Godot Friends Dashboard / Hub
        │  Firebase Bearer
        ▼
Nest Friends / Social / Presence / Players controllers
        │
   SocialService ── PresenceService (Redis TTL)
        │
   Prisma (Friendship, FriendRequest, Block, Report, SocialNotification, RankedRating)
        │
   LeaderboardService (scope=friends + os:lb:ver:friends:{playerId})
```

Identity always comes from the verified Firebase token (`AuthGuard`). Client-supplied acting `playerId` is never trusted.

## 5. Friend Code Strategy

| Rule | Implementation |
|---|---|
| Format | `OS-[A-HJ-NP-Z2-9]{6}` (existing alphabet; no I/O/0/1) |
| Mock `RR-…` | Not used — kept repo `OS-` contract for back-compat |
| Generation | Cryptographic `randomInt` on bootstrap create |
| Uniqueness | DB unique on `Player.publicCode` + create retry |
| Stability | Stored once; never rotated on login |
| Search | Case-insensitive exact match via uppercase normalize |
| Exposure | Codes only; never Firebase UID / internal UUID in share UX |

## 6. Friendship Lifecycle

Domain statuses returned to clients: `NONE`, `PENDING_INCOMING`, `PENDING_OUTGOING`, `FRIENDS`, `BLOCKED`.

- Self-add rejected
- Duplicate pending returns existing row
- Cross-request while pending → deterministic accept inside serializable transaction
- Accept creates canonical `Friendship(lowId, highId)` + marks request `ACCEPTED` in one transaction
- Decline → `DECLINED` + 24h cooldown for the pair
- Cancel → sender-only `CANCELLED`
- Remove deletes friendship; new friendship requires a new request
- Block upserts block, deletes friendship, cancels pending requests/duels

## 7. Privacy & Security

| Control | Behavior |
|---|---|
| `allow_friend_requests` | Target must allow invites |
| `show_online_status` | Hidden friends appear OFFLINE (no leak via sort/API) |
| `show_country` / `show_public_statistics` | Omitted from public payloads when false |
| `public_profile` | Required for search/profile lookup |
| Rate limits | Search 20/min; reports 6/min; daily invite budget in Redis |
| Reports | Category + detail + `reviewStatus=PENDING`; 24h duplicate suppressed |
| Moderation | Existing admin hide/list; **no auto-ban** (manual review required) |

No chat, DM, photo, or location sharing.

## 8. Presence Architecture

- Key: `os:presence:{playerId}`
- Heartbeat: client every 30s while foreground + authenticated + `FEATURE_FRIENDS`
- TTL: 90s
- Shared only with accepted friends and only if target allows reveal
- Redis failure → `UNKNOWN` (safe degrade; no Postgres writes)
- App pause / focus-out stops heartbeat timer

Polling only; WebSocket not required for OS-22.

## 9. API Endpoints

Private endpoints require Firebase auth.

| Method | Path | Notes |
|---|---|---|
| GET | `/api/v1/friends` | `?sort=online\|rp\|level\|alpha` |
| GET | `/api/v1/friends/me/code` | Share payload |
| GET | `/api/v1/friends/summary` | Hub badges + OS-23 duel contract |
| GET | `/api/v1/friends/search?q=` | Code or display name |
| GET | `/api/v1/friends/requests[/incoming\|/outgoing]` | Pending |
| POST | `/api/v1/friends/requests` | `{ publicCode }` |
| POST | `/api/v1/friends/requests/:id/accept\|decline` | Recipient |
| DELETE | `/api/v1/friends/requests/:id` | Cancel outgoing |
| DELETE | `/api/v1/friends/:playerId` | Unfriend |
| GET | `/api/v1/friends/blocked` | Block list |
| POST | `/api/v1/friends/block` | `{ playerId }` |
| DELETE | `/api/v1/friends/block/:playerId` | Unblock |
| GET/POST | `/api/v1/friends/notifications[/read]` | In-app |
| GET/PATCH | `/api/v1/social/privacy` | Preferences |
| POST | `/api/v1/presence/heartbeat` | `{ status }` |
| GET | `/api/v1/players/:id/public-profile` | Enriched public card |
| GET | `/api/v1/players/me/blocks` | Alias for blocked list |
| *existing* | `/api/v1/players/:id/block\|report` | Moderation |

Duels controllers unchanged (still gated by `FEATURE_DUELS`).

## 10. Database Changes

Additive migration: `backend/prisma/migrations/20261204180000_friends_os22/migration.sql`

- `PlayerProfile.showOnlineStatus` / `showCountry` / `showPublicStats` (defaults true)
- `SocialNotification` (`playerId`, `kind`, `dedupeKey`, `payload`, `readAt`) with unique `(playerId, kind, dedupeKey)`
- `PlayerReport.reviewStatus` default `PENDING`

Existing friendship uniqueness / pairKey constraints preserved.

## 11. Changed Files

Backend:

- `backend/prisma/schema.prisma`
- `backend/prisma/migrations/20261204180000_friends_os22/migration.sql`
- `backend/src/social/social.service.ts`
- `backend/src/social/social.module.ts`
- `backend/src/social/presence.service.ts`
- `backend/src/social/social-limits.ts`
- `backend/src/leaderboards/leaderboards.service.ts`
- `backend/src/moderation/moderation.module.ts`
- `backend/src/players/players.service.ts`
- `backend/test/friends.test.cjs`
- `backend/test/social-sync.e2e.cjs`
- `backend/test/migration-order.test.cjs`

Godot / i18n:

- `ui/competition/friends_dashboard_screen.gd`
- `scenes/friends_dashboard.tscn`
- `ui/competition/competition_hub_screen.gd`
- `ui/competition/leaderboard_screen.gd`
- `ui/competition/daily_dashboard_screen.gd`
- `ui/online/online_screen.gd`
- `ui/menu_screen.gd`
- `services/scene_router.gd`
- `services/online/online_service.gd`
- `i18n/en.po`, `i18n/tr.po`
- `tests/os22_friends.gd`, `tests/run.sh`

## 12. UI Screens

| Screen | Location |
|---|---|
| Friends Dashboard | `scenes/friends_dashboard.tscn` — code, copy/share, tabs (friends/requests/leaderboard/privacy), add/search, profile |
| Competition Hub | Friends module shows friend + pending counts |
| Leaderboards | `friends` scope chip; daily mode filter for online daily boards |
| Menu / Profile online | Routes to Friends Dashboard when `FEATURE_FRIENDS` |
| Legacy online friends | Still present; `SceneRouter.online(&"friends")` redirects to dashboard |

Duels CTA on public profile is **Coming Soon** until OS-23.

## 13. Feature Flags

| Flag | OS-22 use |
|---|---|
| `FEATURE_ONLINE_AUTH` | Required for social session |
| `FEATURE_FRIENDS` | Gates all friends/social/presence endpoints + UI |
| `FEATURE_GLOBAL_LEADERBOARDS` / `FEATURE_COUNTRY_LEADERBOARDS` | Unchanged |
| `FEATURE_RANKED_PLAY` | RP board + RP stats |
| `FEATURE_ONLINE_DAILY_CHALLENGES` | Daily friends board mode |
| `FEATURE_DUELS` / `FEATURE_SEASONS` | **Untouched** |

Production flags were not changed in this delivery.

## 14. Test Results

### Backend unit (`npm test`)

31/31 passed, including:

- Friend limits policy
- Presence TTL / privacy / Redis-down UNKNOWN
- Friends cache invalidation
- Migration order includes `20261204180000_friends_os22`
- OS-19–21 competition/ranked/daily unit suites

### Isolated E2E (`backend/test/run-isolated.sh`)

6/6 passed, including upgraded `social-sync.e2e.cjs`:

- Cross-request race → accept
- Unauthorized accept rejection
- Friend code + search + privacy-hidden presence
- Block clears friendship / blocks duels
- Cloud sync idempotency regression

### Godot

- `tests/os22_friends.gd` — 19 checks, 0 failures
- `tests/os19_competition.gd` — 20 checks, 0 failures
- `tests/os20_ranked.gd` — 18 checks, 0 failures
- `tests/os21_daily.gd` — 16 checks, 0 failures

Full `./tests/run.sh` suite was not re-run end-to-end in this session (historically long); targeted OS-19–22 scripts above passed.

## 15. Regression Results

| Area | Result |
|---|---|
| OS-19 leaderboards | Pass (Godot script + LB friends chip additive) |
| OS-20 / 20.1 ranked | Pass (unit + e2e ranked begin/abandon) |
| OS-21 daily | Pass (Godot + e2e daily) |
| Cloud sync | Pass (social-sync e2e) |
| Duels feature flag | Untouched / still gated |
| Wallet / cosmetics / IAP / ads | Not modified |

## 16. Deployment Commands

**Do not run against production from this delivery.** When ready on the Docker Compose host:

```bash
cd /opt/reflexrush/infra/production
bash deploy.sh --apply
```

Activate friends only after migrate + smoke:

```bash
# example env toggle inside production compose secrets/config — do not commit
FEATURE_FRIENDS=true
# keep FEATURE_DUELS / FEATURE_SEASONS unchanged
```

Migrate (container/app):

```bash
cd /opt/reflexrush/infra/production   # or app container
npx prisma migrate deploy --schema prisma
```

Host API remains port **3601**. Preserve Dockerfile non-root `node` user + file permissions. Do not switch to systemd/host npm. Do not edit production `.env` / secrets from the agent workspace.

## 17. Known Limitations

- Friend codes remain `OS-…` (not marketing mock `RR-…`) for API/DB compatibility
- Native OS share sheet not wired; share copies share text to clipboard
- Presence is poll/heartbeat based (no WebSocket fan-out)
- Push (FCM/APNs) not implemented — in-app notifications only
- Report review is manual (`reviewStatus=PENDING`); no auto-ban
- Profile frames / titles / public achievements not yet first-class cosmetic fields on public profile payload
- Full Godot `./tests/run.sh` not re-executed in this session (targeted scripts passed)

## 18. OS-23 Duels Preparation

Ready contracts:

- Accepted friendship required (`inviteDuel` already enforces)
- Mutual unblock + `duelInvites` privacy
- Friend list / public profile expose stable player ids + codes for selection
- `GET /friends/summary` → `duel_contract` describes durations, capability, feature flag, selection source
- Public profile returns `duel_available: false`, `duel_coming_soon: true` until OS-23 enables UI
- Existing `/duels*` controllers remain the single duel API surface

Not built in OS-22: duel matchmaking UI, gameplay loop changes, or `FEATURE_DUELS` activation.
