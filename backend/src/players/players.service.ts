import { activeSuspension, suspendedError } from '../auth/suspension';
import { Injectable, Logger, type OnApplicationShutdown, type OnModuleInit } from '@nestjs/common';
import { Prisma, type PlayerProfile } from '@prisma/client';
import { randomInt } from 'node:crypto';
import type { DecodedIdToken } from 'firebase-admin/auth';
import { FirebaseService } from '../auth/firebase.service';
import type { AuthenticatedPlayer } from '../auth/auth.guard';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { Config } from '../config/config';
import { PUBLIC_CODE_PATTERN, type ProfilePatch } from './profile.dto';

const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const COUNTRY_CODES = new Set(
  ('AD AE AF AG AI AL AM AO AQ AR AS AT AU AW AX AZ BA BB BD BE BF BG BH BI BJ BL BM BN BO BQ BR BS BT BV BW BY BZ '
    + 'CA CC CD CF CG CH CI CK CL CM CN CO CR CU CV CW CX CY CZ DE DJ DK DM DO DZ EC EE EG EH ER ES ET FI FJ FK FM FO FR '
    + 'GA GB GD GE GF GG GH GI GL GM GN GP GQ GR GS GT GU GW GY HK HM HN HR HT HU ID IE IL IM IN IO IQ IR IS IT JE JM JO JP '
    + 'KE KG KH KI KM KN KP KR KW KY KZ LA LB LC LI LK LR LS LT LU LV LY MA MC MD ME MF MG MH MK ML MM MN MO MP MQ MR MS MT MU MV MW MX MY MZ '
    + 'NA NC NE NF NG NI NL NO NP NR NU NZ OM PA PE PF PG PH PK PL PM PN PR PS PT PW PY QA RE RO RS RU RW SA SB SC SD SE SG SH SI SJ SK SL SM SN SO SR SS ST SV SX SY SZ '
    + 'TC TD TF TG TH TJ TK TL TM TN TO TR TT TV TW TZ UA UG UM US UY UZ VA VC VE VG VI VN VU WF WS YE YT ZA ZM ZW').split(' '),
);
const publicProfile = {
  displayName: true, avatarId: true, country: true,
} satisfies Prisma.PlayerProfileSelect;
const privateProfile = {
  ...publicProfile, publicProfile: true, friendRequests: true, duelInvites: true,
  showOnlineStatus: true, showCountry: true, showPublicStats: true,
} satisfies Prisma.PlayerProfileSelect;

function publicCode(): string {
  return 'OS-' + Array.from({ length: 6 }, () => ALPHABET[randomInt(ALPHABET.length)]).join('');
}

function normalizeName(value: string | null): string | null {
  if (value === null) return null;
  const clean = value.normalize('NFC').trim();
  if (!clean) return null;
  if ([...clean].length > 24 || !/^[\p{L}\p{M}\p{N} ._'’-]+$/u.test(clean)) {
    throw new ApiError(400, 'INVALID_DISPLAY_NAME', 'The display name contains unsupported characters.');
  }
  return clean;
}

@Injectable()
export class PlayersService implements OnModuleInit, OnApplicationShutdown {
  private readonly logger = new Logger(PlayersService.name);
  private deletionTimer?: ReturnType<typeof setInterval>;
  private sweep?: Promise<void>;

  constructor(
    private readonly prisma: PrismaService, private readonly firebase: FirebaseService,
    private readonly redis: RedisService, private readonly config: Config,
  ) {}

  onModuleInit(): void {
    if (!this.config.enabled('FEATURE_ONLINE_AUTH')) return;
    this.deletionTimer = setInterval(() => {
      if (this.sweep) return;
      this.sweep = this.retryDeletions()
        .catch(() => this.logger.warn({ event: 'deletion_sweep_failed' }))
        .finally(() => { this.sweep = undefined; });
    }, 60_000);
    this.deletionTimer.unref();
  }

  async onApplicationShutdown(): Promise<void> {
    clearInterval(this.deletionTimer);
    await this.sweep;
  }

  async bootstrap(token: DecodedIdToken) {
    await this.redis.rate('bootstrap', token.uid, this.config.lookupRequestsPerMinute);
    const shape = { select: { player: { select: { id: true, deletingAt: true, publicCode: true, profile: { select: privateProfile } } } } } as const;
    for (let attempt = 0; attempt < 5; attempt += 1) {
      const existing = await this.prisma.playerIdentity.findUnique({ where: { firebaseUid: token.uid }, ...shape });
      if (existing) {
        if (existing.player.deletingAt) throw this.unavailable();
        const suspension = await this.prisma.playerSuspension.findFirst({
          where: { playerId: existing.player.id, ...activeSuspension() }, select: { endsAt: true },
        });
        if (suspension) throw suspendedError(suspension.endsAt);
        if (!existing.player.profile) {
          // OS-44: pre-profile accounts get the default public profile so friends and duels can resolve them.
          existing.player.profile = await this.prisma.playerProfile.upsert({
            where: { playerId: existing.player.id }, create: { playerId: existing.player.id }, update: {}, select: privateProfile,
          });
        }
        return this.format(existing.player, token.firebase.sign_in_provider === 'anonymous' ? 'anonymous' : 'linked');
      }
      try {
        const created = await this.prisma.player.create({
          data: {
            publicCode: publicCode(), identity: { create: { firebaseUid: token.uid } },
            profile: { create: {} }, settings: { create: {} }, progression: { create: {} },
          },
          select: { id: true, publicCode: true, profile: { select: privateProfile } },
        });
        return this.format(created, token.firebase.sign_in_provider === 'anonymous' ? 'anonymous' : 'linked');
      } catch (error) {
        if (!(error instanceof Prisma.PrismaClientKnownRequestError) || error.code !== 'P2002') throw error;
      }
    }
    throw new ApiError(503, 'PLAYER_UNAVAILABLE', 'The online profile could not be created.');
  }

  async me(player: AuthenticatedPlayer) {
    const row = await this.prisma.player.findFirst({
      where: { id: player.id, deletingAt: null },
      select: { id: true, publicCode: true, profile: { select: privateProfile } },
    });
    if (!row) throw this.unavailable();
    return this.format(row, player.accountState);
  }

  async update(player: AuthenticatedPlayer, patch: ProfilePatch) {
    const values: Prisma.PlayerProfileUpdateInput = {};
    if (patch.displayName !== undefined) values.displayName = normalizeName(patch.displayName);
    if (patch.country !== undefined) {
      if (patch.country !== null && !COUNTRY_CODES.has(patch.country)) {
        throw new ApiError(400, 'INVALID_COUNTRY', 'The country code is unsupported.');
      }
      values.country = patch.country;
    }
    if (patch.avatarId !== undefined) {
      if (patch.avatarId !== 'avatar_default' && !await this.prisma.playerEntitlement.findUnique({
        where: { playerId_entitlementId: { playerId: player.id, entitlementId: patch.avatarId } },
        select: { entitlementId: true },
      })) {
        throw new ApiError(403, 'AVATAR_LOCKED', 'This avatar is not available.');
      }
      values.avatarId = patch.avatarId;
    }
    for (const field of ['publicProfile', 'friendRequests', 'duelInvites'] as const) {
      if (patch[field] !== undefined) values[field] = patch[field];
    }
    const row = await this.prisma.playerProfile.updateMany({
      where: {
        playerId: player.id,
        player: {
          deletingAt: null,
          moderationActions: patch.publicProfile === true ? { none: { operation: 'HIDE_PROFILE' } } : undefined,
        },
      },
      data: values,
    });
    if (row.count !== 1 && patch.publicProfile === true) {
      throw new ApiError(403, 'PROFILE_RESTRICTED', 'This profile cannot be made public.');
    }
    if (row.count !== 1) throw this.unavailable();
    return this.me(player);
  }

  async lookup(player: AuthenticatedPlayer, code: string) {
    await this.redis.rate('profile-lookup', player.id, this.config.lookupRequestsPerMinute);
    const normalized = code.toUpperCase();
    if (!PUBLIC_CODE_PATTERN.test(normalized)) throw this.notFound();
    const row = await this.prisma.player.findFirst({
      where: {
        publicCode: normalized, deletingAt: null, profile: { publicProfile: true },
        issuedBlocks: { none: { blockedId: player.id } },
        receivedBlocks: { none: { blockerId: player.id } },
      },
      select: { id: true, publicCode: true, profile: { select: publicProfile } },
    });
    if (!row) throw this.notFound();
    return { id: row.id, publicCode: row.publicCode, ...row.profile };
  }

  async exportData(player: AuthenticatedPlayer) {
    await this.redis.rate('data-export', player.id, 2);
    const data = await this.prisma.player.findFirst({
      where: { id: player.id, deletingAt: null },
      select: {
        id: true, publicCode: true, createdAt: true, profile: true, settings: true, progression: true,
        credential: { select: { username: true, recoveryEmail: true, recoveryEmailVerifiedAt: true } },
        achievements: { take: 500, orderBy: { unlockedAt: 'desc' } },
        entitlements: { take: 500, orderBy: { earnedAt: 'desc' } },
        transactions: { take: 1000, orderBy: { createdAt: 'desc' } },
        competitiveScores: { take: 1000, orderBy: { acceptedAt: 'desc' } },
      },
    });
    if (!data) throw this.unavailable();
    return { schemaVersion: 1, exportedAt: new Date().toISOString(), data };
  }

  async deleteAccount(player: AuthenticatedPlayer): Promise<{ status: string }> {
    await this.prisma.$transaction([
      this.prisma.player.update({ where: { id: player.id }, data: { deletingAt: new Date() } }),
      this.prisma.playerProfile.updateMany({
        where: { playerId: player.id }, data: { publicProfile: false, friendRequests: false, duelInvites: false },
      }),
      this.prisma.auditLog.create({ data: { playerId: player.id, action: 'ACCOUNT_DELETION_REQUESTED' } }),
    ]);
    try {
      await this.finalizeDeletion(player.id, player.firebaseUid);
      return { status: 'deleted' };
    } catch {
      this.logger.warn({ event: 'account_deletion_deferred' });
      return { status: 'scheduled' };
    }
  }

  private async finalizeDeletion(id: string, uid: string): Promise<void> {
    await this.firebase.deleteIdentity(this.firebase.recoveryUid(id));
    await this.firebase.deleteIdentity(uid);
    await this.prisma.player.deleteMany({ where: { id, deletingAt: { not: null } } });
  }

  private async retryDeletions(): Promise<void> {
    const pending = await this.prisma.player.findMany({
      where: { deletingAt: { not: null }, identity: { isNot: null } },
      select: { id: true, identity: { select: { firebaseUid: true } } },
      orderBy: { deletingAt: 'asc' }, take: 20,
    });
    for (const row of pending) {
      if (!row.identity) continue;
      try { await this.finalizeDeletion(row.id, row.identity.firebaseUid); }
      catch { this.logger.warn({ event: 'account_deletion_retry_failed' }); }
    }
  }

  private format(
    row: { id: string; publicCode: string; profile: Pick<PlayerProfile, keyof typeof privateProfile> | null },
    accountState: AuthenticatedPlayer['accountState'],
  ) {
    return { id: row.id, publicCode: row.publicCode, accountState, ...row.profile };
  }

  private unavailable() { return new ApiError(403, 'PLAYER_UNAVAILABLE', 'The online player is unavailable.'); }
  private notFound() { return new ApiError(404, 'PLAYER_NOT_FOUND', 'The player was not found.'); }
}
