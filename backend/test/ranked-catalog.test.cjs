const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  RANKED_CATALOG, RANKED_CATALOG_VERSION, RANKED_SESSION_DURATION_MS, RANKED_ROUND_COUNT,
  rankedRoundOrder, rankedChallenge, validateRankedRound, ABANDON_PENALTY_RP, NETWORK_GRACE_MS,
} = require('../dist/competitive-runs/catalog');
const { supports, replay, RANKED_CATALOG_VERSION: rulesVersion } = require('../dist/competitive-runs/rules');

const seed = '0123456789abcdef0123456789abcdef';

test('ranked catalog exposes ten portable contracts on ruleset v2', () => {
  assert.equal(RANKED_CATALOG_VERSION, 2);
  assert.equal(rulesVersion, 2);
  assert.equal(RANKED_CATALOG.length, 10);
  assert.equal(RANKED_ROUND_COUNT, 10);
  assert.equal(RANKED_SESSION_DURATION_MS, 3000);
  assert.equal(ABANDON_PENALTY_RP, 15);
  assert.equal(NETWORK_GRACE_MS, 600_000);
  const ids = RANKED_CATALOG.map((game) => game.id);
  assert.deepEqual(ids, [
    'tap_target', 'color_choice', 'odd_shape', 'largest_shape', 'smallest_shape',
    'missing_number', 'swipe_direction', 'quick_math', 'color_conflict', 'dont_tap',
  ]);
  for (const game of RANKED_CATALOG) {
    assert.ok(game.duration_ms <= RANKED_SESSION_DURATION_MS);
    assert.ok(game.duration_ms >= 2000);
  }
});

test('deterministic challenge generation is stable across calls', () => {
  const order = rankedRoundOrder(seed);
  assert.equal(order.length, 10);
  assert.equal(new Set(order).size, 10);
  assert.deepEqual(rankedRoundOrder(seed), order);
  for (let round = 1; round <= 10; round += 1) {
    const first = rankedChallenge(seed, round);
    const second = rankedChallenge(seed, round);
    assert.deepEqual(first, second);
    assert.equal(first.microgame_id, order[round - 1]);
    assert.match(first.challenge_digest, /^[a-f0-9]{64}$/);
  }
});

test('per-game validation accepts correct inputs and rejects invalid answers', () => {
  const cfg = {
    mode_id: 'ranked', duration_ms: RANKED_SESSION_DURATION_MS, ruleset_version: 2,
    client_version: '1.0', capability_partition: 'one_handed', assistance_partition: 'standard',
  };
  assert.equal(supports(cfg), true);
  assert.equal(supports({ ...cfg, ruleset_version: 1 }), false);
  assert.equal(supports({ ...cfg, duration_ms: 2000 }), false);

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
    const evidence = {
      round_id: round, microgame_id: challenge.microgame_id, challenge_digest: challenge.challenge_digest,
      outcome, active_elapsed_ms: elapsed, inputs, pause_intervals: [],
    };
    assert.equal(validateRankedRound(seed, evidence).ok, true);
    rounds.push(evidence);

    if (challenge.input_kind === 'choice' || challenge.input_kind === 'swipe') {
      const wrong = {
        ...evidence,
        inputs: [{ x: (challenge.expected + 1) % 4, y: 0, at_ms: 220 }],
        outcome: 'success',
      };
      assert.equal(validateRankedRound(seed, wrong).ok, false);
    }
    if (challenge.input_kind === 'tap') {
      const miss = {
        ...evidence,
        inputs: [{ x: 0, y: 0, at_ms: 200 }],
        outcome: 'success',
      };
      assert.equal(validateRankedRound(seed, miss).ok, false);
    }
  }

  const verified = replay(cfg, seed, rounds, {
    ticket: 'a'.repeat(64), ruleset_version: 2, final_score: 10, rounds: [],
    session_duration_ms: rounds.reduce((sum, row) => sum + row.active_elapsed_ms, 0),
    completion_reason: 'completed', idempotency_key: 'abcdefgh',
  });
  assert.equal(verified.score, 10);

  const impossible = structuredClone(rounds);
  impossible[0].inputs = [{ ...impossible[0].inputs[0], at_ms: 1 }];
  impossible[0].active_elapsed_ms = 1;
  const checked = validateRankedRound(seed, impossible[0]);
  assert.equal(checked.ok, true);
  assert.equal(checked.suspicious, true);
});
