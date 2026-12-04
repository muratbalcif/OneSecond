# BOT-01 Dynamic AI Player System

## Summary

Server-side bot players fill sparse leaderboards. Bots are stored outside `Player` / Firebase auth, score into `BotScore`, and merge into global/country score + RP boards with dynamic reduction as real players grow.

## Feature flags

```env
FEATURE_BOT_PLAYERS=true
FEATURE_BOT_LEADERBOARDS=true
FEATURE_BOT_DYNAMIC_SCORES=true
FEATURE_BOT_AUTO_REDUCTION=true
FEATURE_BOT_DUELS=false
FEATURE_BOT_SEASONS=false

BOT_PLAYER_COUNT=100
BOT_LEADERBOARD_TARGET_SIZE=100
BOT_SCORE_UPDATE_INTERVAL_MINUTES=30
```

Notes:
- Like other online flags, bot flags still require `FEATURE_ONLINE_AUTH=true`.
- Friends boards never include bots.
- Season boards stay bot-free while `FEATURE_BOT_SEASONS=false`.

## Schema

Migration: `backend/prisma/migrations/20261204220000_bots_os_bot01`

- `BotPlayer` — profile + skill/activity metadata, no Firebase identity
- `BotScore` — partition + period (`all_time` / `daily` / `weekly`) scores; all-time never decreases
- `BotActivityLog` — seed/tick/admin audit trail

## Deploy

```bash
cd backend
npm run migrate:deploy
# enable flags in the environment, then:
npm run build
npm run bots -- seed
npm run bots -- summary
# optional manual score tick:
npm run bots -- tick
```

CLI (`npm run bots`):
- `seed` — idempotent ensure of `BOT_PLAYER_COUNT` bots
- `summary` — counts + flags + recent logs
- `tick` — run one dynamic score pass
- `activate|deactivate --id <uuid>`
- `skill --id <uuid> --level PROFESSIONAL`

## Runtime

- `BotsService` seeds on boot (if enabled) and ticks on `BOT_SCORE_UPDATE_INTERVAL_MINUTES`
- Redis lock `os:bot:score-tick` avoids multi-instance double ticks
- Leaderboard cache keys include `os:bot:ver`
- Visible bots: `max(0, target - eligibleRealPlayerCount)`

## Client

- Leaderboard rows/podium show compact `LB_AI_BADGE` (EN: AI / TR: YZ)
- Uses Arena tokens (`AI_BADGE_BG` / `AI_BADGE_TEXT`)
- Response field: `is_bot` (optional boolean, backward compatible)

## Reward protection

Bots are not `Player` rows, so they are excluded from purchases, rewards, push, achievements, analytics counts, and verified `CompetitiveScore` submission paths by construction.
