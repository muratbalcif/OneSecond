const { test } = require('node:test');
const assert = require('node:assert/strict');
const {
  dailyId, dailySeed, supports, partition, replay, DAILY_SESSION_DURATION_MS, DAILY_CATALOG_VERSION,
} = require('../dist/competitive-runs/rules');
const { rankedChallenge } = require('../dist/competitive-runs/catalog');
const { DAILY_COMPLETION_SC, DAILY_STREAK_MILESTONES, milestonesReached, nextMilestone } = require('../dist/challenges/daily-rewards');

const seedDay = new Date('2026-12-04T12:00:00Z');

test('daily v2 id and seed are deterministic for UTC day', () => {
  const id = dailyId(seedDay, DAILY_SESSION_DURATION_MS);
  assert.equal(id, 'ranked-daily:2026-12-04:v2:3000:one_handed');
  assert.equal(dailySeed(id), dailySeed(id));
  assert.match(dailySeed(id), /^[a-f0-9]{32}$/);
  const later = dailyId(new Date('2026-12-04T23:59:59Z'), DAILY_SESSION_DURATION_MS);
  assert.equal(later, id);
  const next = dailyId(new Date('2026-12-05T00:00:00Z'), DAILY_SESSION_DURATION_MS);
  assert.notEqual(next, id);
});

test('daily catalog supports practice isolation in partitions', () => {
  const official = {
    mode_id: 'daily', duration_ms: 3000, ruleset_version: 2,
    challenge_id: 'ranked-daily:2026-12-04:v2:3000:one_handed',
    client_version: '1.0', capability_partition: 'one_handed', assistance_partition: 'standard',
  };
  const practice = { ...official, category_id: 'practice' };
  assert.equal(supports(official), true);
  assert.equal(supports(practice), true);
  assert.notEqual(partition(official), partition(practice));
  assert.equal(supports({ ...official, ruleset_version: 1 }), false);
  assert.equal(supports({ ...official, duration_ms: 2000 }), false);
});

test('same seed produces identical multi-game rounds for all players', () => {
  const id = dailyId(seedDay);
  const seed = dailySeed(id);
  const first = Array.from({ length: 10 }, (_, i) => rankedChallenge(seed, i + 1));
  const second = Array.from({ length: 10 }, (_, i) => rankedChallenge(seed, i + 1));
  assert.deepEqual(first, second);
  assert.equal(new Set(first.map((row) => row.microgame_id)).size, 10);
});

test('daily rewards and streak milestones are configured', () => {
  assert.equal(DAILY_COMPLETION_SC, 50);
  assert.deepEqual(DAILY_STREAK_MILESTONES.map((row) => row.streak), [3, 7, 14, 30]);
  assert.deepEqual(milestonesReached(2, 3).map((row) => row.streak), [3]);
  assert.deepEqual(milestonesReached(6, 7).map((row) => row.sc), [150]);
  assert.equal(nextMilestone(0).streak, 3);
  assert.equal(nextMilestone(30), null);
});

test('daily catalog replay accepts verified ten-round submissions', () => {
  const cfg = {
    mode_id: 'daily', duration_ms: DAILY_SESSION_DURATION_MS, ruleset_version: DAILY_CATALOG_VERSION,
    challenge_id: dailyId(seedDay), client_version: '1.0',
    capability_partition: 'one_handed', assistance_partition: 'standard',
  };
  const seed = dailySeed(cfg.challenge_id);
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
});
