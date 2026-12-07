# OS-43G.1 Moderation and integrity policy

Moderators work from the existing player report queue. Filter by report status, category, priority (LOW, NORMAL, HIGH, URGENT), target, or moderator assignment. Allowed report categories remain inappropriate name, suspected cheating, unwanted invitations and other. Report detail contains notes, limited suspension metadata and the most recent 50 administrative actions.

Use linked evidence only. The API verifies run ownership, both duel peers, report-specific notes and support-message ownership. It redacts signing material and submission keys and limits evidence references to 50. Read access follows the report scope and does not grant the player PII permission.

Close a report as ACTIONED or DISMISSED with a short resolution code, an audit reason, and `confirm` equal to the report ID. Reopen it into IN_REVIEW using the same confirmation. Notes and appeal intake require audit reasons. The appeal decision requires the suspension ID as confirmation. Permanent suspension requires both the dedicated permission and player-ID confirmation. Temporary suspensions retain their existing reason and expiry contract. Warnings use the existing bilingual support inbox and push pipeline. The warning receipt confirms recording and queueing for policy checks. Dispatch still respects the recipient's settings and quiet hours.

## Competitive integrity

| Signal | Explanation |
|---|---|
| CONFIG_VERSION_MISMATCH | Signed run's expected ruleset differs from the submitted version. |
| INVALID_EVIDENCE, IMPOSSIBLE_DURATION | Replay rejected the evidence or the claimed duration exceeded server elapsed time plus tolerance. |
| ABNORMAL_REACTION | Existing verifier marked the run for review. The signal retains bounded round and sub-40 ms input counts. |
| DUPLICATE_SUBMISSION | A used ticket was submitted with a different mutation key. Exact retries remain idempotent. |
| SCORE_OUTLIER | Accepted ranked score exceeds a conservative median/deviation bound with a minimum 20 matching history samples. |
| REPEATED_REJECTIONS | At least three rejected or held competitive runs within seven days. |
| SSV_DAILY_LIMIT | The reward view flags a day with at least three server-verified reward limit refusals. Ordinary retries and attribution failures require human context. |

Risk signals are advisory and never suspend a player. Correct deterministic evidence failures using the existing verifier and manual review rules. CLEAR or CONFIRM on a signal records a decision and leaves the run unchanged. Run review of REVIEW_REQUIRED can close it or reject it without awarding a retroactive score. Score invalidation uses the existing score and RP correction transactions. Concurrent invalidations are deduplicated by run, and a manual RP correction has a durable request key independent of the short-lived HTTP receipt. Season corrections are limited to the still-active season under a lock. Finalizing or historical season rewards and previously issued grants remain in their ledgers. Leaderboard refresh records the operator's reason.
