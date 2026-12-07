# OS-43G.2 Godot analytics integration

The Godot client uses OnlineService to submit OS-43G v1 events to `POST /api/v1/analytics/events`. Its existing authenticated HTTP transport carries credentials in headers. Telemetry failures do not change the game's online state, and telemetry never writes competitive scores, purchase verification records, wallet grants, or ad entitlements.

## Coverage

| Area | Client observation |
|---|---|
| App sessions | Coalesced foreground and background transitions from AppState, with monotonic foreground duration and a random session ID. |
| Onboarding | Tutorial entry, tutorial completion, first finalized onboarding run, and completion. Tutorial replay does not reopen the first-run funnel. |
| Gameplay | Mode on actual play, natural outcomes, round timeout, abandonment, registry mini-game selection, successful reaction timing, tutorial use, and displayed guide hints. Casual continuation emits its final result when the result is finalized. Ranked, daily, duel and AI use the existing competitive screen without changing evidence or timers. |
| Matchmaking and challenges | Observed Quick Match state changes, AI fallback, daily challenge entry and completion, weekly challenge views, and season views. Repeated ticket polling does not emit a new event for the same state. |
| Monetization | Shop and offer views, observed SC spending results, checkout start and terminal purchase states, and rewarded-ad offers, admitted requests and results. The existing ad funnel supplies rewarded-result observations. |
| Notifications | Push and inbox opens and routed destinations. Notification titles, bodies and identifiers are excluded. |

The existing v1 schema has no distinct event for browsing or selecting a mode without playing, and its mode enum lacks `category_master`. Those observations are omitted. It also lacks banner and interstitial stages and attributable notification-conversion events. Existing ad provider metrics and OS-40 server reporting remain the sources for those surfaces. Analytics collection depends on the backend advertising `FEATURE_ANALYTICS_INGESTION` and online authentication.

## Queue and privacy

Analytics uses a separate, default-off opt-in in onboarding and Settings → Privacy. The existing advertising consent, notification preferences and purchase rules are independent. A first-run opt-in can collect eligible observations before authentication. Upload waits for the first authenticated binding to that local queue. The versioned queue file is scoped to the API origin and local storage uses a one-way account binding. Sign-out, account switching, consent withdrawal and the start of account deletion purge unsent data. An already transmitted request can finish on the server, where existing account deletion and retention rules apply.

The queue keeps at most 300 events and a 112 KiB file, drops oldest entries on overflow, and prunes events beyond the server's 30-day acceptance window. Each event gets a random UUIDv4 which survives restarts and retry. At most 40 events are sent at a time, with one request in flight, at least 12 seconds between send attempts and bounded exponential backoff. Acknowledgments must account for the entire sent batch before rows are removed. Smaller retries isolate a malformed event. The sender defers network and disk work during gameplay, and the background checkpoint runs after foreground listeners have processed the pause. The local profile schema is unchanged.

Debug builds expose **Settings → About → Analytics diagnostics**, showing consent, feature availability, queue counts, backoff, and last acknowledgment. The diagnostics contain no payloads, account identifiers, or credentials. New user-facing strings are available in English and Turkish.

## Verification

- The focused Godot suite passed 29 checks, including consent, lifecycle, offline persistence, cross-account isolation, duplicate acknowledgments, retry backoff, authorization headers, queue capacity and debug settings.
- On the headless macOS test host, 3,000 synthetic round-outcome enqueues measured 10 µs at p95. Godot's static-memory monitor rose by approximately 517 KiB during the benchmark, including fixture and sampling allocations. The queue stayed at 300 events and within its disk cap. This measures the enqueue path only. Physical Android and iOS runs are pending.
- The root `./tests/run.sh` reached the analytics suite with the network disabled. The 39 LiveOps checks passed. General smoke reproduced seven previously documented failures involving results, XP and restart navigation.

Additional standalone monetization, OS-20.1 ranked and duel checks completed. Standalone OS-20 ranked and OS-21 daily emitted a `SaveService` autoload compile diagnostic and are excluded from the clean test totals.

No deployment or production analytics submission was performed.
