const { test } = require('node:test');
const assert = require('node:assert/strict');
const { PrismaClient } = require('@prisma/client');
const { CompetitionService } = require('../dist/competitive-runs/competition.service');
const { LeaderboardService } = require('../dist/leaderboards/leaderboards.service');
const { RankedRatingService } = require('../dist/ranked/rating.service');
const { catalogGames, rankedChallenge, ABANDON_PENALTY_RP, RANKED_SESSION_DURATION_MS } = require('../dist/competitive-runs/catalog');
// Same suite for both catalogs: FULL_GAME_CATALOG_FROM=2020-01-01 runs it with the full one.
const games = catalogGames(process.env.FULL_GAME_CATALOG_FROM ? 3 : undefined);
const { sha256 } = require('../dist/competitive-runs/rules');

const dbUrl = process.env.OS10_TEST_DATABASE_URL;
const flags = {
  require() {},
  gameCatalog: () => process.env.FULL_GAME_CATALOG_FROM ? 3 : undefined,
  ticketSigningKey: Buffer.alloc(32, 21),
};
const rate = { async rate() {} };
const redis = {
  client: {
    async get() { return null; },
    async set() { return 'OK'; },
    async incr() { return 1; },
  },
};

const rankedCfg = {
  mode_id: 'ranked', duration_ms: RANKED_SESSION_DURATION_MS, ruleset_version: 2,
  client_version: '1.0', capability_partition: 'one_handed', assistance_partition: 'standard',
};

test('ranked begin/abandon/recovery/expire/duplicate-penalty and multi-game submit', { skip: !dbUrl }, async () => {
  const db = new PrismaClient({ datasourceUrl: dbUrl });
  const created = [];
  const ranking = new LeaderboardService(db, flags, redis);
  const seasons = {
    async reconcile() {},
    async bindSeasonToConfig(config) { return config; },
    async resolveTicketSeasonId() { return null; },
    async applySeasonMatch() {},
    async applySeasonAbandon() {},
    async ensurePlayerRatingTx() {},
  };
  const ratings = new RankedRatingService(db, flags, ranking, seasons);
  const daily = {
    async ensureToday() { return {}; },
    async applyOfficialRewards() {
      return { first_daily_completion: false, rewards: { completion_sc: 0, milestone_sc: 0, total_sc: 0, milestones_claimed: [] }, streak: null };
    },
  };
  const service = new CompetitionService(db, flags, rate, ranking, ratings, daily, seasons);
  try {
    const player = await db.player.create({
      data: {
        publicCode: 'OS-RABD22',
        profile: { create: { displayName: 'Abandon fixture', country: 'TR' } },
        progression: { create: { snapshot: { profile: { total_xp: 100 } } } },
      },
    });
    created.push(player.id);

    // Cancel before start: no RP loss.
    const canceled = await service.issue(player.id, rankedCfg, 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa');
    assert.equal(canceled.ruleset_version, 2);
    assert.equal(canceled.rounds.length, 10);
    const cancelReceipt = await service.abandon(player.id, canceled.run_id, {
      ticket: canceled.ticket, reason: 'player_exit', idempotency_key: 'cancel-before-start',
    });
    assert.equal(cancelReceipt.status, 'ABANDONED');
    assert.equal(cancelReceipt.penalty_applied, false);

    // Intentional abandon after begin applies -15 RP once.
    await db.rankedRating.upsert({
      where: { playerId: player.id },
      create: { playerId: player.id, ratingPoints: 40, league: 'bronze' },
      update: { ratingPoints: 40, league: 'bronze' },
    });
    const started = await service.issue(player.id, rankedCfg, 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb');
    await service.begin(player.id, started.run_id, started.ticket);
    const abandon = await service.abandon(player.id, started.run_id, {
      ticket: started.ticket, reason: 'player_exit', idempotency_key: 'leave-match-1',
    });
    assert.equal(abandon.status, 'ABANDONED');
    assert.equal(abandon.penalty_applied, true);
    assert.equal(abandon.rating.rating_delta, -ABANDON_PENALTY_RP);
    const rating = await db.rankedRating.findUnique({ where: { playerId: player.id } });
    assert.equal(rating.ratingPoints, 40 - ABANDON_PENALTY_RP);

    const duplicate = await service.abandon(player.id, started.run_id, {
      ticket: started.ticket, reason: 'player_exit', idempotency_key: 'leave-match-1',
    });
    assert.equal(duplicate.penalty_applied, true);
    assert.equal(duplicate.rating.rating_delta, -ABANDON_PENALTY_RP);
    const events = await db.rankedRatingEvent.findMany({ where: { competitiveRunId: started.run_id } });
    assert.equal(events.length, 1);
    assert.equal(events[0].eventKind, 'abandon');

    // Network grace allows resume submit.
    await db.rankedRating.update({ where: { playerId: player.id }, data: { ratingPoints: 100, league: 'bronze' } });
    const network = await service.issue(player.id, rankedCfg, 'cccccccccccccccccccccccccccccccc');
    await service.begin(player.id, network.run_id, network.ticket);
    const networkReceipt = await service.abandon(player.id, network.run_id, {
      ticket: network.ticket, reason: 'network', idempotency_key: 'network-grace-1',
    });
    assert.equal(networkReceipt.resumable, true);
    assert.equal(networkReceipt.penalty_applied, false);

    const rounds = [];
    for (let r = 1; r <= 10; r += 1) {
      const challenge = rankedChallenge(network.seed, r, games);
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
    const active = rounds.reduce((sum, row) => sum + row.active_elapsed_ms, 0);
    await db.competitiveRun.update({
      where: { id: network.run_id },
      data: { issuedAt: new Date(Date.now() - active - 1000) },
    });
    const digest = sha256(JSON.stringify(['', 0, [rounds[0]]]));
    await service.chunk(player.id, network.run_id, {
      ticket: network.ticket, index: 0, previous_digest: '', digest, rounds: [rounds[0]],
    });
    const accepted = await service.submit(player.id, network.run_id, {
      ticket: network.ticket, ruleset_version: 2, final_score: 10,
      rounds: rounds.slice(1), session_duration_ms: active, completion_reason: 'completed',
      idempotency_key: 'resume-after-network',
    });
    assert.equal(accepted.status, 'ACCEPTED');
    assert.ok(accepted.rating);

    // Expired ticket: no penalty.
    const expired = await service.issue(player.id, rankedCfg, 'dddddddddddddddddddddddddddddddd');
    await db.competitiveRun.update({
      where: { id: expired.run_id },
      data: { expiresAt: new Date(Date.now() - 1000) },
    });
    const status = await service.status(player.id, expired.run_id);
    assert.equal(status.status, 'EXPIRED');

    // Invalid answer / digest rejected.
    const bad = await service.issue(player.id, rankedCfg, 'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee');
    await service.begin(player.id, bad.run_id, bad.ticket);
    const wrongRounds = Array.from({ length: 10 }, (_, index) => {
      const c = rankedChallenge(bad.seed, index + 1, games);
      return {
        round_id: index + 1, microgame_id: c.microgame_id,
        challenge_digest: '0'.repeat(64),
        outcome: 'success', active_elapsed_ms: Math.min(200, c.duration_ms - 1),
        inputs: [{ x: 0, y: 0, at_ms: Math.min(200, c.duration_ms - 1) }],
        pause_intervals: [],
      };
    });
    await db.competitiveRun.update({
      where: { id: bad.run_id },
      data: { issuedAt: new Date(Date.now() - 30_000) },
    });
    const rejected = await service.submit(player.id, bad.run_id, {
      ticket: bad.ticket, ruleset_version: 2, final_score: 10,
      rounds: wrongRounds, session_duration_ms: 20_000, completion_reason: 'completed',
      idempotency_key: 'invalid-answers',
    });
    assert.equal(rejected.status, 'REJECTED');

    // Leaderboard cache invalidation path for RP boards.
    await ratings.invalidateRpBoards();
  } finally {
    await db.player.deleteMany({ where: { id: { in: created } } });
    await db.$disconnect();
  }
});
