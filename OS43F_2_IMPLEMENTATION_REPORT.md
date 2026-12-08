# OS-43F.2 Studio implementation report

The implementation lives in the MZG Studio checkout at `/Users/muratbalci/Projects/Extra/mzgstudio`. The existing Reflex Rush route now links to Bots, AI & Matchmaking, and the managed Challenge Center. The gateway contract is generated from the reviewed 88-operation OneSecond OpenAPI file. Requests still use the existing Studio authentication, application-specific role bindings, signed RRADMIN1 forwarding, audit-reason forms and mutation idempotency.

| Area | Implementation |
|---|---|
| Bots | Measured real, synthetic and active synthetic counts, a paginated table with search on the loaded page, labeled bot details and score history, and permission-gated activation and deactivation. Runtime fields include population, leaderboard target, cadence, score updates, automatic reduction, and difficulty distribution. |
| AI and matchmaking | Runtime switches, queue and fallback timing, round counts, adaptive presets, accuracy/reaction bounds and game categories. Measured real and AI matches, matched wait, AI difficulty distribution and scoped fallback rate. AI-ranked RP is permanently disabled. |
| Managed challenges | Sections for daily, weekly, special events and season missions, a monthly calendar of loaded entries, legacy daily history, template-led draft creation, draft replacement, duplication, cancellation, scheduling, archive and revision history. Published rules lock after scheduling. The UI uses Europe/Istanbul for display and converts form timestamps to UTC. |
| Challenge rewards | Server reward preview and explicit confirmation before scheduling. Measured participation, completion and abandonment, completed and failed grants, granted SC, and authorized failure inspection and retry. |
| Runtime versions | Draft, backend validation and diff, explicit publication, draft discard, version history and rollback. Shows backend-effective versions and minimum client versions. Mobile-applied AI version is unavailable. |

## Contract limits

The managed definition stores one title. Localized EN/TR title and description fields require backend support. Studio interaction labels support English and Turkish. The API also lacks average challenge completion time, an exact eligible audience, and server-side bot search. The UI marks unsupported metrics unavailable and searches the loaded page of bot results. Calendar and challenge filters cover loaded results, with additional pages available.

The built-in daily catalog remains read-only and separate from managed challenges. The shipped Godot client requires the OS-43F-compatible adapter for managed challenges and variable AI rules. Studio uses the published server configuration and its declared floor for compatibility display.

No deployment, production publication, or production activation was performed. See [the verification matrix](OS43F_ADMIN_TEST_MATRIX.md).
