const assert = require('node:assert/strict');
const { test } = require('node:test');
const { randomBytes, randomUUID } = require('node:crypto');
const { PrismaClient } = require('@prisma/client');
const { DuelsService } = require('../dist/social/duels.service');
const { CompetitionService } = require('../dist/competitive-runs/competition.service');
const { MatchmakingService } = require('../dist/matchmaking/matchmaking.service');
const { simulateBot } = require('../dist/matchmaking/ai-bots');

const url = process.env.OS10_TEST_DATABASE_URL;

function harness(db, flags = {}) {
  const config = {
    gameCatalog: () => process.env.FULL_GAME_CATALOG_FROM ? 3 : undefined,
    require(feature) { if (flags[feature] === false) { const e = new Error('off'); e.code = 'FEATURE_DISABLED'; throw e; } },
    enabled(feature) { return flags[feature] !== false; },
    ticketSigningKey: Buffer.from('local-e2e-key-at-least-32-bytes-long'),
    matchmakingTimeoutSeconds: 15, matchmakingBotFallbackSeconds: 15, aiBattleRoundCount: 10,
  };
  const redis = {
    async rate() {},
    client: {
      async incr() { return 1; }, async expire() { return 1; }, async set() { return 'OK'; },
      async eval() { return 1; }, async del() { return 1; }, async get() { return null; }, async mGet(k) { return k.map(() => null); },
    },
  };
  const competition = new CompetitionService(db, config, redis,
    { async invalidatePartition() {}, async invalidateFriends() {} },
    { async applyAcceptedMatch() { return {}; }, async applyAbandonPenalty() { return {}; }, async invalidateRpBoards() {} },
    { async ensureToday() { return {}; }, async applyOfficialRewards() { return { rewards: {} }; } },
    { async reconcile() {}, async bindSeasonToConfig(c) { return c; }, async resolveTicketSeasonId() { return null; },
      async applySeasonMatch() {}, async applySeasonAbandon() {}, async ensurePlayerRatingTx() {} },
    { async recordAcceptedRun() {}, async resolveIfReady() {} });
  const duels = new DuelsService(db, config, redis, competition);
  competition.duels = duels;
  return new MatchmakingService(db, config, redis, duels);
}

async function player(db, created, rp) {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const suffix = Array.from(randomBytes(6), (b) => alphabet[b % alphabet.length]).join('');
  const row = await db.player.create({ data: { publicCode: 'OS-' + suffix, profile: { create: { displayName: 'P' + suffix } } } });
  if (rp != null) await db.rankedRating.create({ data: { playerId: row.id, ratingPoints: rp } });
  created.push(row.id);
  return row;
}

const key = () => 'k' + randomUUID().replace(/-/g, '');
const age = (db, id, ms) => db.matchTicket.update({ where: { id }, data: { createdAt: new Date(Date.now() - ms) } });

// FULL_GAME_CATALOG_FROM=2020-01-01 runs this suite with the full game catalog.
const { matchGames } = require('../dist/competitive-runs/catalog');
const full = process.env.FULL_GAME_CATALOG_FROM ? { catalog: 3 } : {};

test('OS-37 matchmaking: real pairing, fallback, keep searching, cancel, race, isolation', { skip: !url }, async () => {
  const db = new PrismaClient({ datasourceUrl: url });
  const mm = harness(db);
  const created = [];
  try {
    // Two real players with close skill match each other into one verified duel.
    const [a, b] = await Promise.all([player(db, created, 1000), player(db, created, 1050)]);
    const ta = await mm.enqueue(a.id, { idempotency_key: key() });
    assert.equal(ta.state, 'SEARCHING');
    const tb = await mm.enqueue(b.id, { idempotency_key: key() });
    assert.equal(tb.state, 'MATCH_FOUND');
    const ta2 = await mm.poll(a.id, ta.id);
    assert.equal(ta2.state, 'MATCH_FOUND');
    assert.equal(ta2.session_id, tb.session_id);
    const sa = await mm.session(a.id, ta2.session_id);
    assert.equal(sa.kind, 'REAL');
    assert.equal(sa.opponent.is_bot, false);
    assert.ok(sa.duel_id);
    const duel = await db.duel.findUnique({ where: { id: sa.duel_id } });
    assert.equal(duel.state, 'ACCEPTED');
    // One active session per user: a new search is refused until this match is played.
    await assert.rejects(mm.enqueue(a.id, { idempotency_key: key() }), { code: 'MATCH_SESSION_ACTIVE' });
    // Reconnect returns the same session.
    assert.equal((await mm.active(a.id)).session.id, sa.id);
    // Start issues a verified duel run with the shared seed.
    const started = await mm.start(a.id, sa.id);
    assert.equal(started.session.state, 'IN_PROGRESS');
    assert.equal(started.run.seed, duel.seed);

    // Far skill apart: no match in the first 5 s, matched once the window widens.
    const [c, d] = await Promise.all([player(db, created, 1000), player(db, created, 1300)]);
    const tc = await mm.enqueue(c.id, { idempotency_key: key() });
    const td = await mm.enqueue(d.id, { idempotency_key: key() });
    assert.equal(td.state, 'SEARCHING');
    await age(db, td.id, 6_000);
    assert.equal((await mm.poll(d.id, td.id)).state, 'MATCH_FOUND');
    assert.equal((await mm.poll(c.id, tc.id)).state, 'MATCH_FOUND');

    // Idempotent enqueue: same key returns the same ticket; one searching ticket per player.
    const e = await player(db, created, 5000);
    const k1 = key();
    const te = await mm.enqueue(e.id, { idempotency_key: k1, auto_bot_fallback: false });
    assert.equal((await mm.enqueue(e.id, { idempotency_key: k1 })).id, te.id);
    assert.equal((await mm.enqueue(e.id, { idempotency_key: key() })).id, te.id);
    // Timeout without pre-enabled fallback: offer, then keep searching hides the offer.
    await age(db, te.id, 16_000);
    const offered = await mm.poll(e.id, te.id);
    assert.equal(offered.state, 'SEARCHING');
    assert.equal(offered.fallback_offered, true);
    const kept = await mm.keepSearching(e.id, te.id);
    assert.equal(kept.fallback_offered, false);
    // Cancel ends the search; a cancelled ticket can never become a match.
    assert.equal((await mm.cancel(e.id, te.id)).state, 'CANCELLED');
    assert.equal((await mm.acceptBot(e.id, te.id)).state, 'CANCELLED');

    // Pre-enabled fallback: bot match at 15 s.
    const f = await player(db, created, 9000);
    const tf = await mm.enqueue(f.id, { idempotency_key: key(), auto_bot_fallback: true });
    await age(db, tf.id, 15_500);
    const fell = await mm.poll(f.id, tf.id);
    assert.equal(fell.state, 'AI_FALLBACK');
    const botSession = await mm.session(f.id, fell.session_id);
    assert.equal(botSession.kind, 'BOT');
    assert.equal(botSession.opponent.is_bot, true);
    assert.equal(botSession.affects_ranked, false);

    // Ranked / PvP isolation + idempotent rewards for the bot match.
    const before = await db.rankedRating.findUnique({ where: { playerId: f.id } });
    await mm.start(f.id, botSession.id);
    const payload = { score: 7, correct: 7, incorrect: 2, timeouts: 1, average_reaction_ms: 520 };
    const done = await mm.completeBot(f.id, botSession.id, payload);
    const again = await mm.completeBot(f.id, botSession.id, payload);
    assert.equal(again.replayed, true);
    assert.equal(again.xp_awarded, done.xp_awarded);
    const bot = simulateBot(botSession.seed, botSession.opponent.difficulty);
    assert.equal(done.bot.score, bot.score);
    const stats = await mm.aiStats(f.id);
    assert.equal(stats.played, 1, 'replay does not count twice');
    assert.deepEqual(await db.rankedRating.findUnique({ where: { playerId: f.id } }), before);
    assert.equal(await db.playerDuelStats.count({ where: { playerId: f.id } }), 0);
    assert.equal(await db.competitiveScore.count({ where: { playerId: f.id } }), 0);
    assert.equal(await db.rankedRatingEvent.count({ where: { playerId: f.id } }), 0);
    const tampered = await mm.completeBot(f.id, botSession.id, { ...payload, score: 9, correct: 9, incorrect: 0 });
    assert.equal(tampered.player.score, 7, 'replay returns the stored result, not the new body');
    await assert.rejects(mm.completeBot(f.id, botSession.id, { score: 11, correct: 11, incorrect: 0, timeouts: 0 }),
      { code: 'INVALID_RESULT' });

    // XP daily cap: many direct AI battles never exceed 150 XP in a day.
    let xp = done.xp_awarded;
    for (let i = 0; i < 6; i += 1) {
      const s = await mm.createAiSession(f.id, { idempotency_key: key(), difficulty: 'easy' });
      await mm.start(f.id, s.id);
      xp += (await mm.completeBot(f.id, s.id, { score: 10, correct: 10, incorrect: 0, timeouts: 0, average_reaction_ms: 300 })).xp_awarded;
    }
    assert.ok(xp <= 150, `xp ${xp} capped`);
    assert.equal((await mm.aiStats(f.id)).played, 7);

    // Real-vs-bot race: pairing and "Play against AI" fire together; exactly one wins.
    for (let round = 0; round < 5; round += 1) {
      const [g, h] = await Promise.all([player(db, created, 1000 + round), player(db, created, 1000 + round)]);
      const tg = await mm.enqueue(g.id, { idempotency_key: key() });
      const raceA = mm.enqueue(h.id, { idempotency_key: key() });
      const raceB = mm.acceptBot(g.id, tg.id);
      await Promise.allSettled([raceA, raceB]);
      const final = await db.matchTicket.findUnique({ where: { id: tg.id } });
      assert.ok(['MATCH_FOUND', 'AI_FALLBACK'].includes(final.state));
      const sessions = await db.matchSession.count({ where: { OR: [{ playerAId: g.id }, { playerBId: g.id }] } });
      assert.equal(sessions, 1, 'never both a real match and a bot match');
    }

    // Disconnect: a ticket that stops polling expires and is never offered as an opponent.
    const [i1, i2] = await Promise.all([player(db, created, 1200), player(db, created, 1200)]);
    const ti = await mm.enqueue(i1.id, { idempotency_key: key() });
    await db.matchTicket.update({ where: { id: ti.id }, data: { lastSeenAt: new Date(Date.now() - 9_000) } });
    const tj = await mm.enqueue(i2.id, { idempotency_key: key() });
    assert.equal(tj.state, 'SEARCHING', 'backgrounded ticket is not matched');
    await db.matchTicket.update({ where: { id: ti.id }, data: { lastSeenAt: new Date(Date.now() - 25_000) } });
    assert.equal((await mm.poll(i1.id, ti.id)).state, 'EXPIRED');
    assert.equal((await mm.cancel(i2.id, tj.id)).state, 'CANCELLED');

    // Leaving a bot match cancels it and counts nothing.
    const left = await mm.createAiSession(i1.id, { idempotency_key: key(), difficulty: 'hard' });
    assert.equal((await mm.leave(i1.id, left.id)).state, 'CANCELLED');
    assert.equal((await mm.aiStats(i1.id)).played, 0);

    // Feature flags: everything is off unless the server enables it.
    const off = harness(db, { FEATURE_QUICK_MATCH: false, FEATURE_AI_BATTLE: false });
    await assert.rejects(off.enqueue(i1.id, { idempotency_key: key() }), { code: 'FEATURE_DISABLED' });
    await assert.rejects(off.createAiSession(i1.id, { idempotency_key: key() }), { code: 'FEATURE_DISABLED' });
  } finally {
    await db.player.deleteMany({ where: { id: { in: created } } });
    await db.$disconnect();
  }
});

test('match setup: identical rules pair, others wait, AI fallback and duels keep the locked rules', { skip: !url }, async () => {
  const db = new PrismaClient({ datasourceUrl: url });
  const mm = harness(db);
  const created = [];
  const hard2 = { difficulty: 'hard', round_duration_ms: 2000 };
  try {
    // Different settings never meet, even at the same skill; the same settings do.
    const [a, b, c] = await Promise.all([player(db, created, 1000), player(db, created, 1000), player(db, created, 1000)]);
    const ta = await mm.enqueue(a.id, { idempotency_key: key(), rules: hard2 });
    const tb = await mm.enqueue(b.id, { idempotency_key: key(), rules: { difficulty: 'easy', round_duration_ms: 2000 } });
    assert.equal(tb.state, 'SEARCHING');
    const tc = await mm.enqueue(c.id, { idempotency_key: key(), rules: hard2 });
    assert.equal(tc.state, 'MATCH_FOUND');
    assert.equal((await mm.poll(a.id, ta.id)).state, 'MATCH_FOUND');
    const session = await mm.session(a.id, tc.session_id);
    assert.deepEqual(session.rules, { ...hard2, rounds: 10 });
    const duel = await db.duel.findUnique({ where: { id: session.duel_id } });
    assert.equal(duel.difficulty, 'hard');
    assert.equal(duel.roundDurationMs, 2000);
    // Both players receive the same server rounds with the selected time limit.
    const runA = (await mm.start(a.id, session.id)).run;
    const runC = (await mm.start(c.id, session.id)).run;
    assert.deepEqual(runA.rounds, runC.rounds);
    assert.ok(runA.rounds.every((round) => round.duration_ms === 2000));
    assert.deepEqual(runA.match_rules, { ...hard2, rounds: 10, ...full });
    assert.equal((await mm.cancel(b.id, tb.id)).state, 'CANCELLED');

    // Invalid settings are refused before anything is created.
    await assert.rejects(mm.enqueue(b.id, { idempotency_key: key(), rules: { difficulty: 'insane', round_duration_ms: 2000 } }),
      { code: 'INVALID_MATCH_RULES' });
    await assert.rejects(mm.createAiSession(b.id, { idempotency_key: key(), rules: { difficulty: 'easy', round_duration_ms: 2500 } }),
      { code: 'INVALID_MATCH_RULES' });

    // AI fallback keeps the chosen settings and never touches ranked RP.
    const d = await player(db, created, 9500);
    const td = await mm.enqueue(d.id, { idempotency_key: key(), auto_bot_fallback: true, rules: { difficulty: 'expert', round_duration_ms: 5000 } });
    await age(db, td.id, 15_500);
    const fell = await mm.poll(d.id, td.id);
    assert.equal(fell.state, 'AI_FALLBACK');
    const bot = await mm.session(d.id, fell.session_id);
    assert.deepEqual(bot.rules, { difficulty: 'expert', round_duration_ms: 5000, rounds: 10, ...full });
    assert.equal(bot.round_manifest.length, 10);
    assert.ok(bot.round_manifest.every((round) => round.duration_ms === 5000));
    assert.equal(bot.affects_ranked, false);
    const before = await db.rankedRating.findUnique({ where: { playerId: d.id } });
    await mm.start(d.id, bot.id);
    await mm.completeBot(d.id, bot.id, { score: 6, correct: 6, incorrect: 3, timeouts: 1, average_reaction_ms: 600 });
    assert.equal((await db.rankedRating.findUnique({ where: { playerId: d.id } })).ratingPoints, before.ratingPoints);

    // Legacy clients (no rules) still match each other and get legacy rounds.
    const [e, f] = await Promise.all([player(db, created, 1000), player(db, created, 1000)]);
    await mm.enqueue(e.id, { idempotency_key: key() });
    const tf = await mm.enqueue(f.id, { idempotency_key: key() });
    assert.equal(tf.state, 'MATCH_FOUND');
    assert.equal((await mm.session(f.id, tf.session_id)).rules, null);
  } finally {
    await db.player.deleteMany({ where: { id: { in: created } } });
    await db.$disconnect();
  }
});

test('match setup: friend duel invitations show and lock the chosen rules', { skip: !url }, async () => {
  const db = new PrismaClient({ datasourceUrl: url });
  const duels = harness(db).duels;
  const created = [];
  try {
    const [a, b] = await Promise.all([player(db, created, null), player(db, created, null)]);
    const [low, high] = [a.id, b.id].sort();
    await db.friendship.create({ data: { lowId: low, highId: high } });
    await assert.rejects(duels.invite(a.id, { player_id: b.id, rules: { difficulty: 'easy', round_duration_ms: 0 } }),
      { code: 'INVALID_MATCH_RULES' });
    const invited = await duels.invite(a.id, { player_id: b.id, rules: { difficulty: 'easy', round_duration_ms: 1000 } });
    const rules = { difficulty: 'easy', round_duration_ms: 1000, rounds: 10 };
    assert.deepEqual(invited.rules, rules);
    // The invitee sees the rules before accepting.
    assert.deepEqual((await duels.duel(b.id, invited.id)).rules, rules);
    await duels.respond(b.id, invited.id, 'ACCEPTED');
    const run = await duels.start(b.id, invited.id);
    assert.ok(run.rounds.every((round) => round.duration_ms === 1000 && matchGames({ ...rules, ...full }).includes(round.microgame_id)));
  } finally {
    await db.player.deleteMany({ where: { id: { in: created } } });
    await db.$disconnect();
  }
});
