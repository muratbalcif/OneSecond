# OS-43G.3 Studio implementation report

The Reflex Rush workspace in `/Users/muratbalci/Projects/Extra/mzgstudio` now uses the 95-operation OS-43G admin contract. The existing application role bindings, Cloudflare Access authentication, RRADMIN1 request signing, and idempotent mutation flow cover the new routes. The evidence route matches only the four supported evidence types and UUID references.

## Analytics

Analytics offers an executive overview, activity and session metrics, retention heatmap, onboarding funnel, game mode distribution, mini-game insights, economy, purchases and ads, social and matchmaking, notification events, and technical health. Filters use the backend's supported UTC date interval, platform, locale, version, mode and difficulty. Prior equal-length periods are supported in executive overview, activity, and mini-game comparison. Cohort cells show a dash for an immature or unavailable period. Store revocations, verified refunds, provider acceptance and device delivery retain separate meanings.

Mini-game details show sorted performance, reaction percentiles, timeout and repetition rates, difficulty outcomes, and the backend's advisory recommendations with sample evidence. The recommendation links to the existing mini-game draft action. Creating a draft leaves publication under the existing explicit confirmation workflow.

CSV uses an explicit allowlist of aggregate columns, a limit of 500 data rows, and spreadsheet formula neutralization. Report evidence, competitive player history, free-text notes and account records have no export action. The same `analytics.read` permission gates aggregate views and export.

## Moderation and integrity

The report queue supports the backend's filters. Report detail includes assignment, priority, scoped evidence, internal notes, warning messages, resolution history and the audit timeline. The suspension and appeal workflows use the backend's required confirmations and reasons. The assignment field accepts the Studio actor ID because the backend has no moderator directory.

The integrity workspace has risk and reward-limit queues, open run reviews, player run history, validation status and evidence. Clearance and confirmation of a signal are separate from clearing or rejecting a run. Score invalidation, RP correction and leaderboard refresh are available only to roles with those permissions. Mutations use the existing confirmation dialog and idempotency keys. Risk signals remain advisory.

## Contract limits and verification

The backend lacks attributable purchase and notification conversion, verified refund settlement, banner and interstitial impression counts, and broad social analytics beyond the sources shown. These metrics remain unavailable. Verified sources can become unavailable under unsupported dimensional filters. The report and integrity data come from signed request paths and authenticated server responses.

See the [test matrix](OS43G_ADMIN_TEST_MATRIX.md). No deployment or production data mutation was performed.
