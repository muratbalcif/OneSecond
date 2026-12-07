# OS-43D Godot LiveOps Remote Configuration

The Godot client now consumes OS-43A LiveOps through the existing OnlineService. The backend, MZG Studio gateway, player profile format, and deployment configuration required no changes. Work was verified with local fixtures. No deployment was performed.

## Fetching and offline behavior

- The client reuses the unauthenticated `GET /api/v1/config` request through OnlineHttp. It reads the effective `features` and the `live.minigames` and `live.ads` publication envelopes. Matchmaking and server timestamps remain part of the public response contract.
- Startup schedules discovery without waiting for the network. OnlineService refreshes on foreground resume and every five minutes while foregrounded. A single in-flight request, a 15-second minimum attempt interval, and the existing HTTP timeouts bound activity.
- Mini-game and ad publications validate independently. An invalid or incompatible publication retains that domain's last valid version. Version 0 represents bundled defaults. A rollback is accepted as a new, higher publication version with the previous payload. Lower versions and different payloads claiming an already accepted version are ignored.
- The current public contract has no schema field. Its existing envelope is treated as schema 1. An explicit unsupported schema is rejected. The cache uses an explicit schema version and revalidates content and client version on load.
- A separate origin-specific cache in `user://` is atomically replaced. It contains public policies, the last successful fetch time, and effective runtime disables. A cached positive flag never establishes online authentication or grants server authority. Invalid or absent cache entries fall back to bundled policy.

## Mini games

- Classic, Survival, Zen practice, and Marathon snapshot remote mini-game rules when a run starts. Rewarded continue in the same app process carries the original snapshot. The shared game registry and local accessibility, duration, and difficulty eligibility still apply.
- Disabled and zero-weight games are filtered. Mode, difficulty and supported duration constraints narrow the local pool. A duration restriction filters eligibility for the player's selected duration. It does not change the active round timer.
- The weighted selector retains starvation protection and avoids immediate repeats when it has alternatives. Additional recent-history limits prevent a heavily weighted game from dominating a diverse pool.
- The validator rejects publications with fewer than four eligible IDs per contract mode. For a specific device and run configuration, an empty difficulty tier searches the nearest eligible tier and prefers the easier tier on a tie. A run with no compatible choices falls back to its bundled catalog before it starts.
- Compatible bundled translations supply the tutorial hint during countdown and guide text while paused. Missing translations fall back to the original presentation.
- Seeded daily and online competitive play bypass this policy. Extreme and Category Master retain their bundled pools because those identifiers are outside the OS-43A mode contract. Focus is recognized by validation and has no standalone client mode.

## Ads and runtime flags

- LiveOps can restrict banner and interstitial availability, interstitial cadence and grace, session and daily limits, monotonic cooldowns, rewarded continue and double score, and shop and daily currency reward placements. Format and placement gates operate before native requests and shows. Updates preserve existing counters and outstanding ad transactions.
- Remote values cannot loosen bundled safety floors and caps. The existing consent, onboarding, approved placement, Remove Ads, fullscreen and competitive gates still apply. Online currency rewards still require the existing SSV flow. An ad accepted before a policy change completes under its original transaction rules.
- OnlineService applies the effective public flag map and enforces the known dependencies. A missing optional flag does not relax an earlier runtime disable. The client never enables AI-ranked RP. The public response does not include a flag publication version, so flag freshness follows the backend's effective flags snapshot.
- **Settings → About → LiveOps diagnostics** is available in debug builds. It displays domain versions, provenance, the last successful fetch, effective feature states, and localized validation failures. It contains no endpoints, credentials, user identifiers, or raw configuration bodies.

See the [test matrix](OS43D_TEST_MATRIX.md) for executed coverage and mobile verification status.
