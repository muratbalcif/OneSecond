const { test } = require('node:test');
const assert = require('node:assert/strict');
const { PrismaClient } = require('@prisma/client');
const { CompetitionService } = require('../dist/competitive-runs/competition.service');
const { LeaderboardService } = require('../dist/leaderboards/leaderboards.service');
const { RankedRatingService } = require('../dist/ranked/rating.service');
const { DailyChallengeService } = require('../dist/challenges/daily.service');
const { catalogGames, rankedChallenge } = require('../dist/competitive-runs/catalog');
const { DAILY_SESSION_DURATION_MS, sha256 } = require('../dist/competitive-runs/rules');
const { DAILY_COMPLETION_SC } = require('../dist/challenges/daily-rewards');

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

// Same suite for both catalogs: run it with FULL_GAME_CATALOG_FROM=2020-01-01 for the full one.
const games = catalogGames(process.env.FULL_GAME_CATALOG_FROM ? 3 : undefined);
function perfectRounds(seed) {
  return Array.from({ length: 10 }, (_, index) => {
    const challenge = rankedChallenge(seed, index + 1, games);
    if (challenge.input_kind === 'none') {
      return {
        round_id: index + 1, microgame_id: challenge.microgame_id, challenge_digest: challenge.challenge_digest,
        outcome: 'success', active_elapsed_ms: challenge.duration_ms, inputs: [], pause_intervals: [],
      };
    }
    if (challenge.input_kind === 'tap') {
      return {
        round_id: index + 1, microgame_id: challenge.microgame_id, challenge_digest: challenge.challenge_digest,
        outcome: 'success', active_elapsed_ms: 180,
        inputs: [{ x: challenge.x, y: challenge.y, at_ms: 180 }], pause_intervals: [],
      };
    }
    return {
      round_id: index + 1, microgame_id: challenge.microgame_id, challenge_digest: challenge.challenge_digest,
      outcome: 'success', active_elapsed_ms: 220,
      inputs: [{ x: challenge.expected, y: 0, at_ms: 220 }], pause_intervals: [],
    };
  });
}

test('online daily: shared challenge, single official attempt, rewards, practice isolation', { skip: !dbUrl }, async () => {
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
  const daily = new DailyChallengeService(db, flags, ranking);
  const service = new CompetitionService(db, flags, rate, ranking, ratings, daily, seasons);
  try {
    const player = await db.player.create({
      data: {
        publicCode: 'OS-DAYL22',
        profile: { create: { displayName: 'Daily fixture', country: 'TR' } },
        progression: { create: { snapshot: { profile: { total_xp: 100 } } } },
      },
    });
    created.push(player.id);
    const other = await db.player.create({
      data: {
        publicCode: 'OS-DAYL23',
        profile: { create: { displayName: 'Daily twin', country: 'US' } },
        progression: { create: { snapshot: { profile: { total_xp: 100 } } } },
      },
    });
    created.push(other.id);

    const first = await daily.ensureToday();
    const second = await daily.ensureToday();
    assert.equal(first.challenge_id, second.challenge_id);
    assert.equal(first.seed, second.seed);
    assert.deepEqual(first.rounds, second.rounds);
    assert.equal(first.duration_ms, DAILY_SESSION_DURATION_MS);

    const me = await daily.me(player.id);
    assert.equal(me.official_attempt_available, true);
    assert.equal(me.participation_status, 'NOT_STARTED');

    // Cancel before begin keeps official right.
    const canceled = await service.issue(player.id, {
      mode_id: 'daily', duration_ms: 3000, ruleset_version: 2, challenge_id: first.challenge_id,
      client_version: '1.0', capability_partition: 'one_handed', assistance_partition: 'standard',
    });
    await service.abandon(player.id, canceled.run_id, {
      ticket: canceled.ticket, reason: 'player_exit', idempotency_key: 'daily-cancel-1',
    });
    assert.equal((await daily.me(player.id)).official_attempt_available, true);

    // Practice does not consume official slot or grant SC.
    const practice = await service.issue(player.id, {
      mode_id: 'daily', duration_ms: 3000, ruleset_version: 2, challenge_id: first.challenge_id,
      category_id: 'practice', client_version: '1.0',
      capability_partition: 'one_handed', assistance_partition: 'standard',
    });
    await service.begin(player.id, practice.run_id, practice.ticket);
    const practiceRounds = perfectRounds(practice.seed);
    const practiceActive = practiceRounds.reduce((sum, row) => sum + row.active_elapsed_ms, 0);
    await db.competitiveRun.update({
      where: { id: practice.run_id },
      data: { issuedAt: new Date(Date.now() - practiceActive - 1000) },
    });
    const practiceReceipt = await service.submit(player.id, practice.run_id, {
      ticket: practice.ticket, ruleset_version: 2, final_score: 10,
      rounds: practiceRounds, session_duration_ms: practiceActive, completion_reason: 'completed',
      idempotency_key: 'practice-complete',
    });
    assert.equal(practiceReceipt.status, 'ACCEPTED');
    assert.equal(practiceReceipt.practice, true);
    assert.equal(await db.competitiveScore.count({ where: { runId: practice.run_id } }), 0);
    assert.equal((await daily.me(player.id)).official_attempt_available, true);

    // Official completion grants SC once and locks the day.
    const official = await service.issue(player.id, {
      mode_id: 'daily', duration_ms: 3000, ruleset_version: 2, challenge_id: first.challenge_id,
      client_version: '1.0', capability_partition: 'one_handed', assistance_partition: 'standard',
    });
    assert.deepEqual(official.rounds, first.rounds, 'the published manifest is what the run plays');
    await service.begin(player.id, official.run_id, official.ticket);
    const rounds = perfectRounds(official.seed);
    const active = rounds.reduce((sum, row) => sum + row.active_elapsed_ms, 0);
    await db.competitiveRun.update({
      where: { id: official.run_id },
      data: { issuedAt: new Date(Date.now() - active - 1000) },
    });
    const digest = sha256(JSON.stringify(['', 0, [rounds[0]]]));
    await service.chunk(player.id, official.run_id, {
      ticket: official.ticket, index: 0, previous_digest: '', digest, rounds: [rounds[0]],
    });
    const accepted = await service.submit(player.id, official.run_id, {
      ticket: official.ticket, ruleset_version: 2, final_score: 10,
      rounds: rounds.slice(1), session_duration_ms: active, completion_reason: 'completed',
      idempotency_key: 'official-complete',
    });
    assert.equal(accepted.status, 'ACCEPTED');
    assert.equal(accepted.first_daily_completion, true);
    assert.equal(accepted.rewards.completion_sc, DAILY_COMPLETION_SC);
    const wallet = await db.currencyWallet.findUnique({ where: { playerId: player.id } });
    assert.equal(wallet.balance, DAILY_COMPLETION_SC);
    assert.equal((await daily.me(player.id)).official_attempt_available, false);

    await assert.rejects(() => service.issue(player.id, {
      mode_id: 'daily', duration_ms: 3000, ruleset_version: 2, challenge_id: first.challenge_id,
      client_version: '1.0', capability_partition: 'one_handed', assistance_partition: 'standard',
    }), { code: 'DAILY_ALREADY_COMPLETED' });

    // Twin player shares seed; leaderboard cache invalidation path.
    const twin = await service.issue(other.id, {
      mode_id: 'daily', duration_ms: 3000, ruleset_version: 2, challenge_id: first.challenge_id,
      client_version: '1.0', capability_partition: 'one_handed', assistance_partition: 'standard',
    });
    assert.equal(twin.seed, official.seed);
    await service.begin(other.id, twin.run_id, twin.ticket);
    const twinRounds = perfectRounds(twin.seed);
    const twinActive = twinRounds.reduce((sum, row) => sum + row.active_elapsed_ms, 0);
    await db.competitiveRun.update({
      where: { id: twin.run_id },
      data: { issuedAt: new Date(Date.now() - twinActive - 1000) },
    });
    await service.submit(other.id, twin.run_id, {
      ticket: twin.ticket, ruleset_version: 2, final_score: 10,
      rounds: twinRounds, session_duration_ms: twinActive, completion_reason: 'completed',
      idempotency_key: 'twin-complete',
    });
    const board = await ranking.board(player.id, {
      mode_id: 'daily',
      duration_ms: String(DAILY_SESSION_DURATION_MS),
      challenge_id: first.challenge_id,
      ruleset_version: '2',
      scope: 'global',
      period: 'all_time',
    });
    assert.ok(board.entries.length >= 2);

    // Feature flag disabled path.
    const { ApiError } = require('../dist/common/http');
    const disabled = new DailyChallengeService(db, {
      require(flag) {
        if (flag === 'FEATURE_ONLINE_DAILY_CHALLENGES') {
          throw new ApiError(404, 'FEATURE_DISABLED', 'This feature is currently unavailable.');
        }
      },
    }, ranking);
    await assert.rejects(() => disabled.ensureToday(), (error) => error.code === 'FEATURE_DISABLED');
  } finally {
    await db.player.deleteMany({ where: { id: { in: created } } });
    await db.$disconnect();
  }
});
