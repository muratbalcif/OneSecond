# OS-43G.1 Analytics event schema

`POST /api/v1/analytics/events` accepts a Firebase-authenticated player request when `FEATURE_ANALYTICS_INGESTION=true`. The body accepts only `version: 1` and an `events` array of 1–50 entries. The limit is 32 KiB. The existing Redis limiter allows six batches per minute per player when network rate limiting is enabled. A whole invalid batch is rejected. A successful response contains `version`, `accepted` and `duplicates`.

```json
{
  "version": 1,
  "events": [
    {
      "id": "eacf2667-aa1d-4a9f-a90d-195a39aceb7a",
      "type": "minigame_outcome",
      "at": "2026-12-07T09:00:00.000Z",
      "platform": "android",
      "locale": "tr",
      "app_version": "2.0.0",
      "game": "tap_target",
      "mode": "classic",
      "difficulty": 2,
      "outcome": "success",
      "reaction_ms": 150
    }
  ]
}
```

Each event has a UUIDv4 `id`. The mobile sender retains that ID on offline retries. The database deduplicates by authenticated player and event ID. Keep timestamps at their original observation time, in UTC. Ingestion accepts up to 30 days of backlog and five minutes of forward clock skew. The maintenance worker purges rows older than 120 days in bounded batches and account deletion cascades to retained telemetry. Events contain no Firebase UID, device identifier, profile content, raw inputs, free text, provider receipt, credentials, financial amounts or competitive claims.

| Event | Additional fields |
|---|---|
| `session_start`, `session_end` | UUIDv4 `session_id`; end also requires `duration_ms` from 0 through 43,200,000 |
| `activity` | None |
| `onboarding` | `stage` is started, tutorial_started, tutorial_completed, first_game_completed or completed |
| `game_start`, `game_end` | `mode`; end also requires completed, failed or abandoned as `outcome` |
| `minigame_selected` | `session_id`, `game`, `mode`, `difficulty` (1–10) |
| `minigame_outcome` | `game`, `mode`, `difficulty`, `outcome` (success, failed, timeout or abandoned); successful outcomes can carry `reaction_ms` (1–60,000) |
| `minigame_help` | `game`, `stage` (tutorial or hint) |
| `matchmaking` | `mode`, `stage` (queued, matched, ai_fallback, cancelled or expired) |
| `challenge` | `mode`, `stage` (viewed, started or completed) |
| `season` | `stage` (viewed, entered or completed) |
| `economy` | `stage` (wallet_viewed, earn_shown or spend_shown) |
| `purchase` | `stage` (offer_viewed, checkout_started or result_shown) |
| `ad_reward` | `stage` (offer_viewed, requested or result_shown) |
| `notification` | `stage` (opened, destination_viewed or action_completed) |

Allowed bases are `android`, `ios`, `desktop`; locale `en` or `tr`; and a numeric three-part app version. Game IDs come from the LiveOps registry. Mode values appear in the OpenAPI filter enum. Event stages describe client observations, including economy and notification outcomes. Server verification continues through the existing topic-specific services.

## Aggregate interpretation

- ISO UTC `from` is inclusive and `to` is exclusive. The default is the past seven days and selection is limited to 31 days. Activity uses rolling 1-, 7- and 30-day windows ending at `to`. Counts describe players visible in authenticated telemetry and carry an estimated coverage label.
- Cohorts use the first observed session in retained telemetry for the selected segment. D1, D3, D7, D14 and D30 measure distinct players returning on that exact UTC day. An observation window that has not ended yields null. The first visible session can differ from the player's first-ever session.
- Sessions count distinct observed player/session pairs with a start in the requested range. Duration uses valid end observations paired in that range. The onboarding funnel requires ordered observed stages in the same window.
- Mini-game percentages use explicit outcomes. Reaction percentiles use successful outcomes with timing. Sequential repetition covers adjacent selections in the same session visible in the response scope. The hints/tutorials lack mode and difficulty, so those filters exclude these events. Recommendations include sample counts and require at least 100 relevant observations.
- Verified economy, store purchases and revocations, ad grants, notification events, match sessions and competitive participation come from authoritative tables. Server metrics reject unsupported dimensional attribution by returning unavailable. Actual refunds, purchase conversion and notification conversion remain unavailable because these sources do not provide attributable settlement or conversion data. Store revocation and provider acceptance are separate recorded states.
- The mobile sender is outside this backend change. Existing dashboard estimates and verified competitive analytics remain available during client adoption.
