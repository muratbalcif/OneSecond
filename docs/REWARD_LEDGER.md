# Reward ledger

The progression payload contains XP, entitlement ownership and a ledger of stable reward transactions. Every transaction has its source, reward type, amount, entitlement ID, earned timestamp, claimed timestamp and schema version. Examples include `achievement:ACH_035`, `daily:2026-11-29:completion`, and `level:25:reward`.

Round and run XP, achievement XP and daily completion XP are applied when earned. Mission, weekly challenge and cosmetic milestone rewards remain claimable until redeemed. Claim processing is atomic with the profile XP and cosmetic entitlement changes. The service rolls back the in-memory mutation on a write failure.

Round deduplication tracks the highest resolved round index for each retained run, along with closed-run state and its awarded streak milestones. Recent run history retains 512 IDs. Compaction advances a retirement timestamp watermark. Events from a previously unknown run at or below that watermark are treated as stale. The ledger retains 128 recent round and run rewards plus 256 claimed rotation rewards, excluding active rotation entries from compaction. Unclaimed rewards and permanent achievement or cosmetic milestone records survive rotation. Previously granted XP survives compaction.

Reward milestones derive from the local level or daily streak. Their cosmetic contents are fixed in the rules resource. The entitlement IDs cover procedural avatars, titles and badges.
