# Competitive validation

The service issues an HMAC-SHA256 ticket tied to the player, run UUID, seed,
partition and expiration. The client starts play after a ticket arrives and
keeps all network work outside active rounds. Classic and Extreme end on their
first failure. Survival ends on its third failure. Ranked ladder (`mode_id`
`ranked`), online daily and duel runs settle ten rounds. Ranked ladder forces
ruleset duration `2000` ms and ignores the player's local duration preference.
Selecting Extreme requires exactly 1,000 ms. Zen, Marathon, and Category Master
cannot request a v1 competitive ticket. All local modes and microgames remain
available.

Accepted ranked ladder runs update `RankedRating` / `RankedRatingEvent` in the
same transaction as the competitive score write. Duplicate submissions reuse the
idempotency key and never apply RP twice. Abandoned or expired tickets grant no
RP. `REVIEW_REQUIRED` and `REJECTED` receipts never mutate rating or public
boards.

## Version 1 target contract

The ranked catalog contains one validated tap target. Both clients and servers
use the same integer geometry. The first four digits in the SHA-256 hexadecimal
digest of `seed:round_id` map to the horizontal center via `200 + value % 601`.
The next four digits map to the vertical center. The radius is 120 in a 1,000-unit
coordinate space. The task digest is SHA-256 of `seed:round_id:x:y:120`. The
golden fixture is seed `0123456789abcdef0123456789abcdef`, round 1, x 323,
y 656 and digest
`f9a332c9ba5b9fcb67ec740b128d09d55211064501b65690c71ac7d489d115a4`.

Input evidence contains zero or one tap per round. A tap at the exact deadline
cannot score. A round with zero taps must expire. Terminal round policy,
outcome, elapsed active time, recorded pauses, target identity and digest are
checked before a score is recalculated. One submission consumes a ticket,
including rejected submissions. A same-key retry returns the original receipt.
Chunk upload supports up to 64 rounds per request and 2,048 per run, with a
digest chain and no implicit truncation. Duel evidence must belong to a live
participant and checks blocking within the write transaction.

## Limits

The server validates evidence but cannot distinguish a correctly synthesized
tap from a real human tap in general. A bounded reaction-time anomaly signal
places suspicious submissions in review. Rejected and review-required receipts
cannot update public scores. This is a validation system for supported
mechanics, with client-side input execution. Unsupported catalog entries need
a versioned deterministic contract and cross-language validator before ranked
eligibility.
