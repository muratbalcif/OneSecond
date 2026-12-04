import { Injectable } from '@nestjs/common';
import { Duel, Prisma } from '@prisma/client';
import { randomBytes, randomUUID } from 'node:crypto';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { ApiError } from '../common/http';
import { CompetitionService } from '../competitive-runs/competition.service';

const publicPlayer = {
  id: true, publicCode: true, profile: { select: { displayName: true, avatarId: true } },
} satisfies Prisma.PlayerSelect;
type PublicPlayer = Prisma.PlayerGetPayload<{ select: typeof publicPlayer }>;

function present(player: PublicPlayer) {
  return { id: player.id, publicCode: player.publicCode, displayName: player.profile?.displayName ?? null,
    avatarId: player.profile?.avatarId ?? 'avatar_default' };
}

function pair(a: string, b: string) {
  return a < b ? { lowId: a, highId: b } : { lowId: b, highId: a };
}

function safeId(value: string) {
  if (typeof value !== 'string' || !/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(value)) {
    throw new ApiError(400, 'INVALID_RESOURCE_ID', 'The resource ID is invalid.');
  }
  return value;
}

function input(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new ApiError(400, 'INVALID_INPUT', 'The requested social action is unavailable.');
  return value as Record<string, unknown>;
}

@Injectable()
export class SocialService {
  constructor(private readonly db: PrismaService, private readonly config: Config,
    private readonly competition: CompetitionService) {}

  private async serial<T>(work: (tx: Prisma.TransactionClient) => Promise<T>): Promise<T> {
    for (let attempt = 0; ; attempt += 1) {
      try {
        return await this.db.$transaction(work, { isolationLevel: 'Serializable' });
      } catch (error) {
        if (!(error instanceof Prisma.PrismaClientKnownRequestError) ||
            !['P2034', 'P2002'].includes(error.code) || attempt === 3) throw error;
      }
    }
  }

  private async unblocked(db: Prisma.TransactionClient, a: string, b: string) {
    if (await db.playerBlock.findFirst({ where: { OR: [
      { blockerId: a, blockedId: b }, { blockerId: b, blockedId: a },
    ] }, select: { blockerId: true } })) throw new ApiError(403, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
  }

  private async target(db: Prisma.TransactionClient, owner: string, code: unknown, forDuel = false) {
    if (typeof code !== 'string' || !/^OS-[A-Z0-9]{6}$/i.test(code)) throw new ApiError(400, 'INVALID_PLAYER_CODE', 'The requested social action is unavailable.');
    const target = await db.player.findUnique({ where: { publicCode: code.toUpperCase() }, include: { profile: true } });
    if (!target || target.deletingAt || target.id === owner || !target.profile || (!forDuel && !target.profile.publicProfile)) {
      throw new ApiError(404, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    }
    if (forDuel ? !target.profile.duelInvites : !target.profile.friendRequests) {
      throw new ApiError(403, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    }
    await this.unblocked(db, owner, target.id);
    return target.id;
  }

  async friends(playerId: string) {
    this.config.require('FEATURE_FRIENDS');
    const rows = await this.db.friendship.findMany({ where: { OR: [{ lowId: playerId }, { highId: playerId }] }, take: 200 });
    const friends = rows.map((row) => row.lowId === playerId ? row.highId : row.lowId);
    return { items: (await this.db.player.findMany({ where: { id: { in: friends } }, select: publicPlayer })).map(present) };
  }

  async requests(playerId: string, incoming: boolean) {
    this.config.require('FEATURE_FRIENDS');
    const rows = await this.db.friendRequest.findMany({
      where: { ...(incoming ? { recipientId: playerId } : { senderId: playerId }),
        state: 'PENDING', expiresAt: { gt: new Date() } }, take: 200, orderBy: { createdAt: 'desc' },
    });
    const ids = rows.map((row) => incoming ? row.senderId : row.recipientId);
    const accounts = new Map((await this.db.player.findMany({ where: { id: { in: ids } }, select: publicPlayer }))
      .map((player) => [player.id, present(player)]));
    return { items: rows.map((row) => ({ id: row.id, state: row.state, player: accounts.get(incoming ? row.senderId : row.recipientId) })) };
  }

  inviteFriend(senderId: string, raw: unknown) {
    this.config.require('FEATURE_FRIENDS');
    const code = input(raw).publicCode;
    return this.serial(async (tx) => {
      const recipientId = await this.target(tx, senderId, code);
      const canonical = pair(senderId, recipientId);
      const pairKey = `${canonical.lowId}:${canonical.highId}`;
      const now = new Date();
      const expiresAt = new Date(now.getTime() + 7 * 86400_000);
      const existing = await tx.friendRequest.findUnique({ where: { pairKey } });
      if (existing?.state === 'PENDING' && existing.expiresAt > now) {
        if (existing.senderId === senderId) return { id: existing.id, state: existing.state };
        return this.accept(tx, existing.id, senderId, recipientId);
      }
      if (await tx.friendship.findUnique({ where: { lowId_highId: canonical } })) throw new ApiError(409, 'ALREADY_FRIENDS', 'The requested social action is unavailable.');
      const pending = await tx.friendRequest.count({ where: { senderId, state: 'PENDING', expiresAt: { gt: now } } });
      if (pending >= 50) throw new ApiError(409, 'FRIEND_REQUEST_LIMIT', 'The requested social action is unavailable.');
      const row = await tx.friendRequest.upsert({ where: { pairKey }, create: { senderId, recipientId, pairKey, expiresAt, state: 'PENDING' },
        update: { id: randomUUID(), senderId, recipientId, state: 'PENDING', expiresAt } });
      return { id: row.id, state: row.state };
    });
  }

  private async accept(tx: Prisma.TransactionClient, id: string, actor: string, other: string) {
    await this.unblocked(tx, actor, other);
    for (const playerId of [actor, other]) {
      if (await tx.friendship.count({ where: { OR: [{ lowId: playerId }, { highId: playerId }] } }) >= 200) {
        throw new ApiError(409, 'FRIEND_LIMIT', 'The requested social action is unavailable.');
      }
    }
    const canonical = pair(actor, other);
    await tx.friendship.upsert({ where: { lowId_highId: canonical }, create: canonical, update: {} });
    await tx.friendRequest.update({ where: { id }, data: { state: 'ACCEPTED' } });
    return { id, state: 'ACCEPTED' };
  }

  respondFriend(playerId: string, id: string, state: 'ACCEPTED' | 'DECLINED' | 'CANCELLED') {
    this.config.require('FEATURE_FRIENDS');
    return this.serial(async (tx) => {
      const row = await tx.friendRequest.findFirst({ where: { id: safeId(id),
        ...(state === 'CANCELLED' ? { senderId: playerId } : { recipientId: playerId }) } });
      if (!row) throw new ApiError(404, 'FRIEND_REQUEST_NOT_FOUND', 'The requested social action is unavailable.');
      if (row.state === state) return { id, state };
      if (row.state !== 'PENDING' || row.expiresAt <= new Date()) throw new ApiError(409, 'FRIEND_REQUEST_CLOSED', 'The requested social action is unavailable.');
      if (state === 'ACCEPTED') return this.accept(tx, id, playerId, row.senderId);
      await tx.friendRequest.update({ where: { id }, data: { state } });
      return { id, state };
    });
  }

  async removeFriend(playerId: string, other: string) {
    this.config.require('FEATURE_FRIENDS');
    await this.db.friendship.deleteMany({ where: pair(playerId, safeId(other)) });
    return { removed: true };
  }

  inviteDuel(creatorId: string, raw: unknown) {
    this.config.require('FEATURE_DUELS');
    const body = input(raw);
    const durationMs = body.durationMs;
    if (typeof durationMs !== 'number' || ![1000, 2000, 3000, 4000, 5000].includes(durationMs) ||
        (body.capability !== undefined && body.capability !== 'one_handed')) throw new ApiError(400, 'INVALID_DUEL_CONFIG', 'The requested social action is unavailable.');
    return this.serial(async (tx) => {
      const inviteeId = await this.target(tx, creatorId, body.publicCode, true);
      if (!(await tx.friendship.findUnique({ where: { lowId_highId: pair(creatorId, inviteeId) } }))) {
        throw new ApiError(403, 'DUEL_FRIEND_REQUIRED', 'The requested social action is unavailable.');
      }
      const expiresAt = new Date(Date.now() + 48 * 3600_000);
      const existing = await tx.duel.findFirst({ where: { OR: [{ creatorId, inviteeId },
        { creatorId: inviteeId, inviteeId: creatorId }], state: { in: ['INVITED', 'ACCEPTED', 'IN_PROGRESS'] }, expiresAt: { gt: new Date() } } });
      if (existing) throw new ApiError(409, 'DUEL_ALREADY_ACTIVE', 'The requested social action is unavailable.');
      const row = await tx.duel.create({ data: { creatorId, inviteeId, seed: randomBytes(32).toString('hex'),
        capability: 'one_handed', rulesetVersion: 1, durationMs, expiresAt, state: 'INVITED' } });
      return { id: row.id, state: row.state, durationMs, expiresAt };
    });
  }

  private async findDuel(db: Prisma.TransactionClient, actor: string, id: string) {
    const duel = await db.duel.findFirst({ where: { id: safeId(id), OR: [{ creatorId: actor }, { inviteeId: actor }] } });
    if (!duel) throw new ApiError(404, 'DUEL_NOT_FOUND', 'The requested social action is unavailable.');
    return duel;
  }

  respondDuel(actor: string, id: string, state: 'ACCEPTED' | 'DECLINED' | 'CANCELLED') {
    this.config.require('FEATURE_DUELS');
    return this.serial(async (tx) => {
      const duel = await this.findDuel(tx, actor, id);
      if ((state === 'CANCELLED' ? duel.creatorId : duel.inviteeId) !== actor) throw new ApiError(403, 'DUEL_ROLE', 'The requested social action is unavailable.');
      if (duel.state === state) return { id, state };
      if (duel.state !== 'INVITED' || duel.expiresAt <= new Date()) throw new ApiError(409, 'DUEL_CLOSED', 'The requested social action is unavailable.');
      await this.unblocked(tx, duel.creatorId, duel.inviteeId);
      await tx.duel.update({ where: { id }, data: { state } });
      return { id, state };
    });
  }

  async startDuel(playerId: string, id: string) {
    this.config.require('FEATURE_DUELS');
    return this.serial(async (tx) => {
      const duel = await this.findDuel(tx, playerId, id);
      await this.unblocked(tx, duel.creatorId, duel.inviteeId);
      if (!['ACCEPTED', 'IN_PROGRESS'].includes(duel.state) || duel.expiresAt <= new Date()) {
        throw new ApiError(409, 'DUEL_CLOSED', 'The requested social action is unavailable.');
      }
      const old = await tx.duelParticipant.findFirst({ where: { duelId: id, playerId } });
      if (old?.runId) throw new ApiError(409, 'DUEL_ATTEMPT_USED', 'The requested social action is unavailable.');
      const run = await this.competition.issue(playerId, {
        mode_id: 'duel', challenge_id: id, duration_ms: duel.durationMs,
        capability_partition: 'one_handed', assistance_partition: 'standard',
        ruleset_version: duel.rulesetVersion, client_version: '1.0',
      }, duel.seed, tx);
      await tx.duelParticipant.create({ data: { duelId: id, playerId, runId: String(run.run_id) } });
      await tx.duel.update({ where: { id }, data: { state: 'IN_PROGRESS' } });
      return run;
    });
  }

  async duels(playerId: string) {
    this.config.require('FEATURE_DUELS');
    const rows = await this.db.duel.findMany({ where: { OR: [{ creatorId: playerId }, { inviteeId: playerId }] },
      take: 50, orderBy: { createdAt: 'desc' } });
    return { items: await Promise.all(rows.map((row) => this.visibleDuel(playerId, row))) };
  }

  async duel(playerId: string, id: string) {
    this.config.require('FEATURE_DUELS');
    return this.visibleDuel(playerId, await this.findDuel(this.db, playerId, id));
  }

  private async visibleDuel(playerId: string, duel: Duel) {
    const other = duel.creatorId === playerId ? duel.inviteeId : duel.creatorId;
    const player = await this.db.player.findUnique({ where: { id: other }, select: publicPlayer });
    const participants = await this.db.duelParticipant.findMany({ where: { duelId: duel.id } });
    const runs = await this.db.competitiveRun.findMany({
      where: { id: { in: participants.flatMap((item) => item.runId ? [item.runId] : []) }, status: 'ACCEPTED' },
    });
    const scoreFor = (id: string) => {
      const receipt = runs.find((run) => run.playerId === id)?.receipt;
      if (receipt && typeof receipt === 'object' && !Array.isArray(receipt) && typeof receipt.score === 'number') {
        return receipt.score;
      }
      return undefined;
    };
    const ownScore = scoreFor(playerId);
    const opponentScore = scoreFor(other);
    const terminal = ownScore !== undefined && opponentScore !== undefined;
    if (terminal) {
      const winnerId = ownScore === opponentScore ? null : ownScore > opponentScore ? playerId : other;
      await this.serial(async (tx) => {
        await tx.duelResult.upsert({ where: { duelId: duel.id }, create: { duelId: duel.id, winnerId }, update: {} });
        await tx.duel.updateMany({ where: { id: duel.id, state: 'IN_PROGRESS' }, data: { state: 'COMPLETED' } });
      });
    }
    const expired = duel.expiresAt <= new Date() && ['INVITED', 'ACCEPTED', 'IN_PROGRESS'].includes(duel.state);
    return { id: duel.id, state: terminal ? 'COMPLETED' : expired ? 'EXPIRED' : duel.state, durationMs: duel.durationMs,
      expiresAt: duel.expiresAt, opponent: player ? present(player) : null, incoming: duel.inviteeId === playerId,
      ownScore, opponentScore: ownScore === undefined ? undefined : opponentScore };
  }
}
