import { Injectable } from '@nestjs/common';
import { presentPlayer, PUBLIC_PLAYER_SELECT } from '../social/player-identity';
import { MatchSession, MatchTicket, Prisma } from '@prisma/client';
import { randomBytes } from 'node:crypto';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { GAME_CATEGORIES, type AiPolicy } from '../config/competition-policy';
import {
  catalogGames, matchGames, matchRound, matchRulesKey, rankedChallenge, rankedRoundOrder, rulesFromColumns, type MatchRules,
} from '../competitive-runs/catalog';
import { Config } from '../config/config';
import { compareResults, DuelsService, requestRules } from '../social/duels.service';
import {
  AI_DIFFICULTIES, AI_XP, AiDifficulty, BOT_PROFILES, adaptiveDifficulty, isDifficulty, simulateBot,
} from './ai-bots';

/** A client that stops polling for this long is treated as disconnected; its ticket expires. */
export const STALE_TICKET_MS = 20_000;
/** Only tickets polled this recently are offered as opponents (backgrounded apps are skipped). */
export const CANDIDATE_FRESH_MS = 8_000;
export const SEARCH_HARD_LIMIT_MS = 180_000;
export const KEEP_SEARCHING_MS = 60_000;
export const SESSION_TTL_MS = 30 * 60_000;
const PAIR_LOCK = 'os:mm:pair-lock';
const ACTIVE_SESSION = ['READY', 'IN_PROGRESS'];

/** Near skill first, then wider, then anyone once the AI offer is out. Values are RP distances. */
export function skillWindow(elapsedMs: number, timeoutMs: number): number {
  if (elapsedMs < 5_000) return 100;
  if (elapsedMs < timeoutMs) return 400;
  return 1_000_000;
}

function body(raw: unknown): Record<string, unknown> {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    throw new ApiError(400, 'INVALID_INPUT', 'The matchmaking request is invalid.');
  }
  return raw as Record<string, unknown>;
}

function idempotencyKey(value: unknown): string {
  if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{8,64}$/.test(value)) {
    throw new ApiError(400, 'INVALID_IDEMPOTENCY_KEY', 'The matchmaking request is invalid.');
  }
  return value;
}

function safeId(value: string): string {
  if (!/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(value)) {
    throw new ApiError(400, 'INVALID_RESOURCE_ID', 'The resource ID is invalid.');
  }
  return value;
}

function boundedInt(value: unknown, min: number, max: number, code: string): number {
  if (typeof value !== 'number' || !Number.isInteger(value) || value < min || value > max) {
    throw new ApiError(400, code, 'The battle result is invalid.');
  }
  return value;
}

class Lost extends Error {}

const keyRules = (key: string | null): MatchRules | null => {
  if (!key) return null;
  const [difficulty, duration] = key.split(':');
  return rulesFromColumns(difficulty ?? null, Number(duration) || null);
};
const sessionRules = (rules: MatchRules | null) =>
  rules ? { difficulty: rules.difficulty, roundDurationMs: rules.round_duration_ms } : {};

@Injectable()
export class MatchmakingService {
  constructor(
    private readonly db: PrismaService,
    private readonly config: Config,
    private readonly redis: RedisService,
    private readonly duels: DuelsService,
  ) {}

  private newPolicy(input: Record<string, unknown>): AiPolicy & { adaptive: boolean; offer: boolean; compatible: boolean } {
    const policy = this.config.aiPolicy ?? {version:0};
    const compatible = input.ai_policy_version === 1;
    if (compatible && policy.min_client_version) {
      const client = input.client_version;
      const numeric = (version:string) => version.split('.').reduce((n,v)=>n*1000+Number(v),0);
      if (typeof client !== 'string' || !/^\d{1,3}\.\d{1,3}\.\d{1,3}$/.test(client)
        || numeric(client) < numeric(policy.min_client_version)) {
        throw new ApiError(409,'AI_CLIENT_VERSION','A compatible AI Battle client is required.');
      }
    }
    return {
      version: policy.version,
      timeout_seconds: policy.timeout_seconds ?? this.config.matchmakingTimeoutSeconds,
      fallback_seconds: policy.fallback_seconds ?? this.config.matchmakingBotFallbackSeconds,
      rounds: compatible ? policy.rounds ?? this.config.aiBattleRoundCount : this.config.aiBattleRoundCount,
      adaptive: this.config.enabled('FEATURE_AI_ADAPTIVE_DIFFICULTY'),
      offer: this.config.enabled('FEATURE_AI_BATTLE'),
      compatible,
      ...(compatible && policy.default_difficulty ? {default_difficulty:policy.default_difficulty} : {}),
      ...(compatible && policy.presets ? {presets:policy.presets} : {}),
      ...(compatible && policy.categories ? {categories:policy.categories} : {}),
    };
  }

  private ticketPolicy(ticket: MatchTicket) {
    return ticket.policy as ReturnType<MatchmakingService['newPolicy']> | null ?? {
      version:0, timeout_seconds:this.config.matchmakingTimeoutSeconds,
      fallback_seconds:this.config.matchmakingBotFallbackSeconds, rounds:this.config.aiBattleRoundCount,
      adaptive:this.config.flags?.FEATURE_AI_ADAPTIVE_DIFFICULTY ?? this.config.enabled('FEATURE_AI_ADAPTIVE_DIFFICULTY'),
      offer:this.config.flags?.FEATURE_AI_BATTLE ?? this.config.enabled('FEATURE_AI_BATTLE'), compatible:false,
    };
  }

  /** Operator categories first, then the catalog the session was created with; undefined = the original ten. */
  private games(policy: (AiPolicy & { catalog?: number }) | null): readonly string[] | undefined {
    return policy?.categories?.flatMap(category => [...GAME_CATEGORIES[category]])
      ?? (policy?.catalog ? catalogGames(policy.catalog) : undefined);
  }

  private async serial<T>(work: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    for (let attempt = 0; ; attempt += 1) {
      try {
        return await this.db.$transaction(work, { isolationLevel: 'Serializable' });
      } catch (error) {
        if (!(error instanceof Prisma.PrismaClientKnownRequestError)
          || !['P2034', 'P2002'].includes(error.code) || attempt === 4) throw error;
      }
    }
  }

  // -------------------------------------------------------------------------------------------------
  // Queue
  // -------------------------------------------------------------------------------------------------

  async enqueue(playerId: string, raw: unknown) {
    this.config.require('FEATURE_QUICK_MATCH');
    const input = body(raw);
    const key = idempotencyKey(input.idempotency_key);
    const policy = this.newPolicy(input);
    const rules = requestRules(input.rules);
    const autoBot = input.auto_bot_fallback === true && this.config.enabled('FEATURE_AI_MATCHMAKING_FALLBACK');
    await this.redis.rate('matchmaking', playerId, 30);
    await this.expireStale(playerId);
    const ticket = await this.serial(async (tx) => {
      const replay = await tx.matchTicket.findUnique({ where: { playerId_idempotencyKey: { playerId, idempotencyKey: key } } });
      if (replay) return replay;
      const searching = await tx.matchTicket.findFirst({ where: { playerId, state: 'SEARCHING' } });
      if (searching) return searching;
      const session = await this.activeSession(tx, playerId);
      if (session) {
        throw new ApiError(409, 'MATCH_SESSION_ACTIVE', 'Finish or leave your current match first.');
      }
      const rating = await tx.rankedRating.findUnique({ where: { playerId } });
      return tx.matchTicket.create({
        data: { playerId, idempotencyKey: key, autoBotFallback: autoBot, policy: { ...policy } as Prisma.InputJsonObject,
          skill: rating?.ratingPoints ?? 1000, rulesKey: matchRulesKey(rules) },
      });
    });
    return this.view(await this.advance(ticket));
  }

  async poll(playerId: string, id: string) {
    // Staleness is judged before this poll refreshes it: a client back after 20 s finds EXPIRED.
    await this.expireStale(playerId);
    const ticket = await this.ownTicket(playerId, id);
    if (ticket.state !== 'SEARCHING') return this.view(ticket);
    const touched = await this.db.matchTicket.update({ where: { id: ticket.id }, data: { lastSeenAt: new Date() } });
    return this.view(await this.advance(touched));
  }

  async cancel(playerId: string, id: string) {
    const ticket = await this.ownTicket(playerId, id);
    await this.db.matchTicket.updateMany({ where: { id: ticket.id, state: 'SEARCHING' }, data: { state: 'CANCELLED' } });
    return this.view(await this.ownTicket(playerId, id));
  }

  async keepSearching(playerId: string, id: string) {
    const ticket = await this.ownTicket(playerId, id);
    const now = new Date();
    await this.db.matchTicket.updateMany({
      where: { id: ticket.id, state: 'SEARCHING' },
      data: { keepSearchingUntil: new Date(now.getTime() + KEEP_SEARCHING_MS), lastSeenAt: now },
    });
    return this.view(await this.ownTicket(playerId, id));
  }

  /** "Play against AI" on the searching screen: wins only if no real match landed first. */
  async acceptBot(playerId: string, id: string, raw: unknown = {}) {
    const input = raw && typeof raw === 'object' ? raw as Record<string, unknown> : {};
    const ticket = await this.ownTicket(playerId, id);
    if (!this.ticketPolicy(ticket).offer) throw new ApiError(404,'FEATURE_DISABLED','AI fallback is unavailable.');
    const requested = isDifficulty(input.difficulty) ? input.difficulty : null;
    return this.view(await this.fallbackToBot(ticket, requested));
  }

  /** Reconnect: whatever the player was doing when the app died or went to the background. */
  async active(playerId: string) {
    await this.expireStale(playerId);
    const ticket = await this.db.matchTicket.findFirst({ where: { playerId, state: 'SEARCHING' } });
    const session = await this.activeSession(this.db, playerId);
    return {
      ticket: ticket ? this.view(await this.advance(ticket)) : null,
      session: session ? await this.sessionView(playerId, session) : null,
    };
  }

  private async ownTicket(playerId: string, id: string): Promise<MatchTicket> {
    const ticket = await this.db.matchTicket.findFirst({ where: { id: safeId(id), playerId } });
    if (!ticket) throw new ApiError(404, 'MATCH_TICKET_NOT_FOUND', 'The matchmaking ticket was not found.');
    return ticket;
  }

  private async expireStale(playerId: string) {
    const now = Date.now();
    await this.db.matchTicket.updateMany({
      where: {
        playerId, state: 'SEARCHING',
        OR: [{ lastSeenAt: { lt: new Date(now - STALE_TICKET_MS) } }, { createdAt: { lt: new Date(now - SEARCH_HARD_LIMIT_MS) } }],
      },
      data: { state: 'EXPIRED' },
    });
    await this.db.matchSession.updateMany({
      where: { kind: 'BOT', playerAId: playerId, state: { in: ACTIVE_SESSION }, expiresAt: { lte: new Date(now) } },
      data: { state: 'EXPIRED' },
    });
  }

  /** One step of the search state machine; safe to run from any poll, any number of times. */
  async advance(ticket: MatchTicket, now = new Date()): Promise<MatchTicket> {
    if (ticket.state !== 'SEARCHING') return ticket;
    const elapsed = now.getTime() - ticket.createdAt.getTime();
    if (now.getTime() - ticket.lastSeenAt.getTime() > STALE_TICKET_MS || elapsed > SEARCH_HARD_LIMIT_MS) {
      await this.db.matchTicket.updateMany({ where: { id: ticket.id, state: 'SEARCHING' }, data: { state: 'EXPIRED' } });
      return this.db.matchTicket.findUniqueOrThrow({ where: { id: ticket.id } });
    }
    const paired = await this.tryPair(ticket, elapsed, now);
    if (paired) return paired;
    const keepSearching = ticket.keepSearchingUntil != null && ticket.keepSearchingUntil > now;
    const policy = this.ticketPolicy(ticket);
    if (elapsed >= (policy.fallback_seconds ?? 10) * 1000 && ticket.autoBotFallback && !keepSearching && policy.offer) {
      return this.fallbackToBot(ticket, null);
    }
    return ticket;
  }

  private async tryPair(ticket: MatchTicket, elapsed: number, now: Date): Promise<MatchTicket | null> {
    // Redis serialises pairing across API instances; Postgres conditional updates stay the real guard.
    const lease = randomBytes(12).toString('hex');
    let locked = false;
    try {
      locked = (await this.redis.client.set(PAIR_LOCK, lease, { NX: true, PX: 2_000 })) === 'OK';
      if (!locked) return null;
    } catch {
      locked = false;
    }
    try {
      return await this.serial(async (tx) => {
        const window = skillWindow(elapsed, (this.ticketPolicy(ticket).timeout_seconds ?? 15) * 1000);
        const candidates = await tx.matchTicket.findMany({
          where: {
            state: 'SEARCHING', id: { not: ticket.id }, playerId: { not: ticket.playerId },
            lastSeenAt: { gt: new Date(now.getTime() - CANDIDATE_FRESH_MS) },
            skill: { gte: ticket.skill - window, lte: ticket.skill + window },
            // Only players who chose the same match setup meet (legacy null pairs with null).
            rulesKey: ticket.rulesKey,
          },
          orderBy: { createdAt: 'asc' },
          take: 10,
        });
        for (const other of candidates) {
          const blocked = await tx.playerBlock.findFirst({
            where: { OR: [{ blockerId: ticket.playerId, blockedId: other.playerId }, { blockerId: other.playerId, blockedId: ticket.playerId }] },
          });
          if (blocked) continue;
          const moved = await tx.matchTicket.updateMany({
            where: { id: { in: [ticket.id, other.id] }, state: 'SEARCHING' }, data: { state: 'MATCH_FOUND' },
          });
          if (moved.count !== 2) throw new Lost();
          // Older ticket creates the duel so both players see the same creator / invitee roles.
          const rules = keyRules(ticket.rulesKey);
          const duel = await this.duels.createMatched(tx, other.playerId, ticket.playerId, SESSION_TTL_MS, rules);
          const session = await tx.matchSession.create({
            data: {
              kind: 'REAL', playerAId: other.playerId, playerBId: ticket.playerId, duelId: duel.id, seed: duel.seed,
              ...sessionRules(rules),
              rounds: this.config.aiBattleRoundCount, expiresAt: duel.playExpiresAt ?? duel.expiresAt,
            },
          });
          await tx.matchTicket.updateMany({ where: { id: { in: [ticket.id, other.id] } }, data: { sessionId: session.id } });
          return tx.matchTicket.findUniqueOrThrow({ where: { id: ticket.id } });
        }
        return null;
      });
    } catch (error) {
      if (error instanceof Lost) return this.db.matchTicket.findUniqueOrThrow({ where: { id: ticket.id } });
      throw error;
    } finally {
      if (locked) await this.redis.client.eval(
        "if redis.call('GET', KEYS[1]) == ARGV[1] then return redis.call('DEL', KEYS[1]) end return 0",
        {keys:[PAIR_LOCK],arguments:[lease]},
      ).catch(() => undefined);
    }
  }

  private async fallbackToBot(ticket: MatchTicket, requested: AiDifficulty | null): Promise<MatchTicket> {
    try {
      return await this.serial(async (tx) => {
        const moved = await tx.matchTicket.updateMany({
          where: { id: ticket.id, state: 'SEARCHING' }, data: { state: 'AI_FALLBACK' },
        });
        if (moved.count !== 1) throw new Lost();
        const session = await this.createBotSession(tx, ticket.playerId, requested, this.ticketPolicy(ticket), keyRules(ticket.rulesKey));
        return tx.matchTicket.update({ where: { id: ticket.id }, data: { sessionId: session.id } });
      });
    } catch (error) {
      // A real opponent (or a cancel) won the race: report that state, never a second match.
      if (error instanceof Lost) return this.db.matchTicket.findUniqueOrThrow({ where: { id: ticket.id } });
      throw error;
    }
  }

  // -------------------------------------------------------------------------------------------------
  // Sessions
  // -------------------------------------------------------------------------------------------------

  /** Direct AI Battle from the difficulty screen while online (offline battles never reach the server). */
  async createAiSession(playerId: string, raw: unknown) {
    this.config.require('FEATURE_AI_BATTLE');
    const input = body(raw);
    const key = idempotencyKey(input.idempotency_key);
    const requested = isDifficulty(input.difficulty) ? input.difficulty : null;
    const rules = requestRules(input.rules);
    await this.redis.rate('ai-battle', playerId, 30);
    await this.expireStale(playerId);
    const session = await this.serial(async (tx) => {
      // The ticket row doubles as the idempotency record for direct AI sessions.
      const replay = await tx.matchTicket.findUnique({ where: { playerId_idempotencyKey: { playerId, idempotencyKey: key } } });
      if (replay?.sessionId) return tx.matchSession.findUniqueOrThrow({ where: { id: replay.sessionId } });
      if (await tx.matchTicket.findFirst({ where: { playerId, state: 'SEARCHING' } })) {
        throw new ApiError(409, 'MATCH_SEARCH_ACTIVE', 'Cancel the current search first.');
      }
      if (await this.activeSession(tx, playerId)) {
        throw new ApiError(409, 'MATCH_SESSION_ACTIVE', 'Finish or leave your current match first.');
      }
      const created = await this.createBotSession(tx, playerId, requested, this.newPolicy(input), rules);
      await tx.matchTicket.create({
        data: { playerId, idempotencyKey: key, state: 'AI_FALLBACK', skill: 0, sessionId: created.id },
      });
      return created;
    });
    return this.sessionView(playerId, session);
  }

  private async createBotSession(tx: Prisma.TransactionClient, playerId: string, requested: AiDifficulty | null,
    policy: ReturnType<MatchmakingService['newPolicy']>, rules: MatchRules | null = null) {
    let difficulty: AiDifficulty = requested ?? policy.default_difficulty ?? 'normal';
    if (!requested && policy.adaptive) {
      difficulty = await this.adaptiveFor(tx, playerId);
    }
    return tx.matchSession.create({
      data: {
        kind: 'BOT', playerAId: playerId, botDifficulty: difficulty, seed: randomBytes(16).toString('hex'),
        // Match setup fixes 10 rounds; the AI policy round count applies only to legacy sessions.
        rounds: rules ? rules.rounds : policy.rounds, ...sessionRules(rules),
        // Fixed here so play and grading use the same games. Clients without match setup predate the full catalog.
        policy: { ...policy, catalog: rules ? this.config.gameCatalog() : undefined } as Prisma.InputJsonObject, expiresAt: new Date(Date.now() + SESSION_TTL_MS),
      },
    });
  }

  private async adaptiveFor(tx: Prisma.TransactionClient, playerId: string): Promise<AiDifficulty> {
    const [rating, recent] = await Promise.all([
      tx.rankedRating.findUnique({ where: { playerId } }),
      tx.matchSession.findMany({
        where: { kind: 'BOT', playerAId: playerId, state: 'COMPLETED' }, orderBy: { completedAt: 'desc' }, take: 10,
      }),
    ]);
    const results = recent.map((row) => (row.result as { outcome?: string } | null)?.outcome ?? '').reverse();
    const mine = recent.map((row) => (row.result as { player?: { correct?: number; average_reaction_ms?: number } } | null)?.player);
    const reactions = mine.map((p) => p?.average_reaction_ms).filter((v): v is number => typeof v === 'number');
    const corrects = mine.flatMap((p,index) => typeof p?.correct === 'number' ? [p.correct / recent[index]!.rounds] : []);
    return adaptiveDifficulty({
      rating_points: rating?.ratingPoints ?? null,
      average_reaction_ms: reactions.length ? reactions.reduce((a, b) => a + b, 0) / reactions.length : null,
      success_rate: corrects.length ? corrects.reduce((a, b) => a + b, 0) / corrects.length : null,
      recent_results: results,
    });
  }

  /** Unfinished session that blocks a new search: a bot match, or a real match this player has not played yet. */
  private async activeSession(db: Prisma.TransactionClient | PrismaService, playerId: string): Promise<MatchSession | null> {
    const rows = await db.matchSession.findMany({
      where: { OR: [{ playerAId: playerId }, { playerBId: playerId }], state: { in: ACTIVE_SESSION }, expiresAt: { gt: new Date() } },
      orderBy: { createdAt: 'desc' },
      take: 5,
    });
    for (const row of rows) {
      if (row.kind === 'BOT') return row;
      const [mine, duel] = await Promise.all([
        db.duelParticipant.findUnique({ where: { duelId_playerId: { duelId: row.duelId!, playerId } } }),
        db.duel.findUnique({ where: { id: row.duelId! } }),
      ]);
      if (duel && ['ACCEPTED', 'IN_PROGRESS', 'WAITING_FOR_OPPONENT'].includes(duel.state)
          && !['COMPLETED', 'FORFEITED'].includes(mine?.status ?? '')) return row;
    }
    return null;
  }

  async session(playerId: string, id: string) {
    return this.sessionView(playerId, await this.ownSession(playerId, id));
  }

  private async ownSession(playerId: string, id: string): Promise<MatchSession> {
    const row = await this.db.matchSession.findFirst({
      where: { id: safeId(id), OR: [{ playerAId: playerId }, { playerBId: playerId }] },
    });
    if (!row) throw new ApiError(404, 'MATCH_SESSION_NOT_FOUND', 'The match was not found.');
    return row;
  }

  async start(playerId: string, id: string) {
    const session = await this.ownSession(playerId, id);
    if (session.kind === 'REAL') {
      // Verified duel run (server ticket, replay, tie rules) — identical to a friend duel.
      const run = await this.duels.start(playerId, session.duelId!);
      await this.db.matchSession.updateMany({ where: { id, state: 'READY' }, data: { state: 'IN_PROGRESS' } });
      return { session: await this.session(playerId, id), run };
    }
    if (session.expiresAt <= new Date() || !ACTIVE_SESSION.includes(session.state)) {
      throw new ApiError(409, 'MATCH_SESSION_CLOSED', 'This match is no longer available.');
    }
    await this.db.matchSession.updateMany({ where: { id, state: 'READY' }, data: { state: 'IN_PROGRESS' } });
    return { session: await this.session(playerId, id), run: null };
  }

  /** Player leaves before finishing: the bot match is cancelled and counts nothing. */
  async leave(playerId: string, id: string) {
    const session = await this.ownSession(playerId, id);
    if (session.kind !== 'BOT') throw new ApiError(409, 'MATCH_SESSION_REAL', 'Real matches follow the duel forfeit rules.');
    await this.db.matchSession.updateMany({ where: { id, state: { in: ACTIVE_SESSION } }, data: { state: 'CANCELLED' } });
    return this.session(playerId, id);
  }

  /**
   * Bot match result. Idempotent per session: a replayed request returns the stored result and grants
   * nothing again. Writes only PlayerAiStats — never RP, seasons, duel stats or leaderboards.
   */
  async completeBot(playerId: string, id: string, raw: unknown) {
    const input = body(raw);
    const owned = await this.ownSession(playerId,id);
    const rounds = owned.rounds;
    const correct = boundedInt(input.correct, 0, rounds, 'INVALID_RESULT');
    const incorrect = boundedInt(input.incorrect, 0, rounds, 'INVALID_RESULT');
    const timeouts = boundedInt(input.timeouts, 0, rounds, 'INVALID_RESULT');
    const score = boundedInt(input.score, 0, rounds, 'INVALID_RESULT');
    const reaction = input.average_reaction_ms == null ? null : boundedInt(input.average_reaction_ms, 0, 5000, 'INVALID_RESULT');
    if (correct + incorrect + timeouts !== rounds || score !== correct) {
      throw new ApiError(400, 'INVALID_RESULT', 'The battle result is invalid.');
    }
    const result = await this.serial(async (tx) => {
      const session = await tx.matchSession.findFirst({ where: { id: safeId(id), playerAId: playerId, kind: 'BOT' } });
      if (!session) throw new ApiError(404, 'MATCH_SESSION_NOT_FOUND', 'The match was not found.');
      if (session.state === 'COMPLETED') return { ...(session.result as object), replayed: true };
      if (!ACTIVE_SESSION.includes(session.state) || session.expiresAt <= new Date()) {
        throw new ApiError(409, 'MATCH_SESSION_CLOSED', 'This match is no longer available.');
      }
      const difficulty = session.botDifficulty as AiDifficulty;
      const policy = session.policy as (AiPolicy & { catalog?: number }) | null;
      const rules = rulesFromColumns(session.difficulty, session.roundDurationMs, policy?.catalog);
      const bot = rules
        ? simulateBot(session.seed, difficulty, session.rounds, policy?.presets?.[difficulty], matchGames(rules, this.games(policy)), rules.round_duration_ms)
        : simulateBot(session.seed, difficulty, session.rounds, policy?.presets?.[difficulty], this.games(policy));
      const cmp = compareResults(
        { score, correct, timeouts, reaction },
        { score: bot.score, correct: bot.correct, timeouts: bot.timeouts, reaction: bot.average_reaction_ms },
      );
      const outcome = cmp > 0 ? 'WIN' : cmp < 0 ? 'LOSS' : 'DRAW';
      const day = new Date().toISOString().slice(0, 10);
      await tx.playerAiStats.upsert({ where: { playerId }, create: { playerId }, update: {} });
      await tx.$queryRaw`SELECT "playerId" FROM "PlayerAiStats" WHERE "playerId" = ${playerId}::uuid FOR UPDATE`;
      const stats = await tx.playerAiStats.findUniqueOrThrow({ where: { playerId } });
      const usedToday = stats.xpDay === day ? stats.xpToday : 0;
      const xp = Math.max(0, Math.min(AI_XP[outcome], AI_XP.dailyCap - usedToday));
      const tier = AI_DIFFICULTIES.indexOf(difficulty);
      await tx.playerAiStats.update({
        where: { playerId },
        data: {
          played: { increment: 1 },
          wins: { increment: outcome === 'WIN' ? 1 : 0 },
          losses: { increment: outcome === 'LOSS' ? 1 : 0 },
          draws: { increment: outcome === 'DRAW' ? 1 : 0 },
          highestDefeated: outcome === 'WIN' ? Math.max(stats.highestDefeated, tier) : stats.highestDefeated,
          xpDay: day, xpToday: usedToday + xp,
        },
      });
      const stored = {
        session_id: session.id, outcome, xp_awarded: xp, difficulty, bot_id: BOT_PROFILES[difficulty].bot_id,
        player: { score, correct, incorrect, timeouts, average_reaction_ms: reaction },
        bot: { score: bot.score, correct: bot.correct, incorrect: bot.incorrect, timeouts: bot.timeouts, average_reaction_ms: bot.average_reaction_ms },
        affects_ranked: false,
      };
      await tx.matchSession.update({
        where: { id: session.id }, data: { state: 'COMPLETED', completedAt: new Date(), result: stored },
      });
      return { ...stored, replayed: false };
    });
    return result;
  }

  async aiStats(playerId: string) {
    const stats = await this.db.playerAiStats.findUnique({ where: { playerId } });
    const played = stats?.played ?? 0;
    const wins = stats?.wins ?? 0;
    return {
      played, wins, losses: stats?.losses ?? 0, draws: stats?.draws ?? 0,
      win_rate: played ? Math.round((wins / played) * 1000) / 10 : 0,
      highest_defeated: stats && stats.highestDefeated >= 0 ? AI_DIFFICULTIES[stats.highestDefeated] : null,
    };
  }

  // -------------------------------------------------------------------------------------------------
  // Views
  // -------------------------------------------------------------------------------------------------

  view(ticket: MatchTicket, now = new Date()) {
    const policy = this.ticketPolicy(ticket);
    const elapsed = Math.max(0, now.getTime() - ticket.createdAt.getTime());
    const keepSearching = ticket.keepSearchingUntil != null && ticket.keepSearchingUntil > now;
    return {
      id: ticket.id,
      state: ticket.state,
      elapsed_ms: elapsed,
      session_id: ticket.sessionId,
      auto_bot_fallback: ticket.autoBotFallback,
      fallback_offered: ticket.state === 'SEARCHING' && elapsed >= (policy.timeout_seconds ?? 15) * 1000 && !keepSearching && policy.offer,
      timeout_seconds: policy.timeout_seconds,
      bot_fallback_seconds: policy.fallback_seconds,
    };
  }

  private async sessionView(playerId: string, session: MatchSession) {
    let state = session.state;
    let opponent: Record<string, unknown>;
    if (session.kind === 'REAL') {
      const duel = await this.db.duel.findUnique({ where: { id: session.duelId! } });
      if (duel && ['COMPLETED', 'FORFEITED'].includes(duel.state)) state = 'COMPLETED';
      else if (duel && ['EXPIRED', 'CANCELLED', 'DECLINED'].includes(duel.state)) state = 'EXPIRED';
      if (state !== session.state) {
        await this.db.matchSession.updateMany({ where: { id: session.id, state: { in: ACTIVE_SESSION } }, data: { state } });
      }
      const otherId = session.playerAId === playerId ? session.playerBId! : session.playerAId;
      const other = await this.db.player.findUnique({ where: { id: otherId }, select: PUBLIC_PLAYER_SELECT });
      // OS-44: same public identity as friends/duels (resolved name, never null for a live account).
      opponent = other
        ? { kind: 'PLAYER', ...presentPlayer(other) }
        : { kind: 'PLAYER', id: otherId, player_id: otherId, display_name: null, avatar_id: 'avatar_default', is_bot: false };
    } else {
      const profile = BOT_PROFILES[session.botDifficulty as AiDifficulty];
      opponent = {
        kind: 'BOT', bot_id: profile.bot_id, display_name: profile.name, difficulty: profile.difficulty,
        color: profile.color, is_bot: true,
      };
    }
    const policy = session.policy as (ReturnType<MatchmakingService['newPolicy']> & { catalog?: number }) | null;
    const games = this.games(policy);
    const rules = rulesFromColumns(session.difficulty, session.roundDurationMs, policy?.catalog);
    return {
      id: session.id, kind: session.kind, state, rounds: session.rounds, rules,
      ...(session.kind === 'BOT' && policy?.compatible ? { ai_policy_version: 1, publication_version: policy.version,
        round_order: rankedRoundOrder(session.seed, games),
        round_manifest: Array.from({length:session.rounds}, (_,index)=>rankedChallenge(session.seed,index+1,games)),
        bot_preset: policy.presets?.[session.botDifficulty as AiDifficulty] ?? null } : {}),
      // Match setup wins over the legacy AI manifest: same pool and round time the server grades with.
      ...(session.kind === 'BOT' && rules ? {
        round_order: rankedRoundOrder(session.seed, matchGames(rules, games)),
        round_manifest: Array.from({length:session.rounds}, (_,index)=>matchRound(session.seed,index+1,rules,games)),
      } : {}),
      seed: session.kind === 'BOT' ? session.seed : undefined,
      duel_id: session.duelId, expires_at: session.expiresAt, opponent,
      result: session.result ?? null, affects_ranked: false,
    };
  }
}
