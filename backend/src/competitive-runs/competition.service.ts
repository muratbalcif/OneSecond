import { Injectable } from '@nestjs/common';
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { Prisma } from '@prisma/client';
import { Config } from '../config/config';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { ApiError } from '../common/http';
import { LeaderboardService } from '../leaderboards/leaderboards.service';
import { RankedRatingService } from '../ranked/rating.service';
import { RANKED_DURATION_MS } from '../ranked/leagues';
import { CHUNK_SIZE, dailyId, dailySeed, Evidence, MAX_ROUNDS, partition, replay, RunConfig, sha256, Submission, supports } from './rules';

interface Chunk {
  ticket: string;
  index: number;
  previous_digest: string;
  digest: string;
  rounds: Evidence[];
}
interface ChunkLog { rounds: Evidence[]; digests: string[]; }

@Injectable()
export class CompetitionService {
  constructor(private readonly db: PrismaService, private readonly config: Config,
    private readonly redis: RedisService, private readonly leaderboards: LeaderboardService,
    private readonly ratings: RankedRatingService) {}

  async issue(playerId: string, cfg: RunConfig, seed?: string, db: Prisma.TransactionClient = this.db) {
    this.config.require(cfg.mode_id === 'duel' ? 'FEATURE_DUELS'
      : cfg.mode_id === 'daily' ? 'FEATURE_ONLINE_DAILY_CHALLENGES' : 'FEATURE_RANKED_PLAY');
    await this.redis.rate('competitive-start', playerId, 12);
    const normalized: RunConfig = cfg.mode_id === 'ranked'
      ? { ...cfg, duration_ms: RANKED_DURATION_MS, challenge_id: undefined, category_id: undefined }
      : cfg;
    if (!supports(normalized)) throw new ApiError(400, 'UNSUPPORTED_RULESET', 'The competitive run request could not be processed.');
    const now = new Date();
    if (normalized.mode_id === 'daily' && normalized.challenge_id !== dailyId(now, normalized.duration_ms)) {
      throw new ApiError(400, 'CHALLENGE_CLOSED', 'The competitive run request could not be processed.');
    }
    const expiry = new Date(now.getTime()
      + (['daily', 'duel', 'ranked'].includes(normalized.mode_id) ? 30 : 60) * 60_000);
    const run = await db.competitiveRun.create({ data: {
      playerId, config: { ...normalized }, partition: partition(normalized), issuedAt: now, expiresAt: expiry,
      seed: normalized.mode_id === 'daily' ? dailySeed(normalized.challenge_id!) : seed ?? randomBytes(16).toString('hex'),
    } });
    return { run_id: run.id, seed: run.seed, ticket: this.sign(run.id, playerId, run.seed, run.partition, expiry),
      issued_at: run.issuedAt, expires_at: expiry, ruleset_version: 1, generator_version: 1, config: normalized };
  }

  async status(playerId: string, runId: string) {
    const run = await this.find(playerId, runId);
    this.requireMode(run.config);
    return run.receipt ?? { run_id: run.id, status: run.status, expires_at: run.expiresAt };
  }

  async chunk(playerId: string, runId: string, input: Chunk) {
    await this.redis.rate('competitive-evidence', playerId, 60);
    const run = await this.find(playerId, runId);
    this.requireMode(run.config);
    this.verify(run, input.ticket);
    if (run.status !== 'PENDING') throw new ApiError(409, 'TICKET_USED', 'The competitive run request could not be processed.');
    if (run.expiresAt.getTime() <= Date.now()) throw new ApiError(409, 'TICKET_EXPIRED', 'The competitive run request could not be processed.');
    if (!Array.isArray(input.rounds) || input.rounds.length < 1 || input.rounds.length > CHUNK_SIZE
      || !Number.isSafeInteger(input.index) || input.index < 0) throw new ApiError(400, 'INVALID_EVIDENCE', 'The competitive run request could not be processed.');
    const log = run.evidence as unknown as ChunkLog | null ?? { rounds: [], digests: [] };
    const digest = sha256(JSON.stringify([input.previous_digest, input.index, input.rounds]));
    if (digest !== input.digest) throw new ApiError(400, 'INVALID_DIGEST', 'The competitive run request could not be processed.');
    if (log.digests[input.index] === digest) return { digest, index: input.index };
    if (input.index !== log.digests.length || input.previous_digest !== (log.digests.at(-1) ?? '')
      || log.rounds.length + input.rounds.length > MAX_ROUNDS) throw new ApiError(409, 'CHUNK_ORDER', 'The competitive run request could not be processed.');
    return this.db.$transaction(async (db) => {
      await this.verifyDuel(db, run);
      const updated = await db.competitiveRun.updateMany({ where: {
        id: runId, status: 'PENDING',
      evidence: run.evidence === null ? { equals: Prisma.DbNull } : { equals: run.evidence },
    }, data: { evidence: { rounds: [...log.rounds, ...input.rounds], digests: [...log.digests, digest] } as unknown as Prisma.InputJsonValue } });
      if (!updated.count) throw new ApiError(409, 'CHUNK_ORDER', 'The competitive run request could not be processed.');
      return { digest, index: input.index };
    }, { isolationLevel: 'Serializable' });
  }

  async submit(playerId: string, runId: string, input: Submission) {
    await this.redis.rate('competitive-submit', playerId, 30);
    const run = await this.find(playerId, runId);
    this.requireMode(run.config);
    this.verify(run, input.ticket);
    if (!/^[a-zA-Z0-9_-]{8,96}$/.test(input.idempotency_key ?? '') || !Array.isArray(input.rounds)
      || input.rounds.length > CHUNK_SIZE || input.ruleset_version !== 1) throw new ApiError(400, 'INVALID_SUBMISSION', 'The competitive run request could not be processed.');
    if (run.status !== 'PENDING') {
      if (run.submissionKey === input.idempotency_key) return run.receipt;
      throw new ApiError(409, 'TICKET_USED', 'The competitive run request could not be processed.');
    }
    if (run.expiresAt.getTime() <= Date.now()) throw new ApiError(409, 'TICKET_EXPIRED', 'The competitive run request could not be processed.');
    const cfg = run.config as unknown as RunConfig;
    const rounds = [...((run.evidence as unknown as ChunkLog | null)?.rounds ?? []), ...input.rounds];
    const verified = replay(cfg, run.seed, rounds, input);
    const sinceIssue = Date.now() - run.issuedAt.getTime();
    const eligible = verified !== null && input.session_duration_ms <= sinceIssue + 500;
    const automated = eligible && rounds.length >= 10 && rounds.every((round) =>
      round.inputs[0] && round.inputs[0].at_ms < 40);
    const status = !eligible ? 'REJECTED' : automated ? 'REVIEW_REQUIRED' : 'ACCEPTED';
    const receipt: Record<string, unknown> = {
      run_id: run.id, status, score: eligible ? verified!.score : null, first_daily_completion: false,
    };
    return this.db.$transaction(async (db) => {
      await this.verifyDuel(db, run);
      const updated = await db.competitiveRun.updateMany({ where: { id: run.id, status: 'PENDING',
        evidence: run.evidence === null ? { equals: Prisma.DbNull } : { equals: run.evidence },
      }, data: { status, receipt: receipt as Prisma.InputJsonValue, submissionKey: input.idempotency_key } });
      if (!updated.count) {
        const latest = await db.competitiveRun.findUnique({ where: { id: run.id } });
        if (latest?.submissionKey === input.idempotency_key) return latest.receipt;
        throw new ApiError(409, 'TICKET_USED', 'The competitive run request could not be processed.');
      }
      if (status === 'ACCEPTED' && cfg.mode_id !== 'duel') {
        await db.competitiveScore.create({ data: { runId, playerId, partition: run.partition, score: verified!.score } });
        if (cfg.mode_id === 'daily') {
          const utcDate = cfg.challenge_id!.split(':')[1]!;
          const completed = await db.dailyCompetitionCompletion.createMany({
            data: { playerId, utcDate }, skipDuplicates: true,
          });
          receipt.first_daily_completion = completed.count > 0;
        }
        if (cfg.mode_id === 'ranked') {
          receipt.rating = await this.ratings.applyAcceptedMatch(
            db, playerId, run.id, verified!.score, rounds, cfg.duration_ms,
          );
        }
        if (cfg.mode_id !== 'daily' || receipt.first_daily_completion) {
          await db.progressionTransaction.create({ data: {
            id: `ranked:${run.id}:xp`, playerId, kind: 'ranked_xp',
            payload: { amount: cfg.mode_id === 'daily' ? 150 : verified!.score * 5 + 20 },
          } });
        }
        await db.competitiveRun.update({ where: { id: run.id }, data: { receipt: receipt as Prisma.InputJsonValue } });
      }
      return receipt;
    }, { isolationLevel: 'Serializable' }).then(async (result) => {
      if (result && (result as { status?: string }).status === 'ACCEPTED' && cfg.mode_id !== 'duel') {
        await this.leaderboards.invalidatePartition(run.partition);
        if (cfg.mode_id === 'ranked') await this.ratings.invalidateRpBoards();
      }
      return result;
    });
  }

  private async verifyDuel(db: Prisma.TransactionClient, run: { id: string; playerId: string; config: unknown }) {
    const cfg = run.config as RunConfig;
    if (cfg.mode_id !== 'duel') return;
    const participant = await db.duelParticipant.findFirst({
      where: { runId: run.id, playerId: run.playerId, duelId: cfg.challenge_id,
        duel: { state: 'IN_PROGRESS', expiresAt: { gt: new Date() } } },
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
    this.config.require(mode === 'duel' ? 'FEATURE_DUELS'
      : mode === 'daily' ? 'FEATURE_ONLINE_DAILY_CHALLENGES' : 'FEATURE_RANKED_PLAY');
  }

  private async find(playerId: string, runId: string) {
    if (!/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(runId)) throw new ApiError(404, 'RUN_NOT_FOUND', 'The competitive run request could not be processed.');
    const run = await this.db.competitiveRun.findFirst({ where: { id: runId, playerId } });
    if (!run) throw new ApiError(404, 'RUN_NOT_FOUND', 'The competitive run request could not be processed.');
    return run;
  }

  private sign(id: string, player: string, seed: string, p: string, expires: Date): string {
    return createHmac('sha256', this.config.ticketSigningKey)
      .update(JSON.stringify([id, player, seed, p, expires.toISOString()])).digest('hex');
  }

  private verify(run: { id: string; playerId: string; seed: string; partition: string; expiresAt: Date }, ticket: string) {
    if (typeof ticket !== 'string' || !/^[a-f0-9]{64}$/.test(ticket)) throw new ApiError(403, 'INVALID_TICKET', 'The competitive run request could not be processed.');
    const expected = this.sign(run.id, run.playerId, run.seed, run.partition, run.expiresAt);
    if (!timingSafeEqual(Buffer.from(ticket, 'hex'), Buffer.from(expected, 'hex'))) {
      throw new ApiError(403, 'INVALID_TICKET', 'The competitive run request could not be processed.');
    }
  }
}
