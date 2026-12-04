const { test } = require('node:test');
const assert = require('node:assert/strict');
const { DUEL_LIMITS } = require('../dist/social/duel-limits');
const { DUEL_REWARDS } = require('../dist/social/duel-rewards');
const { supports, isCatalogMode, replay } = require('../dist/competitive-runs/rules');
const { RANKED_CATALOG_VERSION, RANKED_SESSION_DURATION_MS, rankedChallenge } = require('../dist/competitive-runs/catalog');

test('duel limits and rewards match OS-23 policy', () => {
  assert.equal(DUEL_LIMITS.inviteTtlHours, 24);
  assert.equal(DUEL_LIMITS.playTtlHours, 24);
  assert.equal(DUEL_LIMITS.maxActivePerPlayer, 10);
  assert.equal(DUEL_LIMITS.maxDailyOutgoingInvites, 20);
  assert.equal(DUEL_LIMITS.rounds, 10);
  assert.equal(DUEL_REWARDS.completionSc, 10);
  assert.equal(DUEL_REWARDS.victoryBonusSc, 15);
  assert.equal(DUEL_REWARDS.drawBonusSc, 5);
  assert.equal(DUEL_REWARDS.dailyRewardedDuels, 5);
});

test('duel ruleset requires catalog v2 session envelope', () => {
  const duelId = '11111111-1111-4111-8111-111111111111';
  const cfg = {
    mode_id: 'duel',
    duration_ms: RANKED_SESSION_DURATION_MS,
    ruleset_version: RANKED_CATALOG_VERSION,
    challenge_id: duelId,
    capability_partition: 'one_handed',
    assistance_partition: 'standard',
    client_version: '1.0',
  };
  assert.equal(supports(cfg), true);
  assert.equal(isCatalogMode(cfg), true);
  assert.equal(supports({ ...cfg, ruleset_version: 1 }), false);
  assert.equal(supports({ ...cfg, duration_ms: 1000 }), false);
});

test('shared duel seed produces identical catalog round order', () => {
  const seed = '0123456789abcdef0123456789abcdef';
  const a = Array.from({ length: 10 }, (_, i) => rankedChallenge(seed, i + 1).microgame_id);
  const b = Array.from({ length: 10 }, (_, i) => rankedChallenge(seed, i + 1).microgame_id);
  assert.deepEqual(a, b);
  assert.equal(new Set(a).size, 10);
});

test('catalog replay accepts ten-round duel submission', () => {
  const seed = 'abcdef0123456789abcdef0123456789';
  const rounds = [];
  for (let round = 1; round <= 10; round += 1) {
    const challenge = rankedChallenge(seed, round);
    let inputs = [];
    let elapsed = challenge.duration_ms;
    let outcome = 'failed';
    if (challenge.input_kind === 'none') {
      inputs = [];
      elapsed = challenge.duration_ms;
      outcome = 'success';
    } else if (challenge.input_kind === 'tap') {
      inputs = [{ x: challenge.x, y: challenge.y, at_ms: 200 }];
      elapsed = 200;
      outcome = 'success';
    } else {
      inputs = [{ x: challenge.expected, y: 0, at_ms: 220 }];
      elapsed = 220;
      outcome = 'success';
    }
    rounds.push({
      round_id: round,
      microgame_id: challenge.microgame_id,
      challenge_digest: challenge.challenge_digest,
      outcome,
      active_elapsed_ms: elapsed,
      inputs,
      pause_intervals: [],
    });
  }
  const cfg = {
    mode_id: 'duel',
    duration_ms: RANKED_SESSION_DURATION_MS,
    ruleset_version: RANKED_CATALOG_VERSION,
    challenge_id: '11111111-1111-4111-8111-111111111111',
    capability_partition: 'one_handed',
    assistance_partition: 'standard',
    client_version: '1.0',
  };
  const verified = replay(cfg, seed, rounds, {
    ticket: 'a'.repeat(64),
    ruleset_version: RANKED_CATALOG_VERSION,
    final_score: 10,
    rounds: [],
    session_duration_ms: rounds.reduce((sum, row) => sum + row.active_elapsed_ms, 0),
    completion_reason: 'completed',
    idempotency_key: 'idemduel1',
  });
  assert.ok(verified);
  assert.equal(verified.score, 10);
});
