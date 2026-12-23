import { forwardRef, Inject, Injectable, Optional } from '@nestjs/common';
import { LiveConfigService } from '../admin/live-config.service';
import { economyPolicy } from '../admin/live-config';
import { Duel, Prisma } from '@prisma/client';
import { randomBytes, randomUUID } from 'node:crypto';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { ApiError } from '../common/http';
import { RedisService } from '../common/redis.service';
import { CompetitionService } from '../competitive-runs/competition.service';
import {
  MatchRulesError, RANKED_CATALOG_VERSION, RANKED_SESSION_DURATION_MS, parseMatchRules, rulesFromColumns, type MatchRules,
} from '../competitive-runs/catalog';
import { normalizeFriendCode, presentPlayer, PUBLIC_PLAYER_SELECT as publicPlayer, type PublicPlayer } from './player-identity';
import { DUEL_LIMITS } from './duel-limits';



type MatchStats = {
  correct: number;
  incorrect: number;
  timeouts: number;
  average_reaction_ms: number | null;
  reaction_sum_ms: number;
  reaction_samples: number;
  accuracy: number;
};

function pair(a: string, b: string) {
  return a < b ? { lowId: a, highId: b } : { lowId: b, highId: a };
}

function safeId(value: string) {
  if (typeof value !== 'string' || !/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(value)) {
    throw new ApiError(400, 'INVALID_RESOURCE_ID', 'The resource ID is invalid.');
  }
  return value;
}

/** Validated match setup, or null for clients that predate it. */
export function requestRules(raw: unknown): MatchRules | null {
  try {
    return parseMatchRules(raw);
  } catch (error) {
    if (error instanceof MatchRulesError) throw new ApiError(400, 'INVALID_MATCH_RULES', 'The match settings are invalid.');
    throw error;
  }
}

const ruleColumns = (rules: MatchRules | null) =>
  rules ? { difficulty: rules.difficulty, roundDurationMs: rules.round_duration_ms } : {};

function input(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new ApiError(400, 'INVALID_INPUT', 'The requested social action is unavailable.');
  }
  return value as Record<string, unknown>;
}


export function compareResults(
  a: { score: number; correct: number; timeouts: number; reaction: number | null },
  b: { score: number; correct: number; timeouts: number; reaction: number | null },
): -1 | 0 | 1 {
  if (a.score !== b.score) return a.score > b.score ? 1 : -1;
  if (a.correct !== b.correct) return a.correct > b.correct ? 1 : -1;
  if (a.timeouts !== b.timeouts) return a.timeouts < b.timeouts ? 1 : -1;
  if (a.reaction != null && b.reaction != null && a.reaction !== b.reaction) {
    return a.reaction < b.reaction ? 1 : -1;
  }
  return 0;
}

@Injectable()
export class DuelsService {
  constructor(
    private readonly db: PrismaService,
    private readonly config: Config,
    private readonly redis: RedisService,
    @Inject(forwardRef(() => CompetitionService)) private readonly competition: CompetitionService,
    @Optional() private readonly live?: LiveConfigService,
  ) {}

  private duelRewards() {
    return economyPolicy(this.live?.current('economy').payload ?? {}, this.config).duel;
  }

  private async serial<T>(work: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    for (let attempt = 0; ; attempt += 1) {
      try {
        return await this.db.$transaction(work, { isolationLevel: 'Serializable' });
      } catch (error) {
        if (!(error instanceof Prisma.PrismaClientKnownRequestError)
          || !['P2034', 'P2002'].includes(error.code) || attempt === 3) throw error;
      }
    }
  }

  private present(player: PublicPlayer) {
    return presentPlayer(player);
  }

  private async unblocked(db: Prisma.TransactionClient, a: string, b: string) {
    if (await db.playerBlock.findFirst({
      where: { OR: [{ blockerId: a, blockedId: b }, { blockerId: b, blockedId: a }] },
    })) {
      throw new ApiError(403, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    }
  }

  /** OS-44: canonical `player_id` first; `publicCode` (any accepted spelling) for older releases. */
  private async requireFriendTarget(db: Prisma.TransactionClient, owner: string, body: Record<string, unknown>) {
    const id = body.player_id ?? body.playerId;
    const code = normalizeFriendCode(body.publicCode ?? body.public_code);
    if (!(typeof id === 'string' && id) && !code) {
      throw new ApiError(400, 'INVALID_PLAYER_CODE', 'The requested social action is unavailable.');
    }
    const target = await db.player.findFirst({
      where: typeof id === 'string' && id ? { id: safeId(id) } : { publicCode: code! }, include: { profile: true },
    });
    if (!target || target.deletingAt || target.id === owner || !target.profile) {
      throw new ApiError(404, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    }
    if (!target.profile.duelInvites) {
      throw new ApiError(403, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    }
    await this.unblocked(db, owner, target.id);
    if (!(await db.friendship.findUnique({ where: { lowId_highId: pair(owner, target.id) } }))) {
      throw new ApiError(403, 'DUEL_FRIEND_REQUIRED', 'The requested social action is unavailable.');
    }
    return target.id;
  }

  private async findDuel(db: Prisma.TransactionClient | PrismaService, actor: string, id: string) {
    const duel = await db.duel.findFirst({
      where: { id: safeId(id), OR: [{ creatorId: actor }, { inviteeId: actor }] },
    });
    if (!duel) throw new ApiError(404, 'DUEL_NOT_FOUND', 'The requested social action is unavailable.');
    return duel;
  }

  private async notify(
    tx: Prisma.TransactionClient, playerId: string, kind: string, dedupeKey: string, payload: Prisma.InputJsonValue,
  ) {
    await tx.socialNotification.createMany({
      data: { playerId, kind, dedupeKey, payload },
      skipDuplicates: true,
    });
    const { enqueuePushOutbox } = await import('../notifications/outbox');
    await enqueuePushOutbox(tx, playerId, kind, dedupeKey, payload);
  }

  private async assertDailyInviteBudget(creatorId: string) {
    const day = new Date().toISOString().slice(0, 10);
    const key = `os:duel-invite-day:${creatorId}:${day}`;
    try {
      const count = await this.redis.client.incr(key);
      if (count === 1) await this.redis.client.expire(key, 86_400);
      if (count > DUEL_LIMITS.maxDailyOutgoingInvites) {
        throw new ApiError(429, 'DUEL_DAILY_LIMIT', 'The requested social action is unavailable.');
      }
    } catch (error) {
      if (error instanceof ApiError) throw error;
    }
  }

  invite(creatorId: string, raw: unknown) {
    this.config.require('FEATURE_DUELS');
    this.config.require('FEATURE_FRIENDS');
    const body = input(raw);
    return this.serial(async (tx) => {
      const rules = requestRules(body.rules);
      const inviteeId = await this.requireFriendTarget(tx, creatorId, body);
      const now = new Date();
      const declined = await tx.duel.findFirst({
        where: {
          OR: [{ creatorId, inviteeId }, { creatorId: inviteeId, inviteeId: creatorId }],
          state: 'DECLINED',
          createdAt: { gt: new Date(now.getTime() - DUEL_LIMITS.declineCooldownMinutes * 60_000) },
        },
      });
      if (declined) throw new ApiError(429, 'DUEL_COOLDOWN', 'The requested social action is unavailable.');
      const activePair = await tx.duel.findFirst({
        where: {
          AND: [
            { OR: [{ creatorId, inviteeId }, { creatorId: inviteeId, inviteeId: creatorId }] },
            { state: { in: ['INVITED', 'ACCEPTED', 'IN_PROGRESS', 'WAITING_FOR_OPPONENT'] } },
            { OR: [{ expiresAt: { gt: now } }, { playExpiresAt: { gt: now } }] },
          ],
        },
      });
      if (activePair) throw new ApiError(409, 'DUEL_ALREADY_ACTIVE', 'The requested social action is unavailable.');
      const activeCount = await tx.duel.count({
        where: {
          AND: [
            { OR: [{ creatorId }, { inviteeId: creatorId }] },
            { state: { in: ['INVITED', 'ACCEPTED', 'IN_PROGRESS', 'WAITING_FOR_OPPONENT'] } },
            { OR: [{ expiresAt: { gt: now } }, { playExpiresAt: { gt: now } }] },
          ],
        },
      });
      if (activeCount >= DUEL_LIMITS.maxActivePerPlayer) {
        throw new ApiError(409, 'DUEL_ACTIVE_LIMIT', 'The requested social action is unavailable.');
      }
      await this.assertDailyInviteBudget(creatorId);
      const expiresAt = new Date(now.getTime() + DUEL_LIMITS.inviteTtlHours * 3600_000);
      const seed = randomBytes(16).toString('hex');
      const row = await tx.duel.create({
        data: {
          creatorId, inviteeId, seed,
          capability: 'one_handed',
          rulesetVersion: RANKED_CATALOG_VERSION,
          catalogVersion: this.config.gameCatalog() ?? RANKED_CATALOG_VERSION,
          durationMs: RANKED_SESSION_DURATION_MS,
          ...ruleColumns(rules),
          expiresAt, state: 'INVITED',
        },
      });
      await this.notify(tx, inviteeId, 'DUEL_INVITED', row.id, {
        duel_id: row.id, from_player_id: creatorId,
      });
      const invitee = await tx.player.findUnique({ where: { id: inviteeId }, select: publicPlayer });
      return {
        id: row.id, state: row.state, duration_ms: row.durationMs,
        expires_at: row.expiresAt, ruleset_version: row.rulesetVersion, rounds: DUEL_LIMITS.rounds,
        rules: rulesFromColumns(row.difficulty, row.roundDurationMs),
        opponent: invitee ? this.present(invitee) : null,
      };
    });
  }

  /**
   * OS-37 Quick Match: two queued strangers get an already-accepted duel inside the matchmaking
   * transaction, so the existing duel start / verified submission / tie / reward rules apply unchanged.
   * No friendship is required, but blocks still apply.
   */
  async createMatched(tx: Prisma.TransactionClient, creatorId: string, inviteeId: string, playTtlMs: number,
    rules: MatchRules | null = null) {
    await this.unblocked(tx, creatorId, inviteeId);
    const now = Date.now();
    return tx.duel.create({
      data: {
        creatorId, inviteeId, seed: randomBytes(16).toString('hex'),
        capability: 'one_handed',
        rulesetVersion: RANKED_CATALOG_VERSION,
        catalogVersion: this.config.gameCatalog() ?? RANKED_CATALOG_VERSION,
        durationMs: RANKED_SESSION_DURATION_MS,
        ...ruleColumns(rules),
        expiresAt: new Date(now + playTtlMs), playExpiresAt: new Date(now + playTtlMs), state: 'ACCEPTED',
      },
    });
  }

  respond(actor: string, id: string, state: 'ACCEPTED' | 'DECLINED' | 'CANCELLED') {
    this.config.require('FEATURE_DUELS');
    return this.serial(async (tx) => {
      const duel = await this.findDuel(tx, actor, id);
      if ((state === 'CANCELLED' ? duel.creatorId : duel.inviteeId) !== actor) {
        throw new ApiError(403, 'DUEL_ROLE', 'The requested social action is unavailable.');
      }
      if (duel.state === state) return { id, state };
      if (duel.state !== 'INVITED' || duel.expiresAt <= new Date()) {
        throw new ApiError(409, 'DUEL_CLOSED', 'The requested social action is unavailable.');
      }
      await this.unblocked(tx, duel.creatorId, duel.inviteeId);
      const playExpiresAt = state === 'ACCEPTED'
        ? new Date(Date.now() + DUEL_LIMITS.playTtlHours * 3600_000) : null;
      await tx.duel.update({
        where: { id },
        data: { state, ...(playExpiresAt ? { playExpiresAt } : {}) },
      });
      if (state === 'ACCEPTED') {
        await this.notify(tx, duel.creatorId, 'DUEL_ACCEPTED', id, {
          duel_id: id, from_player_id: actor,
        });
      } else if (state === 'DECLINED') {
        await this.notify(tx, duel.creatorId, 'DUEL_DECLINED', id, {
          duel_id: id, from_player_id: actor,
        });
      }
      return { id, state, play_expires_at: playExpiresAt };
    });
  }

  async start(playerId: string, id: string) {
    this.config.require('FEATURE_DUELS');
    return this.serial(async (tx) => {
      const duel = await this.expireOne(tx, await this.findDuel(tx, playerId, id));
      await this.unblocked(tx, duel.creatorId, duel.inviteeId);
      if (!['ACCEPTED', 'IN_PROGRESS', 'WAITING_FOR_OPPONENT'].includes(duel.state)) {
        throw new ApiError(409, 'DUEL_CLOSED', 'The requested social action is unavailable.');
      }
      const deadline = duel.playExpiresAt ?? duel.expiresAt;
      if (deadline <= new Date()) throw new ApiError(409, 'DUEL_CLOSED', 'The requested social action is unavailable.');
      const old = await tx.duelParticipant.findFirst({ where: { duelId: id, playerId } });
      if (old?.runId) throw new ApiError(409, 'DUEL_ATTEMPT_USED', 'The requested social action is unavailable.');
      if (old?.status === 'COMPLETED' || old?.status === 'FORFEITED') {
        throw new ApiError(409, 'DUEL_ATTEMPT_USED', 'The requested social action is unavailable.');
      }
      const match = rulesFromColumns(duel.difficulty, duel.roundDurationMs, duel.catalogVersion);
      const run = await this.competition.issue(playerId, {
        mode_id: 'duel', challenge_id: id, duration_ms: RANKED_SESSION_DURATION_MS,
        capability_partition: 'one_handed', assistance_partition: 'standard',
        ruleset_version: RANKED_CATALOG_VERSION, client_version: '1.0',
        ...(match ? { match } : {}), catalog: duel.catalogVersion,
      }, duel.seed, tx);
      await tx.duelParticipant.upsert({
        where: { duelId_playerId: { duelId: id, playerId } },
        create: { duelId: id, playerId, runId: String(run.run_id), status: 'STARTED' },
        update: { runId: String(run.run_id), status: 'STARTED' },
      });
      if (duel.state === 'ACCEPTED') {
        await tx.duel.update({ where: { id }, data: { state: 'IN_PROGRESS' } });
      }
      return run;
    });
  }

  async rematch(playerId: string, id: string) {
    this.config.require('FEATURE_DUELS');
    const duel = await this.findDuel(this.db, playerId, id);
    const finished = await this.db.duelResult.findUnique({ where: { duelId: id } });
    if (!finished && !['COMPLETED', 'FORFEITED', 'EXPIRED'].includes(duel.state)) {
      throw new ApiError(409, 'DUEL_NOT_FINISHED', 'The requested social action is unavailable.');
    }
    const other = duel.creatorId === playerId ? duel.inviteeId : duel.creatorId;
    const opponent = await this.db.player.findUnique({ where: { id: other } });
    if (!opponent) throw new ApiError(404, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    const created = await this.invite(playerId, { player_id: opponent.id, rules: rulesFromColumns(duel.difficulty, duel.roundDurationMs) });
    await this.serial(async (tx) => {
      await this.notify(tx, opponent.id, 'DUEL_REMATCH_INVITED', created.id, {
        duel_id: created.id, from_player_id: playerId, previous_duel_id: id,
      });
    });
    return created;
  }

  async list(playerId: string, filter?: string) {
    this.config.require('FEATURE_DUELS');
    await this.expireStaleFor(playerId);
    let where: Prisma.DuelWhereInput = {
      OR: [{ creatorId: playerId }, { inviteeId: playerId }],
    };
    if (filter === 'incoming') {
      where = { inviteeId: playerId, state: 'INVITED', expiresAt: { gt: new Date() } };
    } else if (filter === 'outgoing') {
      where = { creatorId: playerId, state: 'INVITED', expiresAt: { gt: new Date() } };
    } else if (filter === 'history') {
      where = {
        OR: [{ creatorId: playerId }, { inviteeId: playerId }],
        state: { in: ['COMPLETED', 'FORFEITED', 'EXPIRED', 'CANCELLED', 'DECLINED'] },
      };
    } else if (filter === 'active') {
      where = {
        OR: [{ creatorId: playerId }, { inviteeId: playerId }],
        state: { in: ['INVITED', 'ACCEPTED', 'IN_PROGRESS', 'WAITING_FOR_OPPONENT'] },
      };
    }
    const rows = await this.db.duel.findMany({
      where, take: 50, orderBy: { createdAt: 'desc' },
    });
    return { items: await Promise.all(rows.map((row) => this.visible(playerId, row))) };
  }

  async summary(playerId: string) {
    this.config.require('FEATURE_DUELS');
    await this.expireStaleFor(playerId);
    const [incoming, active, waiting] = await Promise.all([
      this.db.duel.count({
        where: { inviteeId: playerId, state: 'INVITED', expiresAt: { gt: new Date() } },
      }),
      this.db.duel.count({
        where: {
          OR: [{ creatorId: playerId }, { inviteeId: playerId }],
          state: { in: ['ACCEPTED', 'IN_PROGRESS', 'WAITING_FOR_OPPONENT'] },
        },
      }),
      this.db.duel.count({
        where: {
          OR: [{ creatorId: playerId }, { inviteeId: playerId }],
          state: 'WAITING_FOR_OPPONENT',
        },
      }),
    ]);
    return {
      pending_invitations: incoming,
      active_duels: active,
      waiting_for_opponent: waiting,
      limits: DUEL_LIMITS,
      rewards: this.duelRewards(),
    };
  }

  async stats(playerId: string) {
    this.config.require('FEATURE_DUELS');
    const stats = await this.db.playerDuelStats.findUnique({ where: { playerId } });
    const completed = stats?.completed ?? 0;
    const wins = stats?.wins ?? 0;
    return {
      total_completed: completed,
      wins,
      losses: stats?.losses ?? 0,
      draws: stats?.draws ?? 0,
      forfeit_wins: stats?.forfeitWins ?? 0,
      forfeit_losses: stats?.forfeitLosses ?? 0,
      win_rate: completed > 0 ? Math.round((wins / completed) * 1000) / 1000 : 0,
      current_win_streak: stats?.currentStreak ?? 0,
      best_win_streak: stats?.bestStreak ?? 0,
      best_duel_score: stats?.bestScore ?? 0,
    };
  }

  async headToHead(playerId: string, otherId: string) {
    this.config.require('FEATURE_DUELS');
    const canonical = pair(playerId, safeId(otherId));
    const row = await this.db.duelHeadToHead.findUnique({
      where: { lowId_highId: canonical },
    });
    if (!row) {
      return {
        matches: 0, wins: 0, losses: 0, draws: 0, last_outcome: null,
      };
    }
    const wins = playerId === canonical.lowId ? row.winsLow : row.winsHigh;
    const losses = playerId === canonical.lowId ? row.winsHigh : row.winsLow;
    return {
      matches: row.matches, wins, losses, draws: row.draws,
      last_outcome: row.lastOutcome, last_duel_id: row.lastDuelId,
    };
  }

  async duel(playerId: string, id: string) {
    this.config.require('FEATURE_DUELS');
    const duel = await this.expireOne(this.db, await this.findDuel(this.db, playerId, id));
    return this.visible(playerId, duel);
  }

  async recordAcceptedRun(
    db: Prisma.TransactionClient,
    playerId: string,
    duelId: string,
    runId: string,
    score: number,
    stats: MatchStats,
  ) {
    await db.duelParticipant.upsert({
      where: { duelId_playerId: { duelId, playerId } },
      create: {
        duelId, playerId, runId, score, verifiedScore: score, status: 'COMPLETED',
        correctCount: stats.correct, timeoutCount: stats.timeouts,
        reactionMs: stats.average_reaction_ms, completedAt: new Date(),
      },
      update: {
        runId, score, verifiedScore: score, status: 'COMPLETED',
        correctCount: stats.correct, timeoutCount: stats.timeouts,
        reactionMs: stats.average_reaction_ms, completedAt: new Date(),
      },
    });
    const duel = await db.duel.findUniqueOrThrow({ where: { id: duelId } });
    const otherId = duel.creatorId === playerId ? duel.inviteeId : duel.creatorId;
    const other = await db.duelParticipant.findUnique({
      where: { duelId_playerId: { duelId, playerId: otherId } },
    });
    if (!other || other.status !== 'COMPLETED') {
      await db.duel.updateMany({
        where: { id: duelId, state: { in: ['ACCEPTED', 'IN_PROGRESS'] } },
        data: { state: 'WAITING_FOR_OPPONENT' },
      });
      await this.notify(db, otherId, 'DUEL_OPPONENT_COMPLETED', `${duelId}:${playerId}`, {
        duel_id: duelId, from_player_id: playerId,
      });
    }
  }

  async resolveIfReady(duelId: string) {
    return this.serial(async (tx) => {
      const duel = await tx.duel.findUnique({ where: { id: duelId }, include: { participants: true, result: true } });
      if (!duel) return null;
      if (duel.result && duel.result.outcome !== 'PENDING') return duel.result;
      const creator = duel.participants.find((p) => p.playerId === duel.creatorId);
      const invitee = duel.participants.find((p) => p.playerId === duel.inviteeId);
      if (creator?.status !== 'COMPLETED' || invitee?.status !== 'COMPLETED'
        || creator.verifiedScore == null || invitee.verifiedScore == null) {
        return null;
      }
      const cmp = compareResults(
        {
          score: creator.verifiedScore, correct: creator.correctCount ?? 0,
          timeouts: creator.timeoutCount ?? 0, reaction: creator.reactionMs,
        },
        {
          score: invitee.verifiedScore, correct: invitee.correctCount ?? 0,
          timeouts: invitee.timeoutCount ?? 0, reaction: invitee.reactionMs,
        },
      );
      const winnerId = cmp === 0 ? null : cmp > 0 ? duel.creatorId : duel.inviteeId;
      const outcome = cmp === 0 ? 'DRAW' : 'WIN';
      const existing = await tx.duelResult.findUnique({ where: { duelId } });
      if (existing && existing.outcome !== 'PENDING') {
        return existing;
      }
      const result = await tx.duelResult.create({
        data: {
          duelId, winnerId, outcome, resolutionKind: 'SCORE',
          creatorScore: creator.verifiedScore, inviteeScore: invitee.verifiedScore,
          payload: {
            creator: {
              score: creator.verifiedScore, correct: creator.correctCount,
              timeouts: creator.timeoutCount, reaction_ms: creator.reactionMs,
            },
            invitee: {
              score: invitee.verifiedScore, correct: invitee.correctCount,
              timeouts: invitee.timeoutCount, reaction_ms: invitee.reactionMs,
            },
          },
        },
      });
      await tx.duel.updateMany({
        where: { id: duelId, state: { in: ['IN_PROGRESS', 'WAITING_FOR_OPPONENT', 'ACCEPTED'] } },
        data: { state: 'COMPLETED' },
      });
      await this.applyCompletionSideEffects(tx, duel, result.winnerId, 'SCORE', outcome,
        creator.verifiedScore, invitee.verifiedScore);
      return result;
    });
  }

  private async applyCompletionSideEffects(
    tx: Prisma.TransactionClient,
    duel: Duel,
    winnerId: string | null,
    resolutionKind: string,
    outcome: string,
    creatorScore: number | null,
    inviteeScore: number | null,
  ) {
    const payRewards = resolutionKind === 'SCORE' && (outcome === 'WIN' || outcome === 'DRAW');
    for (const playerId of [duel.creatorId, duel.inviteeId]) {
      const score = playerId === duel.creatorId ? creatorScore : inviteeScore;
      const won = winnerId === playerId;
      const drew = winnerId == null && outcome === 'DRAW';
      const forfeitWin = outcome === 'FORFEIT_WIN' && won;
      const forfeitLoss = outcome === 'FORFEIT_WIN' && !won;
      await this.bumpStats(tx, playerId, {
        completed: payRewards || forfeitWin || forfeitLoss,
        win: payRewards && won,
        loss: payRewards && !won && !drew,
        draw: drew,
        forfeitWin,
        forfeitLoss,
        score: score ?? 0,
      });
      await this.notify(tx, playerId, 'DUEL_COMPLETED', duel.id, {
        duel_id: duel.id, outcome, winner_id: winnerId,
      });
      if (payRewards) {
        await this.grantRewards(tx, playerId, duel.id, won, drew);
      }
    }
    const canonical = pair(duel.creatorId, duel.inviteeId);
    const existing = await tx.duelHeadToHead.findUnique({ where: { lowId_highId: canonical } });
    const winsLowInc = winnerId === canonical.lowId ? 1 : 0;
    const winsHighInc = winnerId === canonical.highId ? 1 : 0;
    const drawInc = winnerId == null && outcome === 'DRAW' ? 1 : 0;
    if (payRewards || outcome === 'FORFEIT_WIN') {
      await tx.duelHeadToHead.upsert({
        where: { lowId_highId: canonical },
        create: {
          ...canonical, matches: 1, winsLow: winsLowInc, winsHigh: winsHighInc, draws: drawInc,
          lastOutcome: outcome, lastDuelId: duel.id,
        },
        update: {
          matches: { increment: 1 },
          winsLow: { increment: winsLowInc },
          winsHigh: { increment: winsHighInc },
          draws: { increment: drawInc },
          lastOutcome: outcome,
          lastDuelId: duel.id,
        },
      });
    }
    void existing;
  }

  private async bumpStats(tx: Prisma.TransactionClient, playerId: string, delta: {
    completed: boolean; win: boolean; loss: boolean; draw: boolean;
    forfeitWin: boolean; forfeitLoss: boolean; score: number;
  }) {
    if (!delta.completed && !delta.forfeitWin && !delta.forfeitLoss) return;
    const current = await tx.playerDuelStats.findUnique({ where: { playerId } });
    let streak = current?.currentStreak ?? 0;
    if (delta.win || delta.forfeitWin) streak += 1;
    else if (delta.loss || delta.forfeitLoss || delta.draw) streak = 0;
    const update: Prisma.PlayerDuelStatsUpdateInput = {
      currentStreak: streak,
      bestStreak: Math.max(current?.bestStreak ?? 0, streak),
    };
    if (delta.completed) update.completed = { increment: 1 };
    if (delta.win) update.wins = { increment: 1 };
    if (delta.loss) update.losses = { increment: 1 };
    if (delta.draw) update.draws = { increment: 1 };
    if (delta.forfeitWin) update.forfeitWins = { increment: 1 };
    if (delta.forfeitLoss) update.forfeitLosses = { increment: 1 };
    if (delta.score > (current?.bestScore ?? 0)) update.bestScore = delta.score;
    await tx.playerDuelStats.upsert({
      where: { playerId },
      create: {
        playerId,
        completed: delta.completed ? 1 : 0,
        wins: delta.win ? 1 : 0,
        losses: delta.loss ? 1 : 0,
        draws: delta.draw ? 1 : 0,
        forfeitWins: delta.forfeitWin ? 1 : 0,
        forfeitLosses: delta.forfeitLoss ? 1 : 0,
        bestScore: delta.score,
        currentStreak: streak,
        bestStreak: streak,
      },
      update,
    });
  }

  private async grantRewards(
    tx: Prisma.TransactionClient, playerId: string, duelId: string, won: boolean, drew: boolean,
  ) {
    const day = new Date().toISOString().slice(0, 10);
    const dayKey = `duel:day:${day}`;
    const dayCount = await tx.currencyTransaction.count({
      where: { playerId, id: { startsWith: `${dayKey}:` } },
    });
    // Each rewarded duel writes completion + optional bonus under day-prefixed ids.
    const rewardedToday = await tx.currencyTransaction.count({
      where: {
        playerId,
        sourceType: 'duel_completion',
        createdAt: { gte: new Date(`${day}T00:00:00.000Z`) },
      },
    });
    const rewards = this.duelRewards();
    if (rewardedToday >= rewards.dailyRewardedDuels) return;
    void dayCount;

    await tx.currencyWallet.upsert({ where: { playerId }, create: { playerId, balance: 0 }, update: {} });
    await tx.$queryRaw`SELECT "playerId" FROM "CurrencyWallet" WHERE "playerId" = ${playerId}::uuid FOR UPDATE`;

    const completionId = `duel:${duelId}:completion`;
    if (!(await tx.currencyTransaction.findUnique({ where: { playerId_id: { playerId, id: completionId } } }))) {
      await tx.currencyTransaction.create({
        data: {
          playerId, id: completionId, transactionType: 'EARN', amount: rewards.completionSc,
          sourceType: 'duel_completion', sourceId: duelId, synchronizationStatus: 'SERVER_CONFIRMED',
        },
      });
      await tx.currencyWallet.update({
        where: { playerId },
        data: { balance: { increment: rewards.completionSc }, revision: { increment: 1 } },
      });
    }
    if (won) {
      const winId = `duel:${duelId}:victory`;
      if (!(await tx.currencyTransaction.findUnique({ where: { playerId_id: { playerId, id: winId } } }))) {
        await tx.currencyTransaction.create({
          data: {
            playerId, id: winId, transactionType: 'EARN', amount: rewards.victoryBonusSc,
            sourceType: 'duel_victory', sourceId: duelId, synchronizationStatus: 'SERVER_CONFIRMED',
          },
        });
        await tx.currencyWallet.update({
          where: { playerId },
          data: { balance: { increment: rewards.victoryBonusSc }, revision: { increment: 1 } },
        });
      }
    } else if (drew) {
      const drawId = `duel:${duelId}:draw`;
      if (!(await tx.currencyTransaction.findUnique({ where: { playerId_id: { playerId, id: drawId } } }))) {
        await tx.currencyTransaction.create({
          data: {
            playerId, id: drawId, transactionType: 'EARN', amount: rewards.drawBonusSc,
            sourceType: 'duel_draw', sourceId: duelId, synchronizationStatus: 'SERVER_CONFIRMED',
          },
        });
        await tx.currencyWallet.update({
          where: { playerId },
          data: { balance: { increment: rewards.drawBonusSc }, revision: { increment: 1 } },
        });
      }
    }
  }

  private async expireStaleFor(playerId: string) {
    const now = new Date();
    const rows = await this.db.duel.findMany({
      where: {
        OR: [{ creatorId: playerId }, { inviteeId: playerId }],
        state: { in: ['INVITED', 'ACCEPTED', 'IN_PROGRESS', 'WAITING_FOR_OPPONENT'] },
      },
      take: 50,
    });
    const soon = new Date(now.getTime() + 2 * 3600_000);
    for (const row of rows) {
      if (row.state === 'INVITED' && row.expiresAt > now && row.expiresAt <= soon) {
        const other = row.creatorId === playerId ? row.inviteeId : row.creatorId;
        await this.notify(this.db, other, 'DUEL_EXPIRING', `duel_expiring:${row.id}`, {
          duel_id: row.id,
        }).catch(() => undefined);
        await this.notify(this.db, playerId, 'DUEL_EXPIRING', `duel_expiring:${row.id}`, {
          duel_id: row.id,
        }).catch(() => undefined);
      }
      await this.expireOne(this.db, row, now);
    }
  }

  private async expireOne(db: Prisma.TransactionClient | PrismaService, duel: Duel, now = new Date()): Promise<Duel> {
    if (duel.state === 'INVITED' && duel.expiresAt <= now) {
      await db.duel.updateMany({ where: { id: duel.id, state: 'INVITED' }, data: { state: 'EXPIRED' } });
      return { ...duel, state: 'EXPIRED' };
    }
    const playDeadline = duel.playExpiresAt;
    if (playDeadline && playDeadline <= now
      && ['ACCEPTED', 'IN_PROGRESS', 'WAITING_FOR_OPPONENT'].includes(duel.state)) {
      await this.serial(async (tx) => this.resolveExpiration(tx, duel.id));
      const fresh = await this.db.duel.findUniqueOrThrow({ where: { id: duel.id } });
      return fresh;
    }
    return duel;
  }

  private async resolveExpiration(tx: Prisma.TransactionClient, duelId: string) {
    const duel = await tx.duel.findUnique({
      where: { id: duelId }, include: { participants: true, result: true },
    });
    if (!duel || duel.result) return;
    if (!['ACCEPTED', 'IN_PROGRESS', 'WAITING_FOR_OPPONENT'].includes(duel.state)) return;
    const creator = duel.participants.find((p) => p.playerId === duel.creatorId);
    const invitee = duel.participants.find((p) => p.playerId === duel.inviteeId);
    const creatorDone = creator?.status === 'COMPLETED';
    const inviteeDone = invitee?.status === 'COMPLETED';
    if (creatorDone && inviteeDone) {
      // Both finished after deadline — score resolve path handles it.
      return;
    }
    if (!creatorDone && !inviteeDone) {
      await tx.duelResult.create({
        data: {
          duelId, winnerId: null, outcome: 'NO_CONTEST', resolutionKind: 'EXPIRED',
          payload: { reason: 'both_timeout' },
        },
      });
      await tx.duel.update({ where: { id: duelId }, data: { state: 'EXPIRED' } });
      return;
    }
    const winnerId = creatorDone ? duel.creatorId : duel.inviteeId;
    const loserId = creatorDone ? duel.inviteeId : duel.creatorId;
    await tx.duelParticipant.upsert({
      where: { duelId_playerId: { duelId, playerId: loserId } },
      create: { duelId, playerId: loserId, status: 'FORFEITED' },
      update: { status: 'FORFEITED' },
    });
    await tx.duelResult.create({
      data: {
        duelId, winnerId, outcome: 'FORFEIT_WIN', resolutionKind: 'FORFEIT',
        creatorScore: creator?.verifiedScore ?? null,
        inviteeScore: invitee?.verifiedScore ?? null,
        payload: { reason: 'play_timeout' },
      },
    });
    await tx.duel.update({ where: { id: duelId }, data: { state: 'FORFEITED' } });
    await this.applyCompletionSideEffects(tx, duel, winnerId, 'FORFEIT', 'FORFEIT_WIN',
      creator?.verifiedScore ?? null, invitee?.verifiedScore ?? null);
  }

  private async visible(playerId: string, duel: Duel) {
    const other = duel.creatorId === playerId ? duel.inviteeId : duel.creatorId;
    const player = await this.db.player.findUnique({ where: { id: other }, select: publicPlayer });
    const participants = await this.db.duelParticipant.findMany({ where: { duelId: duel.id } });
    const own = participants.find((p) => p.playerId === playerId);
    const opp = participants.find((p) => p.playerId === other);
    const result = await this.db.duelResult.findUnique({ where: { duelId: duel.id } });
    const ownDone = own?.status === 'COMPLETED';
    const oppDone = opp?.status === 'COMPLETED';
    const revealOpponent = Boolean(result) || (ownDone && oppDone);
    let state = duel.state;
    if (!result && ownDone && !oppDone) state = 'WAITING_FOR_OPPONENT';
    if (result) state = duel.state === 'FORFEITED' ? 'FORFEITED' : 'COMPLETED';

    const rewards = result && result.resolutionKind === 'SCORE'
      ? await this.rewardSummary(playerId, duel.id, result.winnerId, result.outcome)
      : null;

    return {
      id: duel.id,
      state,
      duration_ms: duel.durationMs,
      durationMs: duel.durationMs,
      ruleset_version: duel.rulesetVersion,
      catalog_version: duel.catalogVersion,
      rounds: DUEL_LIMITS.rounds,
      // Shown on the invitation before accepting; null for duels created before match setup.
      rules: rulesFromColumns(duel.difficulty, duel.roundDurationMs),
      expires_at: duel.expiresAt,
      expiresAt: duel.expiresAt,
      play_expires_at: duel.playExpiresAt,
      opponent: player ? this.present(player) : null,
      incoming: duel.inviteeId === playerId,
      own_score: ownDone ? own?.verifiedScore ?? own?.score : undefined,
      ownScore: ownDone ? own?.verifiedScore ?? own?.score : undefined,
      opponent_score: revealOpponent ? (opp?.verifiedScore ?? opp?.score ?? undefined) : (oppDone ? null : undefined),
      opponentScore: revealOpponent ? (opp?.verifiedScore ?? opp?.score ?? undefined) : (ownDone && !oppDone ? undefined : (revealOpponent ? opp?.verifiedScore : undefined)),
      opponent_completed: oppDone,
      opponent_pending: ownDone && !oppDone && !result,
      own_stats: ownDone ? {
        correct: own?.correctCount, timeouts: own?.timeoutCount, reaction_ms: own?.reactionMs,
      } : null,
      opponent_stats: revealOpponent ? {
        correct: opp?.correctCount, timeouts: opp?.timeoutCount, reaction_ms: opp?.reactionMs,
      } : null,
      winner_id: result?.winnerId ?? null,
      outcome: result?.outcome ?? null,
      resolution_kind: result?.resolutionKind ?? null,
      rewards,
      can_start: ['ACCEPTED', 'IN_PROGRESS', 'WAITING_FOR_OPPONENT'].includes(duel.state)
        && !own?.runId && own?.status !== 'COMPLETED' && own?.status !== 'FORFEITED',
      can_rematch: Boolean(result),
    };
  }

  private async rewardSummary(playerId: string, duelId: string, winnerId: string | null, outcome: string | null) {
    const rows = await this.db.currencyTransaction.findMany({
      where: { playerId, id: { startsWith: `duel:${duelId}:` } },
    });
    const total = rows.reduce((sum, row) => sum + row.amount, 0);
    return {
      total_sc: total,
      completion_sc: rows.find((r) => r.id.endsWith(':completion'))?.amount ?? 0,
      bonus_sc: total - (rows.find((r) => r.id.endsWith(':completion'))?.amount ?? 0),
      won: winnerId === playerId,
      draw: outcome === 'DRAW',
    };
  }
}
