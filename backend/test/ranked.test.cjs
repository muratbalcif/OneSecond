const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  computeRatingDelta, leagueFor, LEAGUES, RANKED_DURATION_MS, FORMULA_VERSION,
} = require('../dist/ranked/leagues');
const { supports, replay } = require('../dist/competitive-runs/rules');
const { rankedChallenge, RANKED_SESSION_DURATION_MS } = require('../dist/competitive-runs/catalog');

test('league thresholds match OS-20 table', () => {
  assert.equal(leagueFor(0).id, 'bronze');
  assert.equal(leagueFor(499).id, 'bronze');
  assert.equal(leagueFor(500).id, 'silver');
  assert.equal(leagueFor(1000).id, 'gold');
  assert.equal(leagueFor(1750).id, 'platinum');
  assert.equal(leagueFor(2500).id, 'diamond');
  assert.equal(leagueFor(3500).id, 'master');
  assert.equal(leagueFor(5000).id, 'legend');
  assert.equal(LEAGUES.length, 7);
});

test('RP formula is deterministic and floors at zero', () => {
  const perfect = computeRatingDelta({
    correct: 10, incorrect: 0, timeouts: 0, average_reaction_ms: 400,
    reaction_sum_ms: 4000, reaction_samples: 10, accuracy: 1, duration_ms: 3000,
  }, 0);
  assert.equal(perfect.formula_version, FORMULA_VERSION);
  assert.ok(perfect.delta >= 30 && perfect.delta <= 50);
  assert.equal(perfect.new_league, 'bronze');

  const poor = computeRatingDelta({
    correct: 1, incorrect: 4, timeouts: 5, average_reaction_ms: 1800,
    reaction_sum_ms: 1800, reaction_samples: 1, accuracy: 0.1, duration_ms: 3000,
  }, 5);
  assert.equal(poor.new_rating, 0);
  assert.ok(poor.delta <= 0);

  const mid = computeRatingDelta({
    correct: 8, incorrect: 1, timeouts: 1, average_reaction_ms: 600,
    reaction_sum_ms: 4800, reaction_samples: 8, accuracy: 0.8, duration_ms: 3000,
  }, 400);
  assert.ok(mid.delta >= 15 && mid.delta <= 30);

  const legendGain = computeRatingDelta({
    correct: 10, incorrect: 0, timeouts: 0, average_reaction_ms: 500,
    reaction_sum_ms: 5000, reaction_samples: 10, accuracy: 1, duration_ms: 3000,
  }, 5000);
  const bronzeGain = computeRatingDelta({
    correct: 10, incorrect: 0, timeouts: 0, average_reaction_ms: 500,
    reaction_sum_ms: 5000, reaction_samples: 10, accuracy: 1, duration_ms: 3000,
  }, 0);
  assert.ok(legendGain.delta < bronzeGain.delta);
});

test('ranked mode requires catalog v2 session envelope and ten multi-game rounds', () => {
  assert.equal(RANKED_DURATION_MS, RANKED_SESSION_DURATION_MS);
  const cfg = {
    mode_id: 'ranked', duration_ms: RANKED_SESSION_DURATION_MS, ruleset_version: 2,
    client_version: '1.0', capability_partition: 'one_handed', assistance_partition: 'standard',
  };
  assert.equal(supports(cfg), true);
  assert.equal(supports({ ...cfg, duration_ms: 1000 }), false);
  assert.equal(supports({ ...cfg, ruleset_version: 1 }), false);

  const seed = '0123456789abcdef0123456789abcdef';
  const rounds = [];
  for (let r = 1; r <= 10; r += 1) {
    const challenge = rankedChallenge(seed, r);
    if (challenge.input_kind === 'none') {
      rounds.push({
        round_id: r, microgame_id: challenge.microgame_id, challenge_digest: challenge.challenge_digest,
        outcome: 'success', active_elapsed_ms: challenge.duration_ms, inputs: [], pause_intervals: [],
      });
    } else if (challenge.input_kind === 'tap') {
      rounds.push({
        round_id: r, microgame_id: challenge.microgame_id, challenge_digest: challenge.challenge_digest,
        outcome: 'success', active_elapsed_ms: 180,
        inputs: [{ x: challenge.x, y: challenge.y, at_ms: 180 }], pause_intervals: [],
      });
    } else {
      rounds.push({
        round_id: r, microgame_id: challenge.microgame_id, challenge_digest: challenge.challenge_digest,
        outcome: 'success', active_elapsed_ms: 220,
        inputs: [{ x: challenge.expected, y: 0, at_ms: 220 }], pause_intervals: [],
      });
    }
  }
  const verified = replay(cfg, seed, rounds, {
    ticket: 'a'.repeat(64), ruleset_version: 2, final_score: 10, rounds: [],
    session_duration_ms: rounds.reduce((sum, row) => sum + row.active_elapsed_ms, 0),
    completion_reason: 'completed', idempotency_key: 'abcdefgh',
  });
  assert.equal(verified.score, 10);
  assert.equal(replay(cfg, seed, rounds.slice(0, 9), {
    ticket: 'a'.repeat(64), ruleset_version: 2, final_score: 9, rounds: [],
    session_duration_ms: 1080, completion_reason: 'completed', idempotency_key: 'abcdefgh',
  }), null);
});
