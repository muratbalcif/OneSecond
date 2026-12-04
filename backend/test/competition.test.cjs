const { test } = require('node:test');
const assert = require('node:assert/strict');
const { dailyId, dailySeed, supports, partition, roundManifest, replay, DAILY_SESSION_DURATION_MS } = require('../dist/competitive-runs/rules');
const { rankedChallenge } = require('../dist/competitive-runs/catalog');

const cfg = { mode_id: 'classic', ruleset_version: 1, duration_ms: 1000, client_version: '1.0',
  capability_partition: 'one_handed', assistance_partition: 'standard' };
const seed = '0123456789abcdef0123456789abcdef';

function evidence(index, success = true) {
  const target = roundManifest(seed, index);
  return { round_id: index, microgame_id: 'tap_target', challenge_digest: target.challenge_digest,
    outcome: success ? 'success' : 'failed', active_elapsed_ms: success ? 120 : 1000,
    inputs: success ? [{ x: target.x, y: target.y, at_ms: 120 }] : [], pause_intervals: [] };
}

function summary(score = 1, duration = 1120, reason = 'failed') {
  return { ruleset_version: 1, final_score: score, session_duration_ms: duration, completion_reason: reason };
}

test('canonical SHA-256 target matches its frozen cross-language fixture', () => {
  assert.deepEqual(roundManifest(seed, 1), {
    round_id: 1, microgame_id: 'tap_target', x: 323, y: 656, radius: 120,
    challenge_digest: 'f9a332c9ba5b9fcb67ec740b128d09d55211064501b65690c71ac7d489d115a4',
  });
});

test('classic requires first failure and derives the score from validated events', () => {
  const rounds = [evidence(1), evidence(2, false)];
  assert.deepEqual(replay(cfg, seed, rounds, summary()), { score: 1, active: 1120, suspicious: false });
  assert.equal(replay(cfg, seed, rounds, summary(2)), null);
  assert.equal(replay(cfg, seed, [rounds[1], rounds[0]], summary()), null);
  assert.equal(replay(cfg, seed, [rounds[0], rounds[0]], summary()), null);
  assert.equal(replay(cfg, seed, [...rounds, evidence(3)], summary(2, 1240)), null);
  assert.equal(replay(cfg, seed, [rounds[0]], summary(1, 120)), null);
});

test('hits outside the target, timestamp overflow and challenge tampering are rejected', () => {
  const first = evidence(1);
  const failed = evidence(2, false);
  assert.equal(replay(cfg, seed, [{ ...first, challenge_digest: 'wrong' }, failed], summary()), null);
  assert.equal(replay(cfg, seed, [{ ...first, inputs: [{ x: 0, y: 0, at_ms: 120 }] }, failed], summary()), null);
  assert.equal(replay(cfg, seed, [{ ...first, active_elapsed_ms: 1000,
    inputs: [{ ...first.inputs[0], at_ms: 1000 }] }, failed], summary(1, 2000)), null);
});

test('pause intervals remain bounded and excluded from active deadlines', () => {
  const paused = { ...evidence(1), pause_intervals: [{ start_ms: 100, end_ms: 400 }] };
  const rounds = [paused, evidence(2, false)];
  assert.equal(replay(cfg, seed, rounds, summary()), null);
  assert.deepEqual(replay(cfg, seed, rounds, summary(1, 1420)), { score: 1, active: 1120, suspicious: false });
});

test('survival requires three failures and fixed-length daily requires all ten rounds', () => {
  assert.equal(replay({ ...cfg, mode_id: 'survival' }, seed, [evidence(1, false)], summary(0, 1000)), null);
  assert.equal(replay({ ...cfg, mode_id: 'survival' }, seed, [1, 2, 3].map((i) => evidence(i, false)),
    summary(0, 3000)).score, 0);
  const daily = {
    ...cfg, mode_id: 'daily', duration_ms: DAILY_SESSION_DURATION_MS, ruleset_version: 2,
    challenge_id: dailyId(new Date('2026-11-30T12:00:00Z'), DAILY_SESSION_DURATION_MS),
  };
  assert.ok(supports(daily));
  const dailySeedValue = dailySeed(daily.challenge_id);
  assert.ok(dailySeedValue.match(/^[a-f0-9]{32}$/));
  const dailyRounds = Array.from({ length: 10 }, (_, i) => {
    const challenge = rankedChallenge(dailySeedValue, i + 1);
    if (challenge.input_kind === 'none') {
      return {
        round_id: i + 1, microgame_id: challenge.microgame_id, challenge_digest: challenge.challenge_digest,
        outcome: 'success', active_elapsed_ms: challenge.duration_ms, inputs: [], pause_intervals: [],
      };
    }
    if (challenge.input_kind === 'tap') {
      return {
        round_id: i + 1, microgame_id: challenge.microgame_id, challenge_digest: challenge.challenge_digest,
        outcome: 'success', active_elapsed_ms: 180,
        inputs: [{ x: challenge.x, y: challenge.y, at_ms: 180 }], pause_intervals: [],
      };
    }
    return {
      round_id: i + 1, microgame_id: challenge.microgame_id, challenge_digest: challenge.challenge_digest,
      outcome: 'success', active_elapsed_ms: 220,
      inputs: [{ x: challenge.expected, y: 0, at_ms: 220 }], pause_intervals: [],
    };
  });
  assert.equal(replay(daily, dailySeedValue, dailyRounds.slice(0, 1), {
    ...summary(1, 120, 'completed'), ruleset_version: 2,
  }), null);
  assert.equal(replay(daily, dailySeedValue, dailyRounds, {
    ...summary(10, dailyRounds.reduce((sum, row) => sum + row.active_elapsed_ms, 0), 'completed'),
    ruleset_version: 2,
  }).score, 10);
});

test('partitions isolate durations and fail closed for unsupported ranked settings', () => {
  assert.notEqual(partition(cfg), partition({ ...cfg, duration_ms: 5000 }));
  assert.ok(supports({ ...cfg, mode_id: 'extreme' }));
  assert.ok(!supports({ ...cfg, mode_id: 'extreme', duration_ms: 5000 }));
  assert.ok(!supports({ ...cfg, mode_id: 'zen' }));
  assert.ok(!supports({ ...cfg, assistance_partition: 'adaptive' }));
  assert.ok(!supports({ ...cfg, mode_id: 'marathon' }));
});
