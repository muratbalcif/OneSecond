import { Injectable } from '@nestjs/common';
import { Duel, Prisma } from '@prisma/client';
import { randomBytes, randomUUID } from 'node:crypto';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { ApiError } from '../common/http';
import { RedisService } from '../common/redis.service';
import { CompetitionService } from '../competitive-runs/competition.service';
import { LeaderboardService, levelFor } from '../leaderboards/leaderboards.service';
import { PresenceService } from './presence.service';
import { FRIEND_LIMITS } from './social-limits';

const publicPlayer = {
  id: true, publicCode: true,
  profile: {
    select: {
      displayName: true, avatarId: true, country: true, publicProfile: true,
      showOnlineStatus: true, showCountry: true, showPublicStats: true,
    },
  },
  progression: { select: { snapshot: true } },
  rankedRating: { select: { ratingPoints: true, league: true, highestLeague: true, totalMatches: true, bestScore: true, totalCorrectAnswers: true, totalIncorrectAnswers: true, totalTimeouts: true } },
} satisfies Prisma.PlayerSelect;
type PublicPlayer = Prisma.PlayerGetPayload<{ select: typeof publicPlayer }>;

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
  if (!value || typeof value !== 'object' || Array.isArray(value)) {
    throw new ApiError(400, 'INVALID_INPUT', 'The requested social action is unavailable.');
  }
  return value as Record<string, unknown>;
}

function xpFrom(snapshot: unknown): number {
  if (!snapshot || typeof snapshot !== 'object' || Array.isArray(snapshot)) return 0;
  const profile = (snapshot as { profile?: { total_xp?: unknown } }).profile;
  return typeof profile?.total_xp === 'number' ? profile.total_xp : 0;
}

@Injectable()
export class SocialService {
  constructor(
    private readonly db: PrismaService,
    private readonly config: Config,
    private readonly competition: CompetitionService,
    private readonly redis: RedisService,
    private readonly presence: PresenceService,
    private readonly leaderboards: LeaderboardService,
  ) {}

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

  private async unblocked(db: Prisma.TransactionClient, a: string, b: string) {
    if (await db.playerBlock.findFirst({
      where: { OR: [{ blockerId: a, blockedId: b }, { blockerId: b, blockedId: a }] },
      select: { blockerId: true },
    })) {
      throw new ApiError(403, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    }
  }

  private async target(db: Prisma.TransactionClient, owner: string, code: unknown, forDuel = false) {
    if (typeof code !== 'string' || !/^OS-[A-Z0-9]{6}$/i.test(code)) {
      throw new ApiError(400, 'INVALID_PLAYER_CODE', 'The requested social action is unavailable.');
    }
    const target = await db.player.findUnique({
      where: { publicCode: code.toUpperCase() }, include: { profile: true },
    });
    if (!target || target.deletingAt || target.id === owner || !target.profile
      || (!forDuel && !target.profile.publicProfile)) {
      throw new ApiError(404, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    }
    if (forDuel ? !target.profile.duelInvites : !target.profile.friendRequests) {
      throw new ApiError(403, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    }
    await this.unblocked(db, owner, target.id);
    return target.id;
  }

  present(player: PublicPlayer, presence = 'OFFLINE', friendshipStatus = 'NONE') {
    const showCountry = player.profile?.showCountry !== false;
    const showStats = player.profile?.showPublicStats !== false;
    return {
      id: player.id,
      public_code: player.publicCode,
      publicCode: player.publicCode,
      display_name: player.profile?.displayName ?? null,
      displayName: player.profile?.displayName ?? null,
      avatar_id: player.profile?.avatarId ?? 'avatar_default',
      avatarId: player.profile?.avatarId ?? 'avatar_default',
      country: showCountry ? (player.profile?.country ?? null) : null,
      level: levelFor(xpFrom(player.progression?.snapshot)),
      league: showStats ? (player.rankedRating?.league ?? 'bronze') : null,
      rating_points: showStats ? (player.rankedRating?.ratingPoints ?? 0) : null,
      presence,
      friendship_status: friendshipStatus,
    };
  }

  async myCode(playerId: string) {
    this.config.require('FEATURE_FRIENDS');
    const player = await this.db.player.findFirst({
      where: { id: playerId, deletingAt: null }, select: { publicCode: true },
    });
    if (!player) throw new ApiError(404, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    return {
      public_code: player.publicCode,
      publicCode: player.publicCode,
      format: 'OS-XXXXXX',
      share_text: `Add me on Reflex Rush: ${player.publicCode}`,
    };
  }

  async friends(playerId: string, sort: string = 'online') {
    this.config.require('FEATURE_FRIENDS');
    const rows = await this.db.friendship.findMany({
      where: { OR: [{ lowId: playerId }, { highId: playerId }] },
      take: FRIEND_LIMITS.maxFriends,
    });
    const friendIds = rows.map((row) => (row.lowId === playerId ? row.highId : row.lowId));
    const accounts = await this.db.player.findMany({
      where: { id: { in: friendIds }, deletingAt: null }, select: publicPlayer,
    });
    const reveal = new Map(accounts.map((account) => [
      account.id, account.profile?.showOnlineStatus !== false,
    ]));
    const presence = await this.presence.statuses(friendIds, reveal);
    let items = accounts.map((account) => this.present(
      account, presence.get(account.id) ?? 'UNKNOWN', 'FRIENDS',
    ));
    items = this.sortFriends(items, sort);
    const incoming = await this.db.friendRequest.count({
      where: { recipientId: playerId, state: 'PENDING', expiresAt: { gt: new Date() } },
    });
    return {
      items,
      friend_count: items.length,
      pending_incoming: incoming,
      limits: FRIEND_LIMITS,
      sort,
    };
  }

  private sortFriends<T extends { presence: string; rating_points: number | null; level: number; display_name: string | null }>(
    items: T[], sort: string,
  ): T[] {
    const copy = [...items];
    copy.sort((a, b) => {
      if (sort === 'rp') return (b.rating_points ?? 0) - (a.rating_points ?? 0);
      if (sort === 'level') return b.level - a.level;
      if (sort === 'alpha') {
        return String(a.display_name ?? '').localeCompare(String(b.display_name ?? ''));
      }
      const rank = (status: string) => (status === 'ONLINE' || status === 'IN_GAME' ? 0 : status === 'UNKNOWN' ? 1 : 2);
      const delta = rank(a.presence) - rank(b.presence);
      if (delta !== 0) return delta;
      return (b.rating_points ?? 0) - (a.rating_points ?? 0);
    });
    return copy;
  }

  async requests(playerId: string, incoming: boolean) {
    this.config.require('FEATURE_FRIENDS');
    const rows = await this.db.friendRequest.findMany({
      where: {
        ...(incoming ? { recipientId: playerId } : { senderId: playerId }),
        state: 'PENDING', expiresAt: { gt: new Date() },
      },
      take: 200, orderBy: { createdAt: 'desc' },
    });
    const ids = rows.map((row) => (incoming ? row.senderId : row.recipientId));
    const accounts = new Map((await this.db.player.findMany({
      where: { id: { in: ids } }, select: publicPlayer,
    })).map((player) => [player.id, this.present(player, 'UNKNOWN', incoming ? 'PENDING_INCOMING' : 'PENDING_OUTGOING')]));
    return {
      items: rows.map((row) => ({
        id: row.id,
        state: row.state,
        player: accounts.get(incoming ? row.senderId : row.recipientId),
      })),
    };
  }

  async search(playerId: string, query: string) {
    this.config.require('FEATURE_FRIENDS');
    await this.redis.rate('friend-search', playerId, 20);
    const trimmed = query.trim();
    if (trimmed.length < 3) {
      throw new ApiError(400, 'SEARCH_TOO_SHORT', 'Search query is too short.');
    }
    const upper = trimmed.toUpperCase();
    let player: PublicPlayer | null = null;
    if (/^OS-[A-Z0-9]{6}$/i.test(upper)) {
      player = await this.db.player.findFirst({
        where: {
          publicCode: upper, deletingAt: null, profile: { publicProfile: true },
          issuedBlocks: { none: { blockedId: playerId } },
          receivedBlocks: { none: { blockerId: playerId } },
        },
        select: publicPlayer,
      });
    } else if (trimmed.length >= 3) {
      player = await this.db.player.findFirst({
        where: {
          deletingAt: null,
          profile: { publicProfile: true, displayName: { equals: trimmed, mode: 'insensitive' } },
          issuedBlocks: { none: { blockedId: playerId } },
          receivedBlocks: { none: { blockerId: playerId } },
        },
        select: publicPlayer,
      });
    }
    if (!player || player.id === playerId) {
      return { items: [], not_found: true };
    }
    const status = await this.friendshipStatus(playerId, player.id);
    return { items: [this.present(player, 'UNKNOWN', status)], not_found: false };
  }

  private async friendshipStatus(viewerId: string, otherId: string): Promise<string> {
    if (await this.db.playerBlock.findFirst({
      where: { OR: [
        { blockerId: viewerId, blockedId: otherId },
        { blockerId: otherId, blockedId: viewerId },
      ] },
    })) return 'BLOCKED';
    if (await this.db.friendship.findUnique({ where: { lowId_highId: pair(viewerId, otherId) } })) {
      return 'FRIENDS';
    }
    const pending = await this.db.friendRequest.findFirst({
      where: {
        pairKey: `${pair(viewerId, otherId).lowId}:${pair(viewerId, otherId).highId}`,
        state: 'PENDING', expiresAt: { gt: new Date() },
      },
    });
    if (!pending) return 'NONE';
    return pending.senderId === viewerId ? 'PENDING_OUTGOING' : 'PENDING_INCOMING';
  }

  async publicProfile(viewerId: string, targetId: string) {
    this.config.require('FEATURE_FRIENDS');
    const id = safeId(targetId);
    const player = await this.db.player.findFirst({
      where: {
        id, deletingAt: null, profile: { publicProfile: true },
        issuedBlocks: { none: { blockedId: viewerId } },
        receivedBlocks: { none: { blockerId: viewerId } },
      },
      select: publicPlayer,
    });
    if (!player) throw new ApiError(404, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    const status = await this.friendshipStatus(viewerId, id);
    const showPresence = player.profile?.showOnlineStatus !== false && status === 'FRIENDS';
    const presence = await this.presence.statusFor(id, showPresence);
    const base = this.present(player, presence, status);
    const showStats = player.profile?.showPublicStats !== false;
    const rating = player.rankedRating;
    const totalAnswers = (rating?.totalCorrectAnswers ?? 0) + (rating?.totalIncorrectAnswers ?? 0) + (rating?.totalTimeouts ?? 0);
    return {
      ...base,
      highest_league: showStats ? (rating?.highestLeague ?? 'bronze') : null,
      ranked_games: showStats ? (rating?.totalMatches ?? 0) : null,
      average_accuracy: showStats && totalAnswers > 0
        ? Math.round((rating!.totalCorrectAnswers / totalAnswers) * 1000) / 1000
        : null,
      best_competitive_score: showStats ? (rating?.bestScore ?? 0) : null,
      duel_available: false,
      duel_coming_soon: true,
    };
  }

  inviteFriend(senderId: string, raw: unknown) {
    this.config.require('FEATURE_FRIENDS');
    const code = input(raw).publicCode;
    return this.serial(async (tx) => {
      const recipientId = await this.target(tx, senderId, code);
      const canonical = pair(senderId, recipientId);
      const pairKey = `${canonical.lowId}:${canonical.highId}`;
      const now = new Date();
      const expiresAt = new Date(now.getTime() + FRIEND_LIMITS.requestTtlDays * 86400_000);
      const declined = await tx.friendRequest.findFirst({
        where: {
          pairKey, state: 'DECLINED',
          updatedAt: { gt: new Date(now.getTime() - FRIEND_LIMITS.declineCooldownHours * 3600_000) },
        },
      });
      if (declined) throw new ApiError(429, 'FRIEND_REQUEST_COOLDOWN', 'The requested social action is unavailable.');
      const existing = await tx.friendRequest.findUnique({ where: { pairKey } });
      if (existing?.state === 'PENDING' && existing.expiresAt > now) {
        if (existing.senderId === senderId) return { id: existing.id, state: existing.state };
        return this.accept(tx, existing.id, senderId, recipientId);
      }
      if (await tx.friendship.findUnique({ where: { lowId_highId: canonical } })) {
        throw new ApiError(409, 'ALREADY_FRIENDS', 'The requested social action is unavailable.');
      }
      const pending = await tx.friendRequest.count({
        where: { senderId, state: 'PENDING', expiresAt: { gt: now } },
      });
      if (pending >= FRIEND_LIMITS.maxOutgoingPending) {
        throw new ApiError(409, 'FRIEND_REQUEST_LIMIT', 'The requested social action is unavailable.');
      }
      await this.assertDailyInviteBudget(senderId);
      const row = await tx.friendRequest.upsert({
        where: { pairKey },
        create: { senderId, recipientId, pairKey, expiresAt, state: 'PENDING' },
        update: { id: randomUUID(), senderId, recipientId, state: 'PENDING', expiresAt },
      });
      await this.notify(tx, recipientId, 'friend_request', row.id, {
        request_id: row.id, from_player_id: senderId,
      });
      return { id: row.id, state: row.state };
    }).then(async (result) => {
      await this.invalidateFriendsBoards(senderId);
      return result;
    });
  }

  private async assertDailyInviteBudget(senderId: string) {
    const day = new Date().toISOString().slice(0, 10);
    const key = `os:friend-req-day:${senderId}:${day}`;
    try {
      const count = await this.redis.client.incr(key);
      if (count === 1) await this.redis.client.expire(key, 86_400);
      if (count > FRIEND_LIMITS.maxDailyRequests) {
        throw new ApiError(429, 'FRIEND_REQUEST_DAILY_LIMIT', 'The requested social action is unavailable.');
      }
    } catch (error) {
      if (error instanceof ApiError) throw error;
      // Redis down: allow request but do not hard-fail social.
    }
  }

  private async accept(tx: Prisma.TransactionClient, id: string, actor: string, other: string) {
    await this.unblocked(tx, actor, other);
    for (const playerId of [actor, other]) {
      if (await tx.friendship.count({ where: { OR: [{ lowId: playerId }, { highId: playerId }] } })
        >= FRIEND_LIMITS.maxFriends) {
        throw new ApiError(409, 'FRIEND_LIMIT', 'The requested social action is unavailable.');
      }
    }
    const canonical = pair(actor, other);
    await tx.friendship.upsert({ where: { lowId_highId: canonical }, create: canonical, update: {} });
    await tx.friendRequest.update({ where: { id }, data: { state: 'ACCEPTED' } });
    await this.notify(tx, other, 'friend_accepted', id, {
      request_id: id, from_player_id: actor,
    });
    return { id, state: 'ACCEPTED' };
  }

  private async notify(
    tx: Prisma.TransactionClient, playerId: string, kind: string, dedupeKey: string, payload: Prisma.InputJsonValue,
  ) {
    await tx.socialNotification.createMany({
      data: { playerId, kind, dedupeKey, payload },
      skipDuplicates: true,
    });
  }

  respondFriend(playerId: string, id: string, state: 'ACCEPTED' | 'DECLINED' | 'CANCELLED') {
    this.config.require('FEATURE_FRIENDS');
    return this.serial(async (tx) => {
      const row = await tx.friendRequest.findFirst({
        where: {
          id: safeId(id),
          ...(state === 'CANCELLED' ? { senderId: playerId } : { recipientId: playerId }),
        },
      });
      if (!row) throw new ApiError(404, 'FRIEND_REQUEST_NOT_FOUND', 'The requested social action is unavailable.');
      if (row.state === state) return { id, state };
      if (row.state !== 'PENDING' || row.expiresAt <= new Date()) {
        throw new ApiError(409, 'FRIEND_REQUEST_CLOSED', 'The requested social action is unavailable.');
      }
      if (state === 'ACCEPTED') return this.accept(tx, id, playerId, row.senderId);
      await tx.friendRequest.update({ where: { id }, data: { state } });
      return { id, state };
    }).then(async (result) => {
      if (result.state === 'ACCEPTED') {
        await this.invalidateFriendsBoards(playerId);
      }
      return result;
    });
  }

  async removeFriend(playerId: string, other: string) {
    this.config.require('FEATURE_FRIENDS');
    await this.db.friendship.deleteMany({ where: pair(playerId, safeId(other)) });
    await this.invalidateFriendsBoards(playerId);
    await this.invalidateFriendsBoards(other);
    return { removed: true };
  }

  async blocked(playerId: string) {
    this.config.require('FEATURE_FRIENDS');
    const rows = await this.db.playerBlock.findMany({
      where: { blockerId: playerId }, take: 200, orderBy: { createdAt: 'desc' },
    });
    const ids = rows.map((row) => row.blockedId);
    const accounts = await this.db.player.findMany({ where: { id: { in: ids } }, select: publicPlayer });
    return {
      items: accounts.map((account) => this.present(account, 'OFFLINE', 'BLOCKED')),
    };
  }

  async block(playerId: string, raw: unknown) {
    this.config.require('FEATURE_FRIENDS');
    const body = input(raw);
    const blockedId = safeId(String(body.playerId ?? body.player_id ?? ''));
    if (blockedId === playerId) {
      throw new ApiError(400, 'INVALID_REQUEST', 'A player cannot block their own account.');
    }
    const lowId = playerId < blockedId ? playerId : blockedId;
    const highId = playerId < blockedId ? blockedId : playerId;
    const requests = [
      { senderId: playerId, recipientId: blockedId },
      { senderId: blockedId, recipientId: playerId },
    ];
    await this.serial(async (tx) => {
      if (!await tx.player.findFirst({ where: { id: blockedId, deletingAt: null }, select: { id: true } })) {
        throw new ApiError(404, 'PLAYER_NOT_FOUND', 'The player was not found.');
      }
      await tx.playerBlock.upsert({
        where: { blockerId_blockedId: { blockerId: playerId, blockedId } },
        create: { blockerId: playerId, blockedId }, update: {},
      });
      await tx.friendship.deleteMany({ where: { lowId, highId } });
      await tx.friendRequest.updateMany({
        where: { OR: requests, state: 'PENDING' }, data: { state: 'CANCELLED' },
      });
      await tx.duel.updateMany({
        where: {
          OR: [
            { creatorId: playerId, inviteeId: blockedId },
            { creatorId: blockedId, inviteeId: playerId },
          ],
          state: { in: ['INVITED', 'ACCEPTED', 'IN_PROGRESS'] },
        },
        data: { state: 'CANCELLED' },
      });
    });
    await this.invalidateFriendsBoards(playerId);
    await this.invalidateFriendsBoards(blockedId);
    return { blocked: true };
  }

  async unblock(playerId: string, otherId: string) {
    this.config.require('FEATURE_FRIENDS');
    await this.db.playerBlock.deleteMany({
      where: { blockerId: playerId, blockedId: safeId(otherId) },
    });
    return { blocked: false };
  }

  async heartbeat(playerId: string, raw: unknown) {
    this.config.require('FEATURE_FRIENDS');
    const body = raw && typeof raw === 'object' && !Array.isArray(raw)
      ? raw as Record<string, unknown> : {};
    const status = body.status === 'IN_GAME' ? 'IN_GAME' : 'ONLINE';
    return this.presence.heartbeat(playerId, status);
  }

  async privacy(playerId: string) {
    this.config.require('FEATURE_FRIENDS');
    const profile = await this.db.playerProfile.findUnique({ where: { playerId } });
    if (!profile) throw new ApiError(404, 'PLAYER_UNAVAILABLE', 'The requested social action is unavailable.');
    return {
      allow_friend_requests: profile.friendRequests,
      show_online_status: profile.showOnlineStatus,
      show_country: profile.showCountry,
      show_public_statistics: profile.showPublicStats,
      public_profile: profile.publicProfile,
      allow_duel_invites: profile.duelInvites,
    };
  }

  async updatePrivacy(playerId: string, raw: unknown) {
    this.config.require('FEATURE_FRIENDS');
    const body = input(raw);
    const data: Prisma.PlayerProfileUpdateInput = {};
    if (typeof body.allow_friend_requests === 'boolean') data.friendRequests = body.allow_friend_requests;
    if (typeof body.show_online_status === 'boolean') data.showOnlineStatus = body.show_online_status;
    if (typeof body.show_country === 'boolean') data.showCountry = body.show_country;
    if (typeof body.show_public_statistics === 'boolean') data.showPublicStats = body.show_public_statistics;
    if (typeof body.public_profile === 'boolean') data.publicProfile = body.public_profile;
    if (typeof body.allow_duel_invites === 'boolean') data.duelInvites = body.allow_duel_invites;
    if (Object.keys(data).length === 0) return this.privacy(playerId);
    await this.db.playerProfile.update({ where: { playerId }, data });
    return this.privacy(playerId);
  }

  async notifications(playerId: string) {
    this.config.require('FEATURE_FRIENDS');
    const rows = await this.db.socialNotification.findMany({
      where: { playerId }, orderBy: { createdAt: 'desc' }, take: 50,
    });
    const unread = rows.filter((row) => row.readAt == null).length;
    return {
      unread,
      items: rows.map((row) => ({
        id: row.id, kind: row.kind, payload: row.payload, read_at: row.readAt, created_at: row.createdAt,
      })),
    };
  }

  async markNotificationsRead(playerId: string) {
    this.config.require('FEATURE_FRIENDS');
    await this.db.socialNotification.updateMany({
      where: { playerId, readAt: null }, data: { readAt: new Date() },
    });
    return { read: true };
  }

  async summary(playerId: string) {
    this.config.require('FEATURE_FRIENDS');
    const [friends, incoming, unread] = await Promise.all([
      this.db.friendship.count({ where: { OR: [{ lowId: playerId }, { highId: playerId }] } }),
      this.db.friendRequest.count({
        where: { recipientId: playerId, state: 'PENDING', expiresAt: { gt: new Date() } },
      }),
      this.db.socialNotification.count({ where: { playerId, readAt: null } }),
    ]);
    return {
      friend_count: friends,
      pending_incoming: incoming,
      unread_notifications: unread,
      duel_contract: {
        requires_accepted_friendship: true,
        requires_mutual_unblocked: true,
        requires_duel_invites_enabled: true,
        feature_flag: 'FEATURE_DUELS',
        selection_source: 'accepted_friends',
        durations_ms: [1000, 2000, 3000, 4000, 5000],
        capability: 'one_handed',
      },
    };
  }

  private async invalidateFriendsBoards(playerId: string) {
    try {
      await this.leaderboards.invalidateFriends(playerId);
    } catch {
      /* best effort */
    }
  }

  inviteDuel(creatorId: string, raw: unknown) {
    this.config.require('FEATURE_DUELS');
    const body = input(raw);
    const durationMs = body.durationMs;
    if (typeof durationMs !== 'number' || ![1000, 2000, 3000, 4000, 5000].includes(durationMs)
      || (body.capability !== undefined && body.capability !== 'one_handed')) {
      throw new ApiError(400, 'INVALID_DUEL_CONFIG', 'The requested social action is unavailable.');
    }
    return this.serial(async (tx) => {
      const inviteeId = await this.target(tx, creatorId, body.publicCode, true);
      if (!(await tx.friendship.findUnique({ where: { lowId_highId: pair(creatorId, inviteeId) } }))) {
        throw new ApiError(403, 'DUEL_FRIEND_REQUIRED', 'The requested social action is unavailable.');
      }
      const expiresAt = new Date(Date.now() + 48 * 3600_000);
      const existing = await tx.duel.findFirst({
        where: {
          OR: [{ creatorId, inviteeId }, { creatorId: inviteeId, inviteeId: creatorId }],
          state: { in: ['INVITED', 'ACCEPTED', 'IN_PROGRESS'] }, expiresAt: { gt: new Date() },
        },
      });
      if (existing) throw new ApiError(409, 'DUEL_ALREADY_ACTIVE', 'The requested social action is unavailable.');
      const row = await tx.duel.create({
        data: {
          creatorId, inviteeId, seed: randomBytes(32).toString('hex'),
          capability: 'one_handed', rulesetVersion: 1, durationMs, expiresAt, state: 'INVITED',
        },
      });
      return { id: row.id, state: row.state, durationMs, expiresAt };
    });
  }

  private async findDuel(db: Prisma.TransactionClient, actor: string, id: string) {
    const duel = await db.duel.findFirst({
      where: { id: safeId(id), OR: [{ creatorId: actor }, { inviteeId: actor }] },
    });
    if (!duel) throw new ApiError(404, 'DUEL_NOT_FOUND', 'The requested social action is unavailable.');
    return duel;
  }

  respondDuel(actor: string, id: string, state: 'ACCEPTED' | 'DECLINED' | 'CANCELLED') {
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
    const rows = await this.db.duel.findMany({
      where: { OR: [{ creatorId: playerId }, { inviteeId: playerId }] },
      take: 50, orderBy: { createdAt: 'desc' },
    });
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
      where: {
        id: { in: participants.flatMap((item) => (item.runId ? [item.runId] : [])) },
        status: 'ACCEPTED',
      },
    });
    const scoreFor = (id: string) => {
      const receipt = runs.find((run) => run.playerId === id)?.receipt;
      if (receipt && typeof receipt === 'object' && !Array.isArray(receipt)
        && typeof (receipt as { score?: unknown }).score === 'number') {
        return (receipt as { score: number }).score;
      }
      return undefined;
    };
    const ownScore = scoreFor(playerId);
    const opponentScore = scoreFor(other);
    const terminal = ownScore !== undefined && opponentScore !== undefined;
    if (terminal) {
      const winnerId = ownScore === opponentScore ? null : ownScore > opponentScore ? playerId : other;
      await this.serial(async (tx) => {
        await tx.duelResult.upsert({
          where: { duelId: duel.id }, create: { duelId: duel.id, winnerId }, update: {},
        });
        await tx.duel.updateMany({
          where: { id: duel.id, state: 'IN_PROGRESS' }, data: { state: 'COMPLETED' },
        });
      });
    }
    const expired = duel.expiresAt <= new Date()
      && ['INVITED', 'ACCEPTED', 'IN_PROGRESS'].includes(duel.state);
    return {
      id: duel.id,
      state: terminal ? 'COMPLETED' : expired ? 'EXPIRED' : duel.state,
      durationMs: duel.durationMs,
      expiresAt: duel.expiresAt,
      opponent: player ? this.present(player) : null,
      incoming: duel.inviteeId === playerId,
      ownScore,
      opponentScore: ownScore === undefined ? undefined : opponentScore,
    };
  }
}
