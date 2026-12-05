const { test } = require('node:test');
const assert = require('node:assert/strict');
const bots = require('../dist/matchmaking/ai-bots');
const { skillWindow } = require('../dist/matchmaking/matchmaking.service');
const { FEATURES } = require('../dist/common/features');

const SEED = '0123456789abcdef0123456789abcdef';

test('OS-37 bot table matches the spec', () => {
  const p = bots.BOT_PROFILES;
  assert.deepEqual(bots.AI_DIFFICULTIES, ['easy', 'normal', 'hard', 'expert', 'legendary']);
  assert.deepEqual([p.easy.name, p.normal.name, p.hard.name, p.expert.name, p.legendary.name],
    ['Pixel Bot', 'Nova Bot', 'Cyber Bot', 'Phantom AI', 'Omega AI']);
  assert.deepEqual(p.easy.reaction_ms, [650, 1200]);
  assert.deepEqual(p.normal.reaction_ms, [400, 850]);
  assert.deepEqual(p.hard.reaction_ms, [280, 600]);
  assert.deepEqual(p.expert.reaction_ms, [190, 420]);
  assert.deepEqual(p.legendary.reaction_ms, [130, 320]);
  assert.deepEqual(p.easy.accuracy, [0.55, 0.70]);
  assert.deepEqual(p.legendary.accuracy, [0.95, 0.99]);
  assert.deepEqual(Object.values(p).map((x) => x.color), ['#34D399', '#22D3EE', '#C084FC', '#FCD34D', '#F472B6']);
});

test('every bot fits every catalog time limit and human reaction floor', () => {
  assert.deepEqual(bots.validateProfiles(), []);
});

test('bot simulation is deterministic and pinned to the Godot engine (golden values)', () => {
  assert.equal(bots.botUnit(SEED, 'easy', 1, 1), 0.6813822176773101);
  const golden = { easy: [9, 950], normal: [7, 629], hard: [9, 366], expert: [10, 339], legendary: [9, 226] };
  for (const [difficulty, [score, reaction]] of Object.entries(golden)) {
    const a = bots.simulateBot(SEED, difficulty);
    assert.deepEqual(a, bots.simulateBot(SEED, difficulty));
    assert.equal(a.score, score, difficulty);
    assert.equal(a.average_reaction_ms, reaction, difficulty);
    assert.equal(a.rounds.length, 10);
  }
});

test('bots neither always win nor always lose, and harder bots score higher on average', () => {
  const means = [];
  for (const difficulty of bots.AI_DIFFICULTIES) {
    const scores = Array.from({ length: 300 }, (_, i) => bots.simulateBot(i.toString(16).padStart(32, '0'), difficulty).score);
    assert.ok(Math.min(...scores) < Math.max(...scores), `${difficulty} has variance`);
    assert.ok(Math.min(...scores) < 10, `${difficulty} can lose a round`);
    means.push(scores.reduce((a, b) => a + b, 0) / scores.length);
  }
  for (let i = 1; i < means.length; i += 1) assert.ok(means[i] > means[i - 1]);
  // A steady 8/10 player both beats and loses to Hard.
  const hard = Array.from({ length: 300 }, (_, i) => bots.simulateBot(i.toString(16).padStart(32, '0'), 'hard').score);
  assert.ok(hard.some((s) => s < 8) && hard.some((s) => s > 8));
});

test('bot reactions stay inside each microgame window', () => {
  for (const difficulty of bots.AI_DIFFICULTIES) {
    for (let i = 0; i < 50; i += 1) {
      for (const round of bots.simulateBot(i.toString(16).padStart(32, '0'), difficulty).rounds) {
        assert.ok(round.reaction_ms <= 3000 && round.reaction_ms >= 80);
      }
    }
  }
});

test('adaptive difficulty follows skill and recent results', () => {
  assert.equal(bots.adaptiveDifficulty({}), 'normal');
  assert.equal(bots.adaptiveDifficulty({ level: 1, average_reaction_ms: 950, success_rate: 0.5 }), 'easy');
  assert.equal(bots.adaptiveDifficulty({ level: 40, average_reaction_ms: 300, success_rate: 0.98, rating_points: 2200 }), 'legendary');
  const mid = { level: 12, average_reaction_ms: 650, success_rate: 0.75 };
  const base = bots.AI_DIFFICULTIES.indexOf(bots.adaptiveDifficulty(mid));
  assert.equal(bots.AI_DIFFICULTIES.indexOf(bots.adaptiveDifficulty({ ...mid, recent_results: ['WIN', 'WIN', 'WIN'] })), base + 1);
  assert.equal(bots.AI_DIFFICULTIES.indexOf(bots.adaptiveDifficulty({ ...mid, recent_results: ['LOSS', 'LOSS', 'LOSS'] })), base - 1);
});

test('skill window widens 5 s and at the timeout', () => {
  assert.equal(skillWindow(0, 15_000), 100);
  assert.equal(skillWindow(4_999, 15_000), 100);
  assert.equal(skillWindow(5_000, 15_000), 400);
  assert.ok(skillWindow(15_000, 15_000) > 10_000);
});

test('OS-37 flags exist and AI ranked matches cannot be enabled', () => {
  for (const flag of ['FEATURE_QUICK_MATCH', 'FEATURE_AI_BATTLE', 'FEATURE_AI_MATCHMAKING_FALLBACK',
    'FEATURE_AI_ADAPTIVE_DIFFICULTY', 'FEATURE_AI_RANKED_MATCHES']) assert.ok(FEATURES.includes(flag));
  const saved = { ...process.env };
  try {
    Object.assign(process.env, {
      DATABASE_URL: 'postgresql://x@127.0.0.1/x', REDIS_URL: 'redis://127.0.0.1:1',
      FEATURE_ONLINE_AUTH: 'true', FIREBASE_PROJECT_ID: 'demo-test', FEATURE_AI_RANKED_MATCHES: 'true',
    });
    delete require.cache[require.resolve('../dist/config/config')];
    const { Config } = require('../dist/config/config');
    assert.throws(() => new Config(), /FEATURE_AI_RANKED_MATCHES/);
    process.env.FEATURE_AI_RANKED_MATCHES = 'false';
    const config = new Config();
    assert.equal(config.matchmakingTimeoutSeconds, 15);
    assert.equal(config.matchmakingBotFallbackSeconds, 15);
    assert.equal(config.aiBattleRoundCount, 10);
    assert.equal(config.enabled('FEATURE_QUICK_MATCH'), false, 'off unless the server enables it');
  } finally {
    process.env = saved;
  }
});
