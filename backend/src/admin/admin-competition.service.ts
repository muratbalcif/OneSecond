import { createHash } from 'node:crypto';
import { Injectable, Optional } from '@nestjs/common';
import { LiveConfigService } from './live-config.service';
import { economyPolicy } from './live-config';
import { Prisma } from '@prisma/client';
import { BotsService } from '../bots/bots.service';
import { catalogGames, catalogSha256, RANKED_CATALOG_VERSION, rankedRoundOrder, rankedRulesetPublic } from '../competitive-runs/catalog';
import { dailyId, dailySeed, RULESET_VERSION, utcDateString } from '../competitive-runs/rules';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import { FORMULA_VERSION, leagueFor, LEAGUES } from '../ranked/leagues';
import { RankedRatingService } from '../ranked/rating.service';
import { leagueLadder, rewardForLeague, rulesFor, validateSeasonRules } from '../seasons/season-config';
import { SeasonsService } from '../seasons/seasons.service';
import { utc } from '../notifications/push.service';
import type { AdminActor } from './admin-context';
import { AdminAuditService } from './admin-audit.service';
import { can } from './permissions';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const EDITABLE = ['DRAFT', 'SCHEDULED'];

export interface SeasonDraftInput {
  season_number?: number; code?: string; title_key?: string; description_key?: string;
  names?: { en?: { title?: string; description?: string }; tr?: { title?: string; description?: string } };
  starts_at?: string; ends_at?: string; rules?: Record<string, unknown>;
}

@Injectable()
export class AdminCompetitionService {
  constructor(
    private readonly db: PrismaService,
    private readonly config: Config,
    private readonly audit: AdminAuditService,
    private readonly seasons: SeasonsService,
    private readonly rating: RankedRatingService,
    private readonly leaderboards: LeaderboardService,
    private readonly bots: BotsService,
    @Optional() private readonly live?: LiveConfigService,
  ) {}

  // ---------------- Seasons (OS-24 lifecycle reused) ----------------

  async listSeasons() {
    const rows = await this.db.competitiveSeason.findMany({ orderBy: { seasonNumber: 'desc' }, take: 100 });
    return { items: rows.map((row) => this.season(row)) };
  }

  async getSeason(id: string) {
    const row = await this.mustSeason(id);
    const status = await this.seasons.status(row.id);
    return { ...status, season: this.season(row) };
  }

  async createSeason(actor: AdminActor, input: SeasonDraftInput) {
    this.checkRules(input.rules);
    const created = await this.seasons.create(actor.actorId, input);
    const row = await this.db.competitiveSeason.update({
      where: { id: created.id },
      data: { themeConfig: this.theme({}, input.names), ...(input.rules ? { rulesConfig: input.rules as Prisma.InputJsonValue } : {}) },
    });
    await this.audit.record(actor, { action: 'SEASON_DRAFT_CREATED', targetType: 'SEASON', targetId: row.id, next: this.season(row) });
    return this.season(row);
  }

  /** Drafts and scheduled seasons only: an ACTIVE season's rules and rewards are frozen. */
  async editSeason(actor: AdminActor, id: string, input: SeasonDraftInput) {
    this.checkRules(input.rules);
    return this.db.$transaction(async (tx) => {
      const [current] = await tx.$queryRaw<{ id: string }[]>`SELECT "id" FROM "CompetitiveSeason" WHERE "id" = ${this.uuid(id)}::uuid FOR UPDATE`;
      if (!current) throw new ApiError(404, 'SEASON_NOT_FOUND', 'Season not found.');
      const before = await tx.competitiveSeason.findUniqueOrThrow({ where: { id: current.id } });
      if (!EDITABLE.includes(before.status)) throw new ApiError(409, 'SEASON_FROZEN', 'Only draft or scheduled seasons can be edited.');
      const startsAt = input.starts_at ? new Date(input.starts_at) : before.startsAt;
      const endsAt = input.ends_at ? new Date(input.ends_at) : before.endsAt;
      if (Number.isNaN(startsAt.getTime()) || Number.isNaN(endsAt.getTime()) || startsAt >= endsAt) {
        throw new ApiError(400, 'INVALID_SEASON_WINDOW', 'Season start/end must be a valid UTC window.');
      }
      if (before.status === 'SCHEDULED') await this.assertNoOverlap(tx, before.id, startsAt, endsAt);
      const row = await tx.competitiveSeason.update({
        where: { id: before.id },
        data: {
          startsAt, endsAt,
          ...(input.title_key ? { titleKey: input.title_key, nameKey: input.title_key } : {}),
          ...(input.description_key ? { descriptionKey: input.description_key } : {}),
          ...(input.names ? { themeConfig: this.theme(before.themeConfig, input.names) } : {}),
          ...(input.rules ? { rulesConfig: input.rules as Prisma.InputJsonValue } : {}),
        },
      });
      await this.audit.record(actor, { action: 'SEASON_DRAFT_EDITED', targetType: 'SEASON', targetId: row.id, previous: this.season(before), next: this.season(row) }, tx);
      return this.season(row);
    });
  }

  async duplicateSeason(actor: AdminActor, id: string, input: { starts_at: string; ends_at?: string }) {
    const source = await this.mustSeason(id);
    const created = await this.seasons.create(actor.actorId, { starts_at: input.starts_at, ...(input.ends_at ? { ends_at: input.ends_at } : {}) });
    const row = await this.db.competitiveSeason.update({
      where: { id: created.id },
      data: { themeConfig: source.themeConfig as Prisma.InputJsonValue, ...(source.rulesConfig ? { rulesConfig: source.rulesConfig as Prisma.InputJsonValue } : {}) },
    });
    await this.audit.record(actor, { action: 'SEASON_DUPLICATED', targetType: 'SEASON', targetId: row.id, next: { source: source.id, season: this.season(row) } });
    return this.season(row);
  }

  async scheduleSeason(actor: AdminActor, id: string, input: { starts_at?: string; ends_at?: string }) {
    const before = await this.mustSeason(id);
    await this.assertNoOverlap(this.db, before.id,
      input.starts_at ? new Date(input.starts_at) : before.startsAt, input.ends_at ? new Date(input.ends_at) : before.endsAt);
    const result = await this.seasons.schedule(actor.actorId, before.id, input.starts_at, input.ends_at);
    await this.audit.record(actor, { action: 'SEASON_SCHEDULED', targetType: 'SEASON', targetId: before.id, previous: this.season(before), next: result });
    return result;
  }

  /** Starting before starts_at is exceptional: SUPER_ADMIN + confirm = season code. */
  async startSeason(actor: AdminActor, id: string, input: { confirm?: string; reason: string }) {
    const before = await this.mustSeason(id);
    const early = before.startsAt > new Date();
    if (early) this.exceptional(actor, before.code, input.confirm);
    if (!early && input.confirm !== before.code) throw new ApiError(400, 'CONFIRMATION_REQUIRED', 'Starting a season requires confirm = the season code.');
    const result = early
      ? await this.seasons.activate(before.id, { adminId: actor.actorId })
      : await this.seasons.activate(before.id, { system: true });
    await this.audit.record(actor, { action: early ? 'SEASON_STARTED_EARLY' : 'SEASON_STARTED', targetType: 'SEASON', targetId: before.id, previous: this.season(before), next: result, reason: input.reason });
    return result;
  }

  async cancelSeason(actor: AdminActor, id: string, reason: string) {
    return this.db.$transaction(async (tx) => {
      const [locked] = await tx.$queryRaw<{ id: string }[]>`SELECT "id" FROM "CompetitiveSeason" WHERE "id" = ${this.uuid(id)}::uuid FOR UPDATE`;
      if (!locked) throw new ApiError(404, 'SEASON_NOT_FOUND', 'Season not found.');
      const before = await tx.competitiveSeason.findUniqueOrThrow({ where: { id: locked.id } });
      if (!EDITABLE.includes(before.status)) throw new ApiError(409, 'SEASON_STARTED', 'Only unstarted seasons can be cancelled.');
      if (await tx.seasonPlayerRating.count({ where: { seasonId: before.id } })) {
        throw new ApiError(409, 'SEASON_HAS_HISTORY', 'The season already has player history.');
      }
      const row = await tx.competitiveSeason.update({ where: { id: before.id }, data: { status: 'CANCELLED' } });
      await this.audit.record(actor, { action: 'SEASON_CANCELLED', targetType: 'SEASON', targetId: row.id, previous: this.season(before), next: this.season(row), reason }, tx);
      return this.season(row);
    });
  }

  /** Finalizing before ends_at is exceptional. Finalization and reward grants are idempotent (OS-24). */
  async finalizeSeason(actor: AdminActor, id: string, input: { confirm?: string; reason: string }) {
    const before = await this.mustSeason(id);
    const early = before.status === 'ACTIVE' && before.endsAt > new Date();
    if (early) this.exceptional(actor, before.code, input.confirm);
    const result = await this.seasons.beginFinalization(before.id, early ? { adminId: actor.actorId } : { system: true });
    await this.audit.record(actor, { action: early ? 'SEASON_FINALIZED_EARLY' : 'SEASON_FINALIZED', targetType: 'SEASON', targetId: before.id, previous: this.season(before), next: result, reason: input.reason });
    return result;
  }

  async retrySeasonRewards(actor: AdminActor, id: string) {
    const season = await this.mustSeason(id);
    const result = await this.seasons.retryFailedRewards(actor.actorId, season.id);
    await this.audit.record(actor, { action: 'SEASON_REWARDS_RETRIED', targetType: 'SEASON', targetId: season.id, next: result });
    return result;
  }

  async retryFinalization(actor: AdminActor, id: string) {
    const season = await this.mustSeason(id);
    if (season.status !== 'FINALIZING') throw new ApiError(409, 'SEASON_NOT_FINALIZING', 'Only a season in FINALIZING can resume its job.');
    const result = await this.seasons.processFinalization(season.id);
    await this.audit.record(actor, { action: 'SEASON_FINALIZATION_RESUMED', targetType: 'SEASON', targetId: season.id, next: result });
    return result;
  }

  async rewardFailures(id: string) {
    const season = await this.mustSeason(id);
    return { items: await this.db.seasonReward.findMany({ where: { seasonId: season.id, status: 'FAILED' }, take: 200 }) };
  }

  async archiveSeason(actor: AdminActor, id: string) {
    const season = await this.mustSeason(id);
    const result = await this.seasons.archive(actor.actorId, season.id);
    await this.audit.record(actor, { action: 'SEASON_ARCHIVED', targetType: 'SEASON', targetId: season.id, previous: this.season(season), next: result });
    return result;
  }

  /** Read-only: who would be eligible and what would be granted if the season ended now. */
  async previewRewards(id: string) {
    const season = await this.mustSeason(id);
    const rules = rulesFor(season);
    const rows = await this.db.$queryRaw<{ league: string; eligible: boolean; n: bigint }[]>`
      SELECT "currentLeague" AS league, ("verifiedMatches" >= ${rules.minVerifiedMatches}) AS eligible, count(*)::bigint AS n
      FROM "SeasonPlayerRating" WHERE "seasonId" = ${season.id}::uuid AND "verifiedMatches" > 0 GROUP BY 1, 2`;
    const tiers = LEAGUES.map(({ id: league }) => {
      const eligible = Number(rows.find((r) => r.league === league && r.eligible)?.n ?? 0);
      const ineligible = Number(rows.find((r) => r.league === league && !r.eligible)?.n ?? 0);
      const reward = rewardForLeague(league, season.code, rules);
      return { league, eligible_players: eligible, ineligible_players: ineligible, sc_each: reward.sc, cosmetics: reward.cosmetics, sc_total: eligible * reward.sc };
    });
    return {
      season: this.season(season),
      rules: { min_verified_matches: rules.minVerifiedMatches, reset_factor: rules.resetFactor, custom: rules.custom },
      tiers, sc_total: tiers.reduce((sum, tier) => sum + tier.sc_total, 0),
      note: 'Bots are separate synthetic accounts (BotPlayer) and never hold a SeasonPlayerRating, so they never receive season rewards.',
    };
  }

  // ---------------- Ranked & leaderboards ----------------

  ranked() {
    return {
      leagues: leagueLadder(), formula_version: FORMULA_VERSION, ruleset_version: RULESET_VERSION,
      catalog_version: RANKED_CATALOG_VERSION, catalog_sha256: catalogSha256(JSON.stringify(rankedRulesetPublic(this.config.gameCatalog()))),
      games: catalogGames(this.config.gameCatalog()),
      ai_ranked_rp: this.config.flags.FEATURE_AI_RANKED_MATCHES,
    };
  }

  async seasonLeaderboard(seasonId: string, limit = 50, offset = 0) {
    const season = await this.mustSeason(seasonId);
    const rows = await this.db.seasonPlayerRating.findMany({
      where: { seasonId: season.id }, orderBy: [{ currentRating: 'desc' }, { playerId: 'asc' }],
      take: Math.min(100, Math.max(1, limit)), skip: Math.min(10_000, Math.max(0, offset)),
      select: { playerId: true, currentRating: true, currentLeague: true, verifiedMatches: true, player: { select: { publicCode: true, profile: { select: { displayName: true, country: true } } } } },
    });
    return { season: season.code, human_only: true, items: rows };
  }

  async globalLeaderboard(country?: string, limit = 50, offset = 0) {
    const rows = await this.db.rankedRating.findMany({
      where: country ? { player: { profile: { country: country.toUpperCase() } } } : {},
      orderBy: [{ ratingPoints: 'desc' }, { playerId: 'asc' }],
      take: Math.min(100, Math.max(1, limit)), skip: Math.min(10_000, Math.max(0, offset)),
      select: { playerId: true, ratingPoints: true, league: true, totalMatches: true, player: { select: { publicCode: true, profile: { select: { displayName: true, country: true } } } } },
    });
    return { human_only: true, items: rows };
  }

  async runs(query: { status?: string; player_id?: string; partition?: string; cursor?: string; limit?: number }) {
    const take = Math.min(100, Math.max(1, query.limit ?? 50));
    const rows = await this.db.competitiveRun.findMany({
      where: {
        ...(query.status ? { status: query.status } : {}),
        ...(query.player_id && UUID.test(query.player_id) ? { playerId: query.player_id } : {}),
        ...(query.partition ? { partition: query.partition } : {}),
      },
      orderBy: [{ issuedAt: 'desc' }, { id: 'desc' }], take: take + 1,
      ...(query.cursor && UUID.test(query.cursor) ? { cursor: { id: query.cursor }, skip: 1 } : {}),
      select: { id: true, playerId: true, partition: true, status: true, issuedAt: true, receipt: true, score: { select: { score: true } }, ratingEvent: { select: { ratingDelta: true, seasonId: true } } },
    });
    const items = rows.slice(0, take);
    return { items, next_cursor: rows.length > take ? items[items.length - 1]?.id ?? null : null };
  }

  async run(id: string, evidence = false) {
    const row = await this.db.competitiveRun.findUnique({
      where: { id: this.uuid(id) },
      include: { score: true, ratingEvent: true },
      omit: {submissionKey:true,seed:true,evidence:!evidence},
    });
    if (!row) throw new ApiError(404, 'RUN_NOT_FOUND', 'Run not found.');
    const correction = await this.db.rankedRatingCorrection.findUnique({ where: { competitiveRunId: row.id }, omit:{requestBodyHash:true,requestKeyHash:true} });
    return { run: row, invalidation: correction };
  }

  /** REVIEW_REQUIRED runs were never scored. CLEAR closes the review without retro-scoring; REJECT confirms the flag. */
  async reviewRun(actor: AdminActor, id: string, input: { decision: 'CLEAR' | 'REJECT'; reason: string }) {
    return this.db.$transaction(async (tx) => {
      const run = await tx.competitiveRun.findUnique({ where: { id: this.uuid(id) }, select: { id: true, playerId: true, status: true } });
      if (!run) throw new ApiError(404, 'RUN_NOT_FOUND', 'Run not found.');
      if (run.status !== 'REVIEW_REQUIRED') throw new ApiError(409, 'RUN_NOT_IN_REVIEW', 'The run is not waiting for review.');
      const status = input.decision === 'CLEAR' ? 'REVIEW_CLEARED' : 'REJECTED';
      const moved = await tx.competitiveRun.updateMany({ where: { id: run.id, status: 'REVIEW_REQUIRED' }, data: { status } });
      if (!moved.count) throw new ApiError(409, 'RUN_NOT_IN_REVIEW', 'The run was reviewed concurrently.');
      await tx.competitiveRiskSignal.updateMany({where:{runId:run.id,reviewStatus:'PENDING'},
        data:{reviewStatus:input.decision==='CLEAR'?'CLEARED':'CONFIRMED',reviewedBy:actor.actorId,reviewedAt:new Date()}});
      await this.audit.record(actor, { action: `RUN_REVIEW_${input.decision}`, targetType: 'RUN', targetId: run.id, previous: { status: run.status }, next: { status, player_id: run.playerId }, reason: input.reason }, tx);
      return { run_id: run.id, status };
    });
  }

  /**
   * Removes an accepted score from leaderboards and reverses its RP through a correction event (never a direct
   * overwrite). The unique competitiveRunId on RankedRatingCorrection makes a repeated call a no-op.
   */
  async invalidateRun(actor: AdminActor, id: string, reason: string) {
    const result = await this.db.$transaction(async (tx) => {
      const [locked] = await tx.$queryRaw<{ id: string }[]>`SELECT "id" FROM "CompetitiveRun" WHERE "id" = ${this.uuid(id)}::uuid FOR UPDATE`;
      if (!locked) throw new ApiError(404, 'RUN_NOT_FOUND', 'Run not found.');
      const run = await tx.competitiveRun.findUniqueOrThrow({ where: { id: locked.id }, include: { score: true, ratingEvent: true } });
      if (run.status === 'INVALIDATED') return { duplicate: true, run_id: run.id, partition: run.partition, seasonId: null as string | null };
      if (run.status !== 'ACCEPTED') throw new ApiError(409, 'RUN_NOT_ACCEPTED', 'Only accepted runs can be invalidated.');
      if (run.score) await tx.competitiveScore.delete({ where: { runId: run.id } });
      await tx.competitiveRun.update({ where: { id: run.id }, data: { status: 'INVALIDATED' } });
      let correction = null;
      if (run.ratingEvent && run.ratingEvent.ratingDelta !== 0) {
        correction = await this.applyRp(tx, actor, run.playerId, -run.ratingEvent.ratingDelta, reason, 'INVALIDATION', run.ratingEvent.seasonId, run.id);
      }
      await this.audit.record(actor, { action: 'RUN_INVALIDATED', targetType: 'RUN', targetId: run.id, previous: { status: run.status, score: run.score?.score ?? null }, next: { status: 'INVALIDATED', rp_correction: correction }, reason }, tx);
      return { duplicate: false, run_id: run.id, partition: run.partition, seasonId: run.ratingEvent?.seasonId ?? null };
    });
    await this.leaderboards.invalidatePartition(result.partition);
    await this.rating.invalidateRpBoards(result.seasonId);
    return { run_id: result.run_id, duplicate: result.duplicate };
  }

  async correctRp(actor: AdminActor, playerId: string, input: { delta: number; reason: string }, key: string) {
    if (!Number.isInteger(input.delta) || input.delta === 0 || Math.abs(input.delta) > 5000) {
      throw new ApiError(400, 'INVALID_DELTA', 'delta must be a non-zero integer within ±5000.');
    }
    if (input.reason.trim().length<3) throw new ApiError(400,'AUDIT_REASON_REQUIRED','An audit reason is required.');
    const digest = (value:string) => createHash('sha256').update(value).digest('hex');
    const requestKeyHash = digest(actor.keyId+':'+key);
    const requestBodyHash = digest(JSON.stringify([actor.actorId, playerId, input.delta, input.reason]));
    const result = await this.db.$transaction(async (tx) => {
      await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${requestKeyHash},0))`;
      const existing = await tx.rankedRatingCorrection.findUnique({where:{requestKeyHash}});
      if (existing) {
        if (existing.requestBodyHash!==requestBodyHash) throw new ApiError(422,'IDEMPOTENCY_KEY_REUSED','This correction key was used for another request.');
        const {requestBodyHash: _bodyHash,requestKeyHash: _keyHash,...receipt} = existing;
        return receipt;
      }
      const row = await this.applyRp(tx, actor, this.uuid(playerId), input.delta, input.reason, 'ADMIN_CORRECTION', undefined, null);
      await tx.rankedRatingCorrection.update({where:{id:row.id},data:{requestKeyHash,requestBodyHash}});
      const {requestBodyHash: _bodyHash,requestKeyHash: _keyHash,...correction} = row;
      await this.audit.record(actor, { action: 'RP_CORRECTED', targetType: 'PLAYER', targetId: playerId, next: correction, reason: input.reason }, tx);
      return correction;
    });
    await this.rating.invalidateRpBoards(result.seasonId);
    return result;
  }

  async refreshLeaderboards(actor: AdminActor, partitions: string[], reason: string) {
    for (const part of partitions) await this.leaderboards.invalidatePartition(part);
    const season = await this.db.competitiveSeason.findFirst({ where: { status: 'ACTIVE' }, select: { id: true } });
    await this.rating.invalidateRpBoards(season?.id ?? null);
    await this.audit.record(actor, { action: 'LEADERBOARD_CACHE_REFRESHED', targetType: 'LEADERBOARD', next: { partitions }, reason });
    return { refreshed: partitions.length + 1 };
  }

  /** Lifetime RP and (when present) the active-season rating move together; floor 0. */
  private async applyRp(tx: Prisma.TransactionClient, actor: AdminActor, playerId: string, delta: number, reason: string,
    kind: 'ADMIN_CORRECTION' | 'INVALIDATION', seasonId: string | null | undefined, runId: string | null) {
    await tx.rankedRating.upsert({ where: { playerId }, create: { playerId }, update: {} });
    const [rating] = await tx.$queryRaw<{ ratingPoints: number; league: string }[]>`
      SELECT "ratingPoints", "league" FROM "RankedRating" WHERE "playerId" = ${playerId}::uuid FOR UPDATE`;
    const newRating = Math.max(0, rating!.ratingPoints + delta);
    const newLeague = leagueFor(newRating).id;
    await tx.rankedRating.update({ where: { playerId }, data: { ratingPoints: newRating, league: newLeague } });
    const active = seasonId === undefined
      ? await tx.competitiveSeason.findFirst({ where: { status: 'ACTIVE' }, select: { id: true } })
      : seasonId ? await tx.competitiveSeason.findFirst({ where: { id: seasonId, status: 'ACTIVE' }, select: { id: true } }) : null;
    const lockedSeason = active ? (await tx.$queryRaw<{id:string}[]>`
      SELECT id FROM "CompetitiveSeason" WHERE id=${active.id}::uuid AND status='ACTIVE' FOR UPDATE`)[0] : undefined;
    if (lockedSeason) {
      const seasonRating = await tx.seasonPlayerRating.findUnique({ where: { seasonId_playerId: { seasonId: lockedSeason.id, playerId } } });
      if (seasonRating) {
        const next = Math.max(0, seasonRating.currentRating + delta);
        await tx.seasonPlayerRating.update({ where: { seasonId_playerId: { seasonId: lockedSeason.id, playerId } }, data: { currentRating: next, currentLeague: leagueFor(next).id } });
      }
    }
    const row = await tx.rankedRatingCorrection.create({
      data: {
        playerId, seasonId: lockedSeason?.id ?? null, competitiveRunId: runId, kind,
        previousRating: rating!.ratingPoints, delta: newRating - rating!.ratingPoints, newRating,
        previousLeague: rating!.league, newLeague, reason, actorId: actor.actorId,
      },
    });
    return { ...row, seasonId: lockedSeason?.id ?? null };
  }

  // ---------------- Challenges ----------------

  async dailyChallenges(limit = 14) {
    const rows = await this.db.onlineDailyChallenge.findMany({ orderBy: { utcDate: 'desc' }, take: Math.min(60, Math.max(1, limit)) });
    const dates = rows.map((row) => row.utcDate);
    const [attempts, completions] = await Promise.all([
      this.db.onlineDailyAttempt.groupBy({ by: ['utcDate', 'status'], where: { utcDate: { in: dates } }, _count: { _all: true } }),
      this.db.dailyCompetitionCompletion.groupBy({ by: ['utcDate'], where: { utcDate: { in: dates } }, _count: { _all: true } }),
    ]);
    const economy = economyPolicy(this.live?.current('economy').payload ?? {}, this.config);
    return {
      rewards: { completion_sc: economy.daily_completion_sc, streak_milestones: economy.streak_milestones },
      immutable: 'Definitions are derived from the UTC date (seed + signed ranked catalog) and never edited.',
      items: rows.map((row) => ({
        ...row,
        attempts: Object.fromEntries(attempts.filter((a) => a.utcDate === row.utcDate).map((a) => [a.status, a._count._all])),
        completions: completions.find((c) => c.utcDate === row.utcDate)?._count._all ?? 0,
      })),
    };
  }

  /** Deterministic preview of a past, current or future official daily challenge. */
  previewDaily(date: string) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || Number.isNaN(Date.parse(`${date}T12:00:00Z`))) {
      throw new ApiError(400, 'INVALID_DATE', 'date must be YYYY-MM-DD.');
    }
    const at = new Date(`${date}T12:00:00Z`);
    const challengeId = dailyId(at);
    const seed = dailySeed(challengeId);
    return { utc_date: utcDateString(at), challenge_id: challengeId, round_order: rankedRoundOrder(seed, catalogGames(this.config.gameCatalog(at))), ruleset_version: RANKED_CATALOG_VERSION };
  }

  // ---------------- Bots & AI ----------------

  async botsOverview() {
    const [summary, skills, regions] = await Promise.all([
      this.bots.summary(),
      this.db.botPlayer.groupBy({ by: ['skillLevel', 'active'], _count: { _all: true } }),
      this.db.botPlayer.groupBy({ by: ['regionCode'], where: { active: true }, _count: { _all: true } }),
    ]);
    return {
      ...summary,
      synthetic: true,
      difficulty_distribution: skills.map((row) => ({ skill: row.skillLevel, active: row.active, count: row._count._all })),
      regions: regions.map((row) => ({ region: row.regionCode, count: row._count._all })),
      matchmaking: { timeout_seconds: this.config.aiPolicy?.timeout_seconds ?? this.config.matchmakingTimeoutSeconds, bot_fallback_seconds: this.config.aiPolicy?.fallback_seconds ?? this.config.matchmakingBotFallbackSeconds },
      ai_battle: {
        enabled: this.config.enabled('FEATURE_AI_BATTLE'), round_count: this.config.aiPolicy?.rounds ?? this.config.aiBattleRoundCount,
        adaptive_difficulty: this.config.enabled('FEATURE_AI_ADAPTIVE_DIFFICULTY'),
        matchmaking_fallback: this.config.enabled('FEATURE_AI_MATCHMAKING_FALLBACK'),
        ranked_rp: false,
      },
      guarantees: [
        'Bots live in BotPlayer, not Player: no devices, no push, no wallet, no purchases, no season ratings.',
        'FEATURE_AI_RANKED_MATCHES is deploy-only and refused by the API at startup when true.',
        'Versioned bots policy supplies runtime limits; BOT_* environment variables provide defaults.',
      ],
    };
  }

  async listBots(cursor?: string, limit = 50) {
    const take = Math.min(100, Math.max(1, limit));
    const rows = await this.db.botPlayer.findMany({
      orderBy: { id: 'asc' }, take: take + 1, ...(cursor && UUID.test(cursor) ? { cursor: { id: cursor }, skip: 1 } : {}),
    });
    const items = rows.slice(0, take).map((row) => ({ ...row, synthetic: true }));
    return { items, next_cursor: rows.length > take ? items[items.length - 1]?.id ?? null : null };
  }

  async bot(id: string) {
    const row = await this.db.botPlayer.findUnique({ where: { id: this.uuid(id) }, include: { scores: { take: 50, orderBy: { updatedAt: 'desc' } } } });
    if (!row) throw new ApiError(404, 'BOT_NOT_FOUND', 'Bot not found.');
    return { ...row, synthetic: true };
  }

  // ---------------- Mini-game metrics ----------------

  /** Measured from verified competitive evidence only (the 10 ranked games); casual play is offline. */
  async minigameMetrics(from: Date, to: Date) {
    if (to.getTime() - from.getTime() > 31 * 86_400_000) throw new ApiError(400, 'RANGE_TOO_LONG', 'Mini-game metrics are limited to 31 days.');
    const rows = await this.db.$transaction(async (tx) => {
      await tx.$executeRawUnsafe(`SET LOCAL statement_timeout = '8s'`);
      return tx.$queryRaw<{ id: string; rounds: bigint; success: bigint; no_input: bigint; reaction: number | null; runs: bigint }[]>`
        SELECT r->>'microgame_id' AS id, count(*)::bigint AS rounds,
          count(*) FILTER (WHERE r->>'outcome' = 'success')::bigint AS success,
          count(*) FILTER (WHERE r->>'outcome' <> 'success' AND jsonb_array_length(COALESCE(r->'inputs', '[]'::jsonb)) = 0)::bigint AS no_input,
          avg((r->'inputs'->0->>'at_ms')::numeric) FILTER (WHERE r->>'outcome' = 'success' AND r->'inputs'->0 IS NOT NULL)::float AS reaction,
          count(DISTINCT c."id")::bigint AS runs
        FROM "CompetitiveRun" c, jsonb_array_elements(COALESCE(c."evidence"->'rounds', '[]'::jsonb)) r
        WHERE c."issuedAt" >= ${utc(from)} AND c."issuedAt" < ${utc(to)} AND c."status" IN ('ACCEPTED', 'INVALIDATED', 'REVIEW_CLEARED')
        GROUP BY 1 ORDER BY 2 DESC`;
    }, { timeout: 15_000 });
    const abandoned = await this.db.competitiveRun.count({ where: { issuedAt: { gte: from, lt: to }, status: 'ABANDONED' } });
    const total = rows.reduce((sum, row) => sum + Number(row.rounds), 0);
    return {
      source: 'CompetitiveRun.evidence (server-verified runs)', status: 'measured',
      abandoned_runs: abandoned,
      unavailable: ['help_usage_rate', 'practice_usage_rate', 'per_game_abandonment_rate', 'casual_mode_play_counts'],
      items: rows.map((row) => ({
        id: row.id, times_played: Number(row.rounds), selection_frequency: total ? Number(row.rounds) / total : 0,
        correct_rate: Number(row.rounds) ? Number(row.success) / Number(row.rounds) : null,
        timeout_rate: Number(row.rounds) ? Number(row.no_input) / Number(row.rounds) : null,
        average_reaction_ms: row.reaction === null ? null : Math.round(row.reaction),
      })),
    };
  }

  // ---------------- helpers ----------------

  private exceptional(actor: AdminActor, code: string, confirm?: string) {
    if (!can(actor.role, 'seasons.exceptional')) throw new ApiError(403, 'ADMIN_PERMISSION_DENIED', 'This lifecycle action needs seasons.exceptional.');
    if (confirm !== code) throw new ApiError(400, 'CONFIRMATION_REQUIRED', 'Exceptional lifecycle actions require confirm = the season code.');
  }

  private checkRules(rules?: Record<string, unknown>) {
    if (!rules) return;
    const errors = validateSeasonRules(rules);
    if (errors.length) throw new ApiError(422, 'INVALID_SEASON_RULES', errors.slice(0, 10).join(', '));
  }

  private async assertNoOverlap(db: PrismaService | Prisma.TransactionClient, id: string, startsAt: Date, endsAt: Date) {
    const overlap = await db.competitiveSeason.findFirst({
      where: { id: { not: id }, status: { in: ['SCHEDULED', 'ACTIVE', 'FINALIZING'] }, startsAt: { lt: endsAt }, endsAt: { gt: startsAt } },
      select: { code: true },
    });
    if (overlap) throw new ApiError(409, 'SEASON_OVERLAP', `The window overlaps season ${overlap.code}.`);
  }

  private theme(current: unknown, names?: SeasonDraftInput['names']): Prisma.InputJsonValue {
    const base = current && typeof current === 'object' && !Array.isArray(current) ? current as Record<string, unknown> : { palette: 'neon', accent: 'cyan' };
    if (!names) return base as Prisma.InputJsonValue;
    const clean = (value?: string) => value?.slice(0, 80) ?? null;
    return {
      ...base,
      names: {
        en: { title: clean(names.en?.title), description: clean(names.en?.description) },
        tr: { title: clean(names.tr?.title), description: clean(names.tr?.description) },
      },
    } as Prisma.InputJsonValue;
  }

  private season(row: { id: string; seasonNumber: number; code: string; status: string; startsAt: Date; endsAt: Date; titleKey: string; descriptionKey: string; themeConfig: unknown; rulesConfig: unknown; rulesetVersion: number; createdAt: Date }) {
    const rules = rulesFor(row);
    return {
      id: row.id, season_number: row.seasonNumber, code: row.code, status: row.status,
      starts_at: row.startsAt.toISOString(), ends_at: row.endsAt.toISOString(),
      title_key: row.titleKey, description_key: row.descriptionKey, theme: row.themeConfig, ruleset_version: row.rulesetVersion,
      rules: { min_verified_matches: rules.minVerifiedMatches, reset_factor: rules.resetFactor, rewards: rules.byLeague, custom: rules.custom },
      frozen: !EDITABLE.includes(row.status), created_at: row.createdAt.toISOString(),
    };
  }

  private async mustSeason(id: string) {
    const row = await this.db.competitiveSeason.findUnique({ where: { id: this.uuid(id) } });
    if (!row) throw new ApiError(404, 'SEASON_NOT_FOUND', 'Season not found.');
    return row;
  }

  private uuid(value: string): string {
    if (!UUID.test(value)) throw new ApiError(400, 'INVALID_ID', 'Id must be a UUID.');
    return value.toLowerCase();
  }
}

