import { forwardRef, Inject, Injectable } from '@nestjs/common';
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { Prisma } from '@prisma/client';
import { Config } from '../config/config';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { ApiError } from '../common/http';
import { retainRisk, scoreOutlier } from './risk';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import { RankedRatingService } from '../ranked/rating.service';
import { ManagedChallengeService } from '../challenges/managed.service';
import type { ManagedRules } from '../challenges/managed-rules';
import { DailyChallengeService } from '../challenges/daily.service';
import { SeasonsService } from '../seasons/seasons.service';
import { DuelsService } from '../social/duels.service';
import { matchRound,
  catalogGames, ABANDON_PENALTY_RP, NETWORK_GRACE_MS, RANKED_CATALOG_VERSION, RANKED_SESSION_DURATION_MS,
  rankedChallenge,
} from './catalog';
import {
  CHUNK_SIZE, DAILY_CATALOG_VERSION, DAILY_SESSION_DURATION_MS, dailyId, dailySeed, Evidence,
  isCatalogMode, isDailyPractice, matchStatsFromRounds, MAX_ROUNDS, partition, replay, RunConfig, sha256,
  Submission, supports, utcDateString,
} from './rules';

interface Chunk {
  ticket: string;
  index: number;
  previous_digest: string;
  digest: string;
  rounds: Evidence[];
}
interface ChunkLog { rounds: Evidence[]; digests: string[]; }

const OPEN_STATUSES = ['PENDING', 'STARTED'] as const;

@Injectable()
export class CompetitionService {
  constructor(private readonly db: PrismaService, private readonly config: Config,
    private readonly redis: RedisService, private readonly leaderboards: LeaderboardService,
    private readonly ratings: RankedRatingService, private readonly daily: DailyChallengeService,
    private readonly seasons: SeasonsService,
    @Inject(forwardRef(() => DuelsService)) private readonly duels: DuelsService,
    private readonly managed: ManagedChallengeService) {}

  async issue(playerId: string, cfg: RunConfig, seed?: string, db: Prisma.TransactionClient = this.db) {
    this.config.require(cfg.mode_id === 'duel' ? 'FEATURE_DUELS'
      : cfg.mode_id === 'daily' ? 'FEATURE_ONLINE_DAILY_CHALLENGES' : 'FEATURE_RANKED_PLAY');
    await this.redis.rate('competitive-start', playerId, 12);
    let normalized: RunConfig = cfg.mode_id === 'ranked'
      ? {
        ...cfg,
        duration_ms: RANKED_SESSION_DURATION_MS,
        ruleset_version: RANKED_CATALOG_VERSION,
        challenge_id: undefined,
        category_id: undefined,
      }
      : cfg;
    if (normalized.mode_id === 'ranked') {
      const bound = await this.seasons.bindSeasonToConfig(normalized as unknown as Record<string, unknown>);
      normalized = bound as unknown as RunConfig;
    }
    if (cfg.mode_id === 'daily') {
      await this.daily.ensureToday();
      normalized = {
        ...cfg,
        duration_ms: DAILY_SESSION_DURATION_MS,
        ruleset_version: DAILY_CATALOG_VERSION,
        challenge_id: dailyId(new Date(), DAILY_SESSION_DURATION_MS),
        category_id: cfg.category_id === 'practice' ? 'practice' : undefined,
      };
    }
    if (cfg.mode_id === 'duel') {
      normalized = {
        ...cfg,
        duration_ms: RANKED_SESSION_DURATION_MS,
        ruleset_version: RANKED_CATALOG_VERSION,
        category_id: undefined,
      };
    }
    // Duels carry the catalog fixed when the duel was created; the other modes take today's.
    normalized = { ...normalized, catalog: cfg.mode_id === 'duel' ? cfg.catalog : this.config.gameCatalog() };
    if (!supports(normalized)) throw new ApiError(400, 'UNSUPPORTED_RULESET', 'The competitive run request could not be processed.');
    const now = new Date();
    if (normalized.mode_id === 'daily' && normalized.challenge_id !== dailyId(now, normalized.duration_ms)) {
      throw new ApiError(400, 'CHALLENGE_CLOSED', 'The competitive run request could not be processed.');
    }
    if (normalized.mode_id === 'daily' && !isDailyPractice(normalized)) {
      await this.assertOfficialSlotAvailable(playerId, utcDateString(now), db);
    }
    const expiry = new Date(now.getTime()
      + (['daily', 'duel', 'ranked'].includes(normalized.mode_id) ? 30 : 60) * 60_000);
    const runSeed = normalized.mode_id === 'daily'
      ? dailySeed(normalized.challenge_id!)
      : seed ?? randomBytes(16).toString('hex');
    if (normalized.mode_id === 'duel' && (!seed || seed.length !== 32 || !/^[a-f0-9]+$/i.test(seed))) {
      throw new ApiError(400, 'UNSUPPORTED_RULESET', 'The competitive run request could not be processed.');
    }
    const run = await db.competitiveRun.create({ data: {
      playerId, config: { ...normalized }, partition: partition(normalized), issuedAt: now, expiresAt: expiry,
      seed: runSeed, status: 'PENDING',
    } });
    const ticket = this.sign(run.id, playerId, run.seed, run.partition, expiry);
    const catalogMode = isCatalogMode(normalized);
    const payload: Record<string, unknown> = {
      run_id: run.id, seed: run.seed, ticket,
      issued_at: run.issuedAt, expires_at: expiry,
      ruleset_version: normalized.ruleset_version,
      generator_version: catalogMode ? RANKED_CATALOG_VERSION : 1,
      config: normalized,
      status: 'PENDING',
      practice: isDailyPractice(normalized),
    };
    if (catalogMode) {
      const match = normalized.mode_id === 'duel' ? normalized.match : undefined;
      payload.rounds = Array.from({ length: 10 }, (_, index) =>
        match ? matchRound(run.seed, index + 1, match) : rankedChallenge(run.seed, index + 1, catalogGames(normalized.catalog)));
      if (match) payload.match_rules = match;
      payload.network_grace_ms = NETWORK_GRACE_MS;
      if (normalized.mode_id === 'ranked') payload.abandon_penalty_rp = ABANDON_PENALTY_RP;
      if (normalized.mode_id === 'duel') payload.abandon_penalty_rp = 0;
    }
    return payload;
  }

  async issueManaged(playerId: string, id: string, input: {client_version:string;practice?:boolean;idempotency_key:string}) {
    await this.redis.rate('competitive-start',playerId,12);
    const now = new Date();
    const practice = input.practice === true;
    const run = await this.db.$transaction(async tx => {
      const {row,replay,seed} = await this.managed.admit(tx,id,playerId,input.client_version,practice,input.idempotency_key,now);
      if (replay) return replay;
      const rules = row.rules as unknown as ManagedRules;
      const cfg: RunConfig = {mode_id:'managed',challenge_id:id, duration_ms:rules.duration_ms,
        ruleset_version:RANKED_CATALOG_VERSION,client_version:input.client_version,capability_partition:'one_handed',
        assistance_partition:'standard',managed:{version:row.version,games:rules.games,rounds:rules.rounds,practice}};
      const p = `managed:${id}:v${row.version}:${practice ? 'practice' : 'official'}`;
      const created = await tx.competitiveRun.create({data:{playerId,seed:seed!,partition:p,config:cfg as unknown as Prisma.InputJsonValue,
        issuedAt:now,expiresAt:new Date(Math.min(row.endsAt.valueOf(),now.valueOf()+30*60_000)),status:'PENDING'}});
      if (!practice) await tx.managedChallengeAttempt.create({data:{challengeId:id,playerId,runId:created.id,
        version:row.version,idempotencyKey:input.idempotency_key}});
      return created;
    });
    const cfg = run.config as unknown as RunConfig;
    return {run_id:run.id,seed:run.seed,config:cfg,status:run.status,expires_at:run.expiresAt,ruleset_version:RANKED_CATALOG_VERSION,
      ticket:this.sign(run.id,playerId,run.seed,run.partition,run.expiresAt),practice:cfg.managed!.practice,
      rounds:Array.from({length:cfg.managed!.rounds},(_,index)=>rankedChallenge(run.seed,index+1,cfg.managed!.games,cfg.duration_ms))};
  }

  async begin(playerId: string, runId: string, ticket: string) {
    await this.redis.rate('competitive-begin', playerId, 20);
    const run = await this.find(playerId, runId);
    this.requireMode(run.config);
    this.verify(run, ticket);
    if (run.expiresAt.getTime() <= Date.now()) {
      await this.markExpired(run);
      throw new ApiError(409, 'TICKET_EXPIRED', 'The competitive run request could not be processed.');
    }
    if (run.status === 'STARTED') return { run_id: run.id, status: 'STARTED' };
    if (run.status !== 'PENDING') throw new ApiError(409, 'TICKET_USED', 'The competitive run request could not be processed.');
    const cfg = run.config as unknown as RunConfig;
    if (cfg.mode_id === 'daily' && !isDailyPractice(cfg)) {
      const utcDate = cfg.challenge_id!.split(':')[1]!;
      await this.consumeOfficialAttempt(playerId, utcDate, run.id);
    }
    await this.db.competitiveRun.updateMany({
      where: { id: run.id, status: 'PENDING' },
      data: { status: 'STARTED', receipt: { run_id: run.id, status: 'STARTED' } },
    });
    return { run_id: run.id, status: 'STARTED' };
  }

  async abandon(playerId: string, runId: string, input: {
    ticket: string; reason: 'player_exit' | 'network' | 'server_error'; idempotency_key: string;
  }) {
    await this.redis.rate('competitive-abandon', playerId, 20);
    if (!/^[a-zA-Z0-9_-]{8,96}$/.test(input.idempotency_key ?? '')) {
      throw new ApiError(400, 'INVALID_SUBMISSION', 'The competitive run request could not be processed.');
    }
    const run = await this.find(playerId, runId);
    this.requireMode(run.config);
    this.verify(run, input.ticket);
    const cfg = run.config as unknown as RunConfig;
    if (cfg.mode_id !== 'ranked' && cfg.mode_id !== 'daily' && cfg.mode_id !== 'managed') {
      throw new ApiError(400, 'UNSUPPORTED_RULESET', 'The competitive run request could not be processed.');
    }
    if (run.submissionKey === input.idempotency_key && run.receipt) return run.receipt;
    if (!OPEN_STATUSES.includes(run.status as typeof OPEN_STATUSES[number])) {
      if (run.submissionKey === input.idempotency_key) return run.receipt;
      throw new ApiError(409, 'TICKET_USED', 'The competitive run request could not be processed.');
    }

    if (cfg.mode_id === 'managed') {
      const receipt = {run_id:run.id,status:'ABANDONED',penalty_applied:false};
      await this.db.competitiveRun.updateMany({where:{id:run.id,status:{in:[...OPEN_STATUSES]}},
        data:{status:'ABANDONED',receipt,submissionKey:input.idempotency_key}});
      return (await this.find(playerId,runId)).receipt;
    }

    const officialDaily = cfg.mode_id === 'daily' && !isDailyPractice(cfg);
    const utcDate = officialDaily ? cfg.challenge_id!.split(':')[1]! : null;

    // Never started: cancel without consuming official daily attempt / RP.
    if (run.status === 'PENDING') {
      const receipt = { run_id: run.id, status: 'ABANDONED', penalty_applied: false, reason: input.reason };
      await this.db.competitiveRun.updateMany({
        where: { id: run.id, status: 'PENDING' },
        data: { status: 'ABANDONED', receipt, submissionKey: input.idempotency_key },
      });
      return receipt;
    }

    // Server fault: restore official daily attempt; no RP penalty.
    if (input.reason === 'server_error') {
      const receipt = { run_id: run.id, status: 'ABANDONED', penalty_applied: false, reason: input.reason };
      await this.db.$transaction(async (db) => {
        await db.competitiveRun.updateMany({
          where: { id: run.id, status: 'STARTED' },
          data: { status: 'ABANDONED', receipt, submissionKey: input.idempotency_key },
        });
        if (utcDate) {
          await db.onlineDailyAttempt.updateMany({
            where: { playerId, utcDate, runId: run.id },
            data: { status: 'RELEASED', runId: null },
          });
        }
      });
      return receipt;
    }

    // Network: grace window — resumable submit; official slot stays STARTED.
    if (input.reason === 'network') {
      const graceUntil = new Date(Date.now() + NETWORK_GRACE_MS);
      const receipt = {
        run_id: run.id, status: 'ABANDONED', penalty_applied: false, reason: input.reason,
        grace_until: graceUntil.toISOString(), resumable: true,
      };
      await this.db.competitiveRun.updateMany({
        where: { id: run.id, status: 'STARTED' },
        data: { status: 'ABANDONED', receipt, submissionKey: input.idempotency_key },
      });
      return receipt;
    }

    // Intentional exit after start.
    if (cfg.mode_id === 'daily') {
      const receipt = {
        run_id: run.id, status: 'ABANDONED', penalty_applied: false, reason: input.reason,
        official_attempt_consumed: officialDaily,
      };
      await this.db.$transaction(async (db) => {
        await db.competitiveRun.updateMany({
          where: { id: run.id, status: 'STARTED' },
          data: { status: 'ABANDONED', receipt, submissionKey: input.idempotency_key },
        });
        if (utcDate) {
          await db.onlineDailyAttempt.updateMany({
            where: { playerId, utcDate, runId: run.id },
            data: { status: 'ABANDONED' },
          });
        }
      });
      return receipt;
    }

    // Ranked intentional exit: controlled RP penalty.
    return this.db.$transaction(async (db) => {
      const updated = await db.competitiveRun.updateMany({
        where: { id: run.id, status: 'STARTED' },
        data: { status: 'ABANDONED', submissionKey: input.idempotency_key },
      });
      if (!updated.count) {
        const latest = await db.competitiveRun.findUnique({ where: { id: run.id } });
        if (latest?.submissionKey === input.idempotency_key) return latest.receipt;
        throw new ApiError(409, 'TICKET_USED', 'The competitive run request could not be processed.');
      }
      const runCfg = run.config as unknown as RunConfig;
      const seasonId = typeof runCfg.season_id === 'string' ? runCfg.season_id : null;
      const rating = await this.ratings.applyAbandonPenalty(db, playerId, run.id, seasonId);
      const receipt = {
        run_id: run.id, status: 'ABANDONED', penalty_applied: true,
        reason: input.reason, abandon_penalty_rp: ABANDON_PENALTY_RP, rating,
      };
      await db.competitiveRun.update({
        where: { id: run.id },
        data: { receipt: receipt as unknown as Prisma.InputJsonValue },
      });
      return receipt;
    }, { isolationLevel: 'Serializable' }).then(async (receipt) => {
      const runCfg = run.config as unknown as RunConfig;
      const seasonId = typeof runCfg.season_id === 'string' ? runCfg.season_id : null;
      await this.ratings.invalidateRpBoards(seasonId);
      return receipt;
    });
  }

  async status(playerId: string, runId: string) {
    const run = await this.find(playerId, runId);
    this.requireMode(run.config);
    if (OPEN_STATUSES.includes(run.status as typeof OPEN_STATUSES[number])
      && run.expiresAt.getTime() <= Date.now()) {
      await this.markExpired(run);
      return { run_id: run.id, status: 'EXPIRED', expires_at: run.expiresAt };
    }
    return run.receipt ?? { run_id: run.id, status: run.status, expires_at: run.expiresAt };
  }

  async chunk(playerId: string, runId: string, input: Chunk) {
    await this.redis.rate('competitive-evidence', playerId, 60);
    const run = await this.find(playerId, runId);
    this.requireMode(run.config);
    this.verify(run, input.ticket);
    if (!OPEN_STATUSES.includes(run.status as typeof OPEN_STATUSES[number])
      && !this.resumableAbandoned(run)) {
      throw new ApiError(409, 'TICKET_USED', 'The competitive run request could not be processed.');
    }
    if (run.expiresAt.getTime() <= Date.now()) {
      await this.markExpired(run);
      throw new ApiError(409, 'TICKET_EXPIRED', 'The competitive run request could not be processed.');
    }
    if (!Array.isArray(input.rounds) || input.rounds.length < 1 || input.rounds.length > CHUNK_SIZE
      || !Number.isSafeInteger(input.index) || input.index < 0) {
      throw new ApiError(400, 'INVALID_EVIDENCE', 'The competitive run request could not be processed.');
    }
    const log = run.evidence as unknown as ChunkLog | null ?? { rounds: [], digests: [] };
    const digest = sha256(JSON.stringify([input.previous_digest, input.index, input.rounds]));
    if (digest !== input.digest) throw new ApiError(400, 'INVALID_DIGEST', 'The competitive run request could not be processed.');
    if (log.digests[input.index] === digest) return { digest, index: input.index };
    if (input.index !== log.digests.length || input.previous_digest !== (log.digests.at(-1) ?? '')
      || log.rounds.length + input.rounds.length > MAX_ROUNDS) {
      throw new ApiError(409, 'CHUNK_ORDER', 'The competitive run request could not be processed.');
    }
    const allowedStatuses = this.resumableAbandoned(run)
      ? [...OPEN_STATUSES, 'ABANDONED']
      : [...OPEN_STATUSES];
    return this.db.$transaction(async (db) => {
      await this.verifyDuel(db, run);
      const updated = await db.competitiveRun.updateMany({
        where: {
          id: runId, status: { in: allowedStatuses },
          evidence: run.evidence === null ? { equals: Prisma.DbNull } : { equals: run.evidence },
        },
        data: {
          // Keep ABANDONED during network grace so resume submit still recognizes the grace window.
          status: run.status === 'ABANDONED' ? 'ABANDONED' : 'STARTED',
          evidence: { rounds: [...log.rounds, ...input.rounds], digests: [...log.digests, digest] } as unknown as Prisma.InputJsonValue,
        },
      });
      if (!updated.count) throw new ApiError(409, 'CHUNK_ORDER', 'The competitive run request could not be processed.');
      return { digest, index: input.index };
    }, { isolationLevel: 'Serializable' });
  }

  async submit(playerId: string, runId: string, input: Submission) {
    await this.redis.rate('competitive-submit', playerId, 30);
    const run = await this.find(playerId, runId);
    this.requireMode(run.config);
    this.verify(run, input.ticket);
    const cfg = run.config as unknown as RunConfig;
    const expectedRuleset = isCatalogMode(cfg) ? RANKED_CATALOG_VERSION : 1;
    if (Number.isSafeInteger(input.ruleset_version) && input.ruleset_version !== expectedRuleset) {
      await retainRisk(this.db,run.id,'CONFIG_VERSION_MISMATCH',{expected:expectedRuleset,received:input.ruleset_version});
    }
    if (!/^[a-zA-Z0-9_-]{8,96}$/.test(input.idempotency_key ?? '') || !Array.isArray(input.rounds)
      || input.rounds.length > CHUNK_SIZE || input.ruleset_version !== expectedRuleset) {
      throw new ApiError(400, 'INVALID_SUBMISSION', 'The competitive run request could not be processed.');
    }
    if (!OPEN_STATUSES.includes(run.status as typeof OPEN_STATUSES[number])
      && run.status !== 'ABANDONED') {
      if (run.submissionKey === input.idempotency_key) return run.receipt;
      await retainRisk(this.db,run.id,'DUPLICATE_SUBMISSION',{previous_status:run.status});
      throw new ApiError(409, 'TICKET_USED', 'The competitive run request could not be processed.');
    }
    // Allow resume submit during network-abandon grace when ticket still valid.
    if (run.status === 'ABANDONED') {
      const receipt = run.receipt as { resumable?: boolean; grace_until?: string } | null;
      if (!receipt?.resumable || !receipt.grace_until || Date.parse(receipt.grace_until) < Date.now()) {
        throw new ApiError(409, 'TICKET_USED', 'The competitive run request could not be processed.');
      }
    }
    if (run.expiresAt.getTime() <= Date.now()) {
      await this.markExpired(run);
      throw new ApiError(409, 'TICKET_EXPIRED', 'The competitive run request could not be processed.');
    }
    if (cfg.mode_id === 'managed' && run.status !== 'STARTED') throw new ApiError(409,'TICKET_USED','Start the challenge attempt before submitting.');
    const rounds = [...((run.evidence as unknown as ChunkLog | null)?.rounds ?? []), ...input.rounds];
    const verified = replay(cfg, run.seed, rounds, input);
    const sinceIssue = Date.now() - run.issuedAt.getTime();
    const eligible = verified !== null && input.session_duration_ms <= sinceIssue + 500;
    const automated = eligible && (verified!.suspicious
      || (rounds.length >= 10 && rounds.every((round) => round.inputs[0] && round.inputs[0].at_ms < 40)));
    const status = !eligible ? 'REJECTED' : automated ? 'REVIEW_REQUIRED' : 'ACCEPTED';
    const receipt: Record<string, unknown> = {
      run_id: run.id, status, score: eligible ? verified!.score : null, first_daily_completion: false,
    };
    return this.db.$transaction(async (db) => {
      await this.verifyDuel(db, run);
      const updated = await db.competitiveRun.updateMany({
        where: {
          id: run.id,
          status: { in: [...OPEN_STATUSES, 'ABANDONED'] },
          evidence: run.evidence === null ? { equals: Prisma.DbNull } : { equals: run.evidence },
        },
        data: { status, receipt: receipt as Prisma.InputJsonValue, submissionKey: input.idempotency_key },
      });
      if (!updated.count) {
        const latest = await db.competitiveRun.findUnique({ where: { id: run.id } });
        if (latest?.submissionKey === input.idempotency_key) return latest.receipt;
        throw new ApiError(409, 'TICKET_USED', 'The competitive run request could not be processed.');
      }
      if (!eligible || automated) {
        const firstInputs = rounds.flatMap(round=>Number.isFinite(round?.inputs?.[0]?.at_ms) ? [round.inputs[0]!.at_ms] : []);
        const summary = {rounds:rounds.length,sub_40_ms:firstInputs.filter(ms=>ms>=0 && ms<40).length,
          server_elapsed_ms:sinceIssue,reported_duration_ms:input.session_duration_ms};
        await retainRisk(db,run.id,!verified ? 'INVALID_EVIDENCE' : automated ? 'ABNORMAL_REACTION' : 'IMPOSSIBLE_DURATION',summary);
        const recent = await db.competitiveRun.findMany({where:{playerId,status:{in:['REJECTED','REVIEW_REQUIRED']},
          issuedAt:{gte:new Date(Date.now()-7*86_400_000)}},orderBy:{issuedAt:'desc'},select:{id:true},take:3});
        if (recent.length===3) await retainRisk(db,run.id,'REPEATED_REJECTIONS',{minimum_runs:3,window_days:7});
      } else if (cfg.mode_id==='ranked') {
        const baseline = await db.competitiveScore.findMany({where:{playerId,partition:run.partition},
          orderBy:{acceptedAt:'desc'},select:{score:true},take:40});
        const outlier = scoreOutlier(baseline.map(row=>row.score),verified!.score);
        if (outlier) await retainRisk(db,run.id,'SCORE_OUTLIER',outlier);
      }
      const practice = isDailyPractice(cfg);
      if (cfg.mode_id === 'managed') {
        receipt.practice = cfg.managed!.practice;
        receipt.qualified = status === 'ACCEPTED' && !cfg.managed!.practice
          && await this.managed.qualifyingCompletion(db,run.id,verified!.score);
        await db.competitiveRun.update({where:{id:run.id},data:{receipt:receipt as Prisma.InputJsonValue}});
      } else if (status === 'ACCEPTED' && cfg.mode_id === 'duel') {
        const stats = matchStatsFromRounds(rounds);
        await this.duels.recordAcceptedRun(db, playerId, cfg.challenge_id!, run.id, verified!.score, stats);
        receipt.stats = stats;
        receipt.duel_id = cfg.challenge_id;
        await db.competitiveRun.update({ where: { id: run.id }, data: { receipt: receipt as Prisma.InputJsonValue } });
      } else if (status === 'ACCEPTED' && cfg.mode_id !== 'duel' && !practice) {
        await db.competitiveScore.create({ data: { runId, playerId, partition: run.partition, score: verified!.score } });
        if (cfg.mode_id === 'daily') {
          const utcDate = cfg.challenge_id!.split(':')[1]!;
          const stats = matchStatsFromRounds(rounds);
          const rewarded = await this.daily.applyOfficialRewards(
            db, playerId, utcDate, cfg.challenge_id!, run.id, verified!.score, stats,
          );
          receipt.first_daily_completion = rewarded.first_daily_completion;
          receipt.rewards = rewarded.rewards;
          receipt.streak = rewarded.streak
            ? {
              current: rewarded.streak.currentStreak,
              longest: rewarded.streak.longestStreak,
              last_completed_challenge: rewarded.streak.lastUtcDate,
            }
            : null;
          receipt.stats = stats;
        }
        if (cfg.mode_id === 'ranked') {
          const seasonId = typeof cfg.season_id === 'string' ? cfg.season_id : null;
          receipt.rating = await this.ratings.applyAcceptedMatch(
            db, playerId, run.id, verified!.score, rounds, cfg.duration_ms, seasonId,
          );
        }
        if (cfg.mode_id !== 'daily' || receipt.first_daily_completion) {
          await db.progressionTransaction.create({ data: {
            id: `ranked:${run.id}:xp`, playerId, kind: 'ranked_xp',
            payload: { amount: cfg.mode_id === 'daily' ? 150 : verified!.score * 5 + 20 },
          } });
        }
        await db.competitiveRun.update({ where: { id: run.id }, data: { receipt: receipt as Prisma.InputJsonValue } });
      } else if (status === 'ACCEPTED' && practice) {
        receipt.practice = true;
        receipt.first_daily_completion = false;
        await db.competitiveRun.update({ where: { id: run.id }, data: { receipt: receipt as Prisma.InputJsonValue } });
      }
      return receipt;
    }, { isolationLevel: 'Serializable' }).catch(async (error:unknown) => {
      if (error instanceof Prisma.PrismaClientKnownRequestError && error.code==='P2034') {
        const latest = await this.db.competitiveRun.findUnique({where:{id:run.id},select:{status:true,submissionKey:true,receipt:true}});
        if (latest?.submissionKey && latest.submissionKey===input.idempotency_key) return latest.receipt;
        if (latest?.submissionKey) {
          await retainRisk(this.db,run.id,'DUPLICATE_SUBMISSION',{previous_status:latest.status});
          throw new ApiError(409,'TICKET_USED','The competitive run request could not be processed.');
        }
      }
      throw error;
    }).then(async (result) => {
      if (result && (result as { status?: string }).status === 'ACCEPTED' && cfg.mode_id === 'duel') {
        await this.duels.resolveIfReady(cfg.challenge_id!);
      }
      if (result && (result as { status?: string }).status === 'ACCEPTED' && cfg.mode_id !== 'duel'
        && cfg.mode_id !== 'managed' && !isDailyPractice(cfg)) {
        await this.leaderboards.invalidatePartition(run.partition);
        if (cfg.mode_id === 'ranked') {
          const seasonId = typeof cfg.season_id === 'string' ? cfg.season_id : null;
          await this.ratings.invalidateRpBoards(seasonId);
        }
      }
      return result;
    });
  }

  private async assertOfficialSlotAvailable(
    playerId: string, utcDate: string, db: Prisma.TransactionClient = this.db,
  ) {
    const completion = await db.dailyCompetitionCompletion.findUnique({
      where: { playerId_utcDate: { playerId, utcDate } },
    });
    if (completion) {
      throw new ApiError(409, 'DAILY_ALREADY_COMPLETED', 'The official daily attempt was already completed.');
    }
    const attempt = await db.onlineDailyAttempt.findUnique({ where: { playerId_utcDate: { playerId, utcDate } } });
    if (attempt && ['STARTED', 'ABANDONED', 'COMPLETED'].includes(attempt.status)) {
      throw new ApiError(409, 'DAILY_ATTEMPT_USED', 'The official daily attempt is no longer available.');
    }
  }

  private async consumeOfficialAttempt(playerId: string, utcDate: string, runId: string) {
    await this.db.$transaction(async (db) => {
      const completion = await db.dailyCompetitionCompletion.findUnique({
        where: { playerId_utcDate: { playerId, utcDate } },
      });
      if (completion) throw new ApiError(409, 'DAILY_ALREADY_COMPLETED', 'The official daily attempt was already completed.');
      const existing = await db.onlineDailyAttempt.findUnique({ where: { playerId_utcDate: { playerId, utcDate } } });
      if (existing?.status === 'STARTED' && existing.runId === runId) return;
      if (existing && ['STARTED', 'ABANDONED', 'COMPLETED'].includes(existing.status)) {
        throw new ApiError(409, 'DAILY_ATTEMPT_USED', 'The official daily attempt is no longer available.');
      }
      await db.onlineDailyAttempt.upsert({
        where: { playerId_utcDate: { playerId, utcDate } },
        create: { playerId, utcDate, runId, status: 'STARTED' },
        update: { runId, status: 'STARTED' },
      });
    }, { isolationLevel: 'Serializable' });
  }

  private resumableAbandoned(run: { status: string; receipt: unknown }): boolean {
    if (run.status !== 'ABANDONED') return false;
    const receipt = run.receipt as { resumable?: boolean; grace_until?: string } | null;
    return Boolean(receipt?.resumable && receipt.grace_until && Date.parse(receipt.grace_until) >= Date.now());
  }

  private async markExpired(run: { id: string; status: string }) {
    if (!OPEN_STATUSES.includes(run.status as typeof OPEN_STATUSES[number])) return;
    await this.db.competitiveRun.updateMany({
      where: { id: run.id, status: { in: [...OPEN_STATUSES] } },
      data: { status: 'EXPIRED', receipt: { run_id: run.id, status: 'EXPIRED', penalty_applied: false } },
    });
  }

  private async verifyDuel(db: Prisma.TransactionClient, run: { id: string; playerId: string; config: unknown }) {
    const cfg = run.config as RunConfig;
    if (cfg.mode_id !== 'duel') return;
    const participant = await db.duelParticipant.findFirst({
      where: {
        runId: run.id, playerId: run.playerId, duelId: cfg.challenge_id,
        duel: {
          state: { in: ['ACCEPTED', 'IN_PROGRESS', 'WAITING_FOR_OPPONENT'] },
          OR: [
            { playExpiresAt: { gt: new Date() } },
            { playExpiresAt: null, expiresAt: { gt: new Date() } },
          ],
        },
      },
      include: { duel: true },
    });
    if (!participant) throw new ApiError(409, 'DUEL_CLOSED', 'The duel attempt is unavailable.');
    const { creatorId, inviteeId } = participant.duel;
    if (await db.playerBlock.findFirst({ where: { OR: [
      { blockerId: creatorId, blockedId: inviteeId }, { blockerId: inviteeId, blockedId: creatorId },
    ] } })) throw new ApiError(409, 'DUEL_CLOSED', 'The duel attempt is unavailable.');
  }

  private requireMode(config: unknown) {
    const mode = (config as RunConfig).mode_id;
    if (mode === 'managed') return;
    this.config.require(mode === 'duel' ? 'FEATURE_DUELS'
      : mode === 'daily' ? 'FEATURE_ONLINE_DAILY_CHALLENGES' : 'FEATURE_RANKED_PLAY');
  }

  private async find(playerId: string, runId: string) {
    if (!/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(runId)) {
      throw new ApiError(404, 'RUN_NOT_FOUND', 'The competitive run request could not be processed.');
    }
    const run = await this.db.competitiveRun.findFirst({ where: { id: runId, playerId } });
    if (!run) throw new ApiError(404, 'RUN_NOT_FOUND', 'The competitive run request could not be processed.');
    return run;
  }

  private sign(id: string, player: string, seed: string, p: string, expires: Date): string {
    return createHmac('sha256', this.config.ticketSigningKey)
      .update(JSON.stringify([id, player, seed, p, expires.toISOString()])).digest('hex');
  }

  private verify(run: { id: string; playerId: string; seed: string; partition: string; expiresAt: Date }, ticket: string) {
    if (typeof ticket !== 'string' || !/^[a-f0-9]{64}$/.test(ticket)) {
      throw new ApiError(403, 'INVALID_TICKET', 'The competitive run request could not be processed.');
    }
    const expected = this.sign(run.id, run.playerId, run.seed, run.partition, run.expiresAt);
    if (!timingSafeEqual(Buffer.from(ticket, 'hex'), Buffer.from(expected, 'hex'))) {
      throw new ApiError(403, 'INVALID_TICKET', 'The competitive run request could not be processed.');
    }
  }
}
