const { test } = require('node:test');
const assert = require('node:assert/strict');
const catalog = require('../dist/competitive-runs/catalog');
const { replay } = require('../dist/competitive-runs/rules');
const { simulateBot } = require('../dist/matchmaking/ai-bots');

const SEED = 'abcdef0123456789abcdef0123456789';
const rules = (difficulty, round_duration_ms) => ({ difficulty, round_duration_ms, rounds: 10 });

test('match rules validate difficulty, duration and the fixed 10 rounds', () => {
  assert.equal(catalog.parseMatchRules(undefined), null);
  assert.deepEqual(catalog.parseMatchRules({ difficulty: 'normal', round_duration_ms: 3000 }), rules('normal', 3000));
  assert.deepEqual(catalog.DEFAULT_MATCH_RULES, rules('normal', 3000));
  for (const bad of [{ difficulty: 'legendary', round_duration_ms: 3000 }, { difficulty: 'easy', round_duration_ms: 2500 },
    { difficulty: 'easy', round_duration_ms: 6000 }, { difficulty: 'easy', round_duration_ms: 3000, rounds: 12 }, 'normal', []]) {
    assert.throws(() => catalog.parseMatchRules(bad), catalog.MatchRulesError, JSON.stringify(bad));
  }
  assert.equal(catalog.matchRulesKey(rules('hard', 2000)), 'hard:2000');
  assert.equal(catalog.matchRulesKey(null), null);
});

test('every difficulty and duration has playable games that fit the round', () => {
  for (const difficulty of catalog.MATCH_DIFFICULTIES) {
    for (const duration of catalog.MATCH_DURATIONS_MS) {
      const games = catalog.matchGames(rules(difficulty, duration));
      assert.ok(games.length >= 2, `${difficulty}:${duration}`);
      for (const id of games) assert.ok(catalog.MIN_ROUND_DURATION_MS[id] <= duration, `${difficulty}:${duration}:${id}`);
    }
  }
  assert.deepEqual(catalog.matchGames(rules('expert', 1000)), ['tap_target', 'dont_tap']);
  assert.ok(!catalog.matchGames(rules('easy', 5000)).includes('quick_math'));
});

test('both players get identical rounds with the selected time limit', () => {
  const r = rules('hard', 4000);
  const a = Array.from({ length: 10 }, (_, i) => catalog.matchRound(SEED, i + 1, r));
  const b = Array.from({ length: 10 }, (_, i) => catalog.matchRound(SEED, i + 1, r));
  assert.deepEqual(a, b);
  for (const round of a) {
    assert.equal(round.duration_ms, 4000);
    assert.ok(catalog.matchGames(r).includes(round.microgame_id));
  }
});

function playAll(challenges) {
  return challenges.map((challenge) => {
    const tap = challenge.input_kind === 'tap';
    const none = challenge.input_kind === 'none';
    return {
      round_id: challenge.round_id, microgame_id: challenge.microgame_id, challenge_digest: challenge.challenge_digest,
      outcome: 'success', active_elapsed_ms: none ? challenge.duration_ms : 300,
      inputs: none ? [] : [{ x: tap ? challenge.x : challenge.expected, y: tap ? challenge.y : 0, at_ms: 300 }],
      pause_intervals: [],
    };
  });
}

test('duel replay grades with the locked rules and rejects legacy evidence for a rules duel', () => {
  const r = rules('expert', 5000);
  const cfg = { mode_id: 'duel', duration_ms: 3000, ruleset_version: catalog.RANKED_CATALOG_VERSION, client_version: '1.0',
    challenge_id: '11111111-1111-4111-8111-111111111111', capability_partition: 'one_handed', assistance_partition: 'standard', match: r };
  const submit = (rounds) => ({ ticket: 'a'.repeat(64), ruleset_version: catalog.RANKED_CATALOG_VERSION, final_score: 10, rounds: [],
    session_duration_ms: rounds.reduce((sum, row) => sum + row.active_elapsed_ms, 0), completion_reason: 'completed' });
  const matched = playAll(Array.from({ length: 10 }, (_, i) => catalog.matchRound(SEED, i + 1, r)));
  assert.equal(replay(cfg, SEED, matched, submit(matched))?.score, 10);
  const legacy = playAll(Array.from({ length: 10 }, (_, i) => catalog.rankedChallenge(SEED, i + 1)));
  assert.equal(replay(cfg, SEED, legacy, submit(legacy)), null);
});

test('AI fallback bots play the selected pool inside the selected round time', () => {
  const r = rules('easy', 2000);
  const bot = simulateBot(SEED, 'hard', 10, undefined, catalog.matchGames(r), 2000);
  for (const round of bot.rounds) {
    assert.ok(catalog.matchGames(r).includes(round.microgame_id));
    assert.ok(round.reaction_ms <= 2000);
  }
});
