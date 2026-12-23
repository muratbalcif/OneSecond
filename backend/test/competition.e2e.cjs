const { test } = require('node:test');
const assert = require('node:assert/strict');
const { PrismaClient } = require('@prisma/client');
const { CompetitionService } = require('../dist/competitive-runs/competition.service');
const { LeaderboardService } = require('../dist/leaderboards/leaderboards.service');
const { dailyId, roundManifest, sha256 } = require('../dist/competitive-runs/rules');

const cfg = { mode_id: 'classic', duration_ms: 1000, ruleset_version: 1,
  client_version: '1.0', capability_partition: 'one_handed', assistance_partition: 'standard' };
const dbUrl = process.env.OS10_TEST_DATABASE_URL;
const flags = { require() {}, gameCatalog: () => process.env.FULL_GAME_CATALOG_FROM ? 3 : undefined, ticketSigningKey: Buffer.alloc(32, 21) };
const rate = { async rate() {} };
const redis = {
  client: {
    async get() { return null; },
    async set() { return 'OK'; },
    async incr() { return 1; },
  },
};

test('PostgreSQL persists accepted scores, ranks ties, isolates durations, and rejects reused tickets', { skip: !dbUrl }, async () => {
  const db = new PrismaClient({ datasourceUrl: dbUrl });
  const created = [];
  async function player(code, country) {
    const row = await db.player.create({ data: { publicCode: code,
      profile: { create: { displayName: 'Competitive fixture', country } },
      progression: { create: { snapshot: { profile: { total_xp: 250 } } } } } });
    created.push(row.id);
    return row.id;
  }
  const ranking = new LeaderboardService(db, flags, redis);
  const ratings = {
    async applyAcceptedMatch() {
      return {
        previous_rating: 0, rating_delta: 0, current_rating: 0,
        previous_league: 'bronze', current_league: 'bronze',
        promoted: false, demoted: false, formula_version: 1,
        stats: { correct: 0, incorrect: 0, timeouts: 0, average_reaction_ms: null, accuracy: 0, duration_ms: 2000 },
      };
    },
    async applyAbandonPenalty() {
      return {
        previous_rating: 0, rating_delta: -15, current_rating: 0,
        previous_league: 'bronze', current_league: 'bronze',
        promoted: false, demoted: false, formula_version: 1,
        stats: { correct: 0, incorrect: 0, timeouts: 0, average_reaction_ms: null, accuracy: 0, duration_ms: 3000 },
      };
    },
    async invalidateRpBoards() {},
  };
  const daily = {
    async ensureToday() { return {}; },
    async applyOfficialRewards() {
      return { first_daily_completion: true, rewards: { completion_sc: 50, milestone_sc: 0, total_sc: 50, milestones_claimed: [] }, streak: null };
    },
  };
  const seasons = {
    async reconcile() {},
    async bindSeasonToConfig(config) { return config; },
    async resolveTicketSeasonId() { return null; },
    async applySeasonMatch() {},
    async applySeasonAbandon() {},
    async ensurePlayerRatingTx() {},
  };
  const service = new CompetitionService(db, flags, rate, ranking, ratings, daily, seasons);
  try {
    const first = await player('OS-CPTE22', 'TR');
    const second = await player('OS-CPTE23', 'US');
    const blocked = await player('OS-CPTE24', 'TR');
    const other = await player('OS-CPTE25', 'TR');
    async function finish(actor, configuration, score, status = 'ACCEPTED', daily = false) {
      const run = await service.issue(actor, configuration);
      const rounds = [];
      const expected = daily ? 10 : score + 1;
      for (let r = 1; r <= expected; r++) {
        const target = roundManifest(run.seed, r);
        const success = r <= score;
        rounds.push({ round_id: r, microgame_id: 'tap_target', challenge_digest: target.challenge_digest,
          outcome: success ? 'success' : 'failed', active_elapsed_ms: success ? 120 : configuration.duration_ms,
          inputs: success ? [{ x: target.x, y: target.y, at_ms: 120 }] : [], pause_intervals: [] });
      }
      const active = rounds.reduce((elapsed, round) => elapsed + round.active_elapsed_ms, 0);
      await db.competitiveRun.update({ where: { id: run.run_id }, data: { issuedAt: new Date(Date.now() - active - 1000) } });
      const previous_digest = '';
      const digest = sha256(JSON.stringify([previous_digest, 0, [rounds[0]]]));
      await service.chunk(actor, run.run_id, { ticket: run.ticket, index: 0, previous_digest, digest, rounds: [rounds[0]] });
      await assert.rejects(() => service.submit(actor, run.run_id, { ticket: 'f'.repeat(64) }), { code: 'INVALID_TICKET' });
      await assert.rejects(() => service.status(actor === first ? second : first, run.run_id), { code: 'RUN_NOT_FOUND' });
      const payload = { ticket: run.ticket, ruleset_version: 1, final_score: status === 'ACCEPTED' ? score : score + 1,
        rounds: rounds.slice(1), session_duration_ms: active, completion_reason: daily ? 'completed' : 'failed',
        idempotency_key: 'integration-run' };
      const receipt = await service.submit(actor, run.run_id, payload);
      assert.equal(receipt.status, status);
      assert.deepEqual(await service.submit(actor, run.run_id, payload), receipt);
      await assert.rejects(() => service.submit(actor, run.run_id, { ...payload, idempotency_key: 'different-key' }), { code: 'TICKET_USED' });
      return receipt;
    }
    await finish(first, cfg, 1);
    await finish(second, cfg, 1);
    await finish(blocked, cfg, 2);
    await finish(other, { ...cfg, duration_ms: 5000 }, 4);
    await finish(other, cfg, 3, 'REJECTED');
    await db.playerBlock.create({ data: { blockerId: blocked, blockedId: first } });
    const [lowId, highId] = [first, second].sort();
    await db.friendship.create({ data: { lowId, highId } });
    await db.playerCredential.create({ data: { playerId: first, username: 'Cpt_E22', normalizedUsername: 'cpt_e22', passwordHash: 'x', recoveryCodeHash: 'x' } });
    const query = { mode_id: 'classic', duration_ms: '1000' };
    const global = await ranking.board(first, query);
    assert.deepEqual(global.entries.map((row) => [row.public_code, row.rank, row.score]),
      [['OS-CPTE22', 1, 1], ['OS-CPTE23', 1, 1]]);
    assert.deepEqual(global.entries.map((row) => row.display_name), ['Cpt_E22', 'Competitive fixture']);
    assert.equal(global.entries[0].country, 'TR');
    assert.equal(global.entries[0].level, 3);
    assert.deepEqual((await ranking.board(first, { ...query, scope: 'friends' })).entries, global.entries);
    assert.equal((await ranking.board(first, { ...query, scope: 'country' })).entries.length, 1);
    assert.deepEqual((await ranking.board(first, query, 'self')).entries, [global.entries[0]]);
    assert.equal((await ranking.board(first, { ...query, period: 'daily' })).entries.length, 2);
    assert.equal((await ranking.board(first, { ...query, period: 'weekly' })).entries.length, 2);

    // Online daily catalog v2 completion / rewards are covered by daily.e2e.cjs.
  } finally {
    await db.player.deleteMany({ where: { id: { in: created } } });
    await db.$disconnect();
  }
});
