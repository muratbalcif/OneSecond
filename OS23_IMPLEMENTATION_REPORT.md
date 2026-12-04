# OS-23 — Asynchronous 1v1 Duels & Competitive Social Gameplay

## 1. Executive Summary

Asynchronous friend duels are production-ready on the existing `/duels` API and competitive-runs pipeline. Accepted friends play the same OS-20.1 catalog v2 set of 10 mini-games with a shared 32-hex seed, independently in time. Server verification, score-hiding, winner resolution, forfeit/expiry, SC rewards, stats, rematch, in-app notifications, and Duels Dashboard UI are complete. Ranked RP is untouched. Production was **not** deployed; `FEATURE_DUELS` was **not** flipped.

## 2. Existing Infrastructure Analysis

Reused:

- `Duel` / `DuelParticipant` / `DuelResult` models and `/duels*` controller surface
- OS-22 friendship eligibility, blocks, `duelInvites` privacy, `duel_contract`
- Competitive ticket issue / begin / evidence / submit / abandon / network grace
- Catalog v2 SHA-256 contracts (`catalog.ts` ↔ `RankedCatalog`)
- Currency wallet + idempotent `CurrencyTransaction` ledger
- `SocialNotification` dedupe
- Competition Hub module slot + ranked gameplay scene for catalog modes

Extended (not duplicated):

- Duels moved into dedicated `DuelsService` (same controller, no second ticket/validator stack)
- Duel mode now requires catalog v2 / 3000 ms session envelope (legacy v1 tap-only duel ruleset retired for new invites)

## 3. Implemented Features

- Invite / accept / decline / cancel among accepted friends
- Catalog v2 shared seed + identical 10-game order
- Separate signed competitive tickets per participant
- Opponent score hidden until viewer completes (API-enforced)
- Winner by score → correct → fewer timeouts → faster reaction; else draw
- Waiting-for-opponent, forfeit on play timeout, no-contest when neither plays
- Stats + head-to-head
- SC rewards (completion / victory / draw) with daily cap
- Rematch (new duel id + seed, not auto-accepted)
- In-app notifications (`DUEL_INVITED`, `ACCEPTED`, `DECLINED`, `OPPONENT_COMPLETED`, `COMPLETED`, `REMATCH_INVITED`)
- Duels Dashboard, result/waiting screens, Hub badges, Friends profile Challenge CTA

## 4. Architecture

```
Godot Duels Dashboard / Ranked gameplay (catalog)
        │ Firebase Bearer
        ▼
DuelsController ── DuelsService
        │                │
        │                ├─ friendship / block / privacy checks
        │                ├─ SocialNotification
        │                └─ wallet rewards + PlayerDuelStats / H2H
        ▼
CompetitionService.issue/begin/submit (mode_id=duel, challenge_id=duelId)
        │
   verify → recordAcceptedRun → resolveIfReady
```

## 5. Duel Lifecycle

| State | Meaning |
|---|---|
| `INVITED` | Pending invite (24h) |
| `ACCEPTED` | Invite accepted; play window starts (24h) |
| `DECLINED` / `CANCELLED` | Terminal invite outcomes |
| `IN_PROGRESS` | At least one ticket started |
| `WAITING_FOR_OPPONENT` | One verified result; other pending |
| `COMPLETED` | Both verified; score resolution |
| `FORFEITED` | One completed; other timed out |
| `EXPIRED` | Invite expired or neither played |

Invite creates shared seed + catalog metadata; tickets are issued only after accept via `POST /duels/:id/start`.

## 6. Competitive Ticket Integration

- `mode_id=duel`, `challenge_id=<duel UUID>`, `ruleset_version=2`, `duration_ms=3000`
- Shared duel seed (32 hex) passed into `competition.issue`
- Ticket payload includes catalog rounds + `network_grace_ms`; `abandon_penalty_rp=0` (no RP)
- Cross-player ticket misuse blocked by run ownership + `verifyDuel` participant checks
- Ranked/daily submission paths remain separate (`mode_id` gate; duel never writes `CompetitiveScore` / RP)

## 7. Shared Challenge Contract

Same catalog v2 games as Ranked/Daily:

`tap_target`, `color_choice`, `odd_shape`, `largest_shape`, `smallest_shape`, `missing_number`, `swipe_direction`, `quick_math`, `color_conflict`, `dont_tap`

`RankedTicket.uses_catalog()` includes `duel`. Local settings do not affect duel rules.

## 8. Winner Calculation

Server-only, after both `ACCEPTED` results (or forfeit path):

1. Higher verified score  
2. Higher correct count  
3. Lower timeout count  
4. Lower average reaction ms  
5. Draw  

`REVIEW_REQUIRED` / rejected runs do not create wins. Resolution is idempotent via unique `DuelResult`.

## 9. Abandonment & Expiration

- Pre-begin cancel: no official attempt consumed
- Post-begin intentional abandon: competitive abandon path; play timeout can forfeit
- Network grace: OS-20.1 resume window reused
- Invite expiry → `EXPIRED`
- Play window expiry with one completion → `FORFEIT_WIN` for completer
- Neither played → `NO_CONTEST` / `EXPIRED`
- Lazy expiration on list/detail + transactional resolve

## 10. Reward Configuration

Central: `backend/src/social/duel-rewards.ts`

| Event | SC | Ledger id |
|---|---|---|
| Verified completion | 10 | `duel:{id}:completion` |
| Victory bonus | 15 | `duel:{id}:victory` |
| Draw bonus | 5 | `duel:{id}:draw` |

Daily rewarded duels cap: **5**. Forfeit / expired / cancelled / no-contest pay no victory bonus. Client never grants SC.

## 11. Social Integration

- Requires `FEATURE_FRIENDS` + accepted friendship + `duelInvites` + unblocked
- Entry points: Competition Hub, Duels Dashboard, Friends public profile Challenge, rematch
- Block clears pending/active social edges (existing moderation) and blocks new invites
- Completed history remains readable to participants

## 12. Notification System

Uses OS-22 `SocialNotification` with kinds listed above and unique `(playerId, kind, dedupeKey)`. Hub shows pending invite + active counts. Push/FCM deferred to OS-25.

## 13. API Endpoints

Existing `/duels` contracts preserved; additions:

| Method | Path |
|---|---|
| GET | `/api/v1/duels` (`?filter=`) |
| GET | `/api/v1/duels/summary` |
| GET | `/api/v1/duels/stats` |
| GET | `/api/v1/duels/incoming\|outgoing\|history` |
| GET | `/api/v1/duels/head-to-head/:playerId` |
| POST | `/api/v1/duels` and `/api/v1/duels/invite` |
| GET | `/api/v1/duels/:id` / `:id/result` |
| POST | `/api/v1/duels/:id/accept\|decline\|cancel\|start\|rematch` |

Gameplay remains on `/competitive-runs/*`.

## 14. Database Changes

Additive migration `20261204190000_duels_os23`:

- `Duel.playExpiresAt`, `catalogVersion`
- `DuelParticipant` verified fields + status
- `DuelResult.outcome`, `resolutionKind`, scores, payload
- `PlayerDuelStats`, `DuelHeadToHead`

## 15. Changed Files

Backend: `duels.service.ts`, `duel-limits.ts`, `duel-rewards.ts`, `social.module.ts`, `social.service.ts`, `competition.service.ts`, `competition.module.ts`, `rules.ts`, prisma schema + migration, `duels.test.cjs`, `social-sync.e2e.cjs`, `migration-order.test.cjs`

Godot: `duels_dashboard_screen.gd`, `duel_result_screen.gd`, scenes, `scene_router.gd`, hub/friends/online/ranked screens, `ranked_ticket.gd`, `online_service.gd`, `i18n/en.po` + `tr.po`, `tests/os23_duels.gd`, `tests/run.sh`

## 16. UI Screens

- **Duels Dashboard** — stats, new duel, active/waiting, incoming, recent
- **Friend select** — accepted friends + challenge
- **Result / waiting** — score hide, rematch, rewards
- **Gameplay** — existing catalog ranked scene with ads suppressed via ranked-session flag

## 17. Security & Privacy

Firebase auth, participant authorization, friendship/block/privacy checks, signed tickets, deterministic verification, score visibility enforcement, idempotent rewards/resolution, invite rate limits. Client-reported winners/scores are ignored. Competitive validation still cannot prove human input (documented in competitive validation docs).

## 18. Feature Flags

| Flag | Role |
|---|---|
| `FEATURE_ONLINE_AUTH` | Session |
| `FEATURE_FRIENDS` | Eligibility prerequisite |
| `FEATURE_DUELS` | Gates duel API + UI |
| `FEATURE_SEASONS` | **Untouched** |

## 19. Test Results

- Backend unit: **35/35** (includes duel limits, catalog supports, shared seed, replay)
- Isolated Postgres E2E: **6/6** (friends + duel invite/start/seed parity/score hide/resolve/rematch/block + sync)
- Godot `os23_duels.gd`: **19/19**
- Targeted regressions: OS-19/20/21/22 scripts all pass

Full `./tests/run.sh` not re-run end-to-end in this session.

## 20. Regression Results

| Area | Result |
|---|---|
| OS-19–22 | Pass (targeted scripts + e2e) |
| Ranked RP | Unaffected (duel skips rating) |
| Daily / friends | Intact |
| Wallet / IAP / ads policies | Duel gameplay suppresses banners via existing ranked-session path |

## 21. Deployment Commands

**Do not run from this delivery against production.** When ready:

```bash
cd /opt/reflexrush/infra/production
bash deploy.sh --apply
# after migrate smoke:
FEATURE_DUELS=true
# requires FEATURE_ONLINE_AUTH + FEATURE_FRIENDS
```

```bash
npx prisma migrate deploy --schema prisma
```

Host API port **3601**. Preserve Dockerfile non-root user. No systemd/host npm. Do not edit production secrets from the agent workspace.

## 22. Known Limitations

- Round-by-round UI comparison limited to stored verified participant stats (not full evidence dump)
- `DUEL_EXPIRING` push-style reminder not scheduled (in-app kinds ready; no fake FCM)
- Native share / rich VS animation minimal vs mock polish
- Full Godot suite not re-executed this session

## 23. OS-24 Seasons Preparation

- Duel resolution/rewards are season-agnostic (no fake season payloads)
- Hub seasons card remains gated by `FEATURE_SEASONS`
- Future season duel bonuses can hook ledger ids without changing winner math
- Push notification needs for duel events deferred to OS-25
