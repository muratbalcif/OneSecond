import { activeSuspension, suspendedError } from './suspension';
import { Injectable, Logger } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { randomInt } from 'node:crypto';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { Config } from '../config/config';
import type { AuthenticatedPlayer } from './auth.guard';
import { FirebaseService } from './firebase.service';
import {
  formatRecoveryCode, generateRecoveryCode, hashPassword, hashRecoveryCode,
  verifyRecoveryCode,
} from './password';
import { RecoveryEmailService } from './recovery-email.service';
import { assertPassword, normalizeUsername } from './username';

const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const privateProfile = {
  displayName: true, avatarId: true, country: true, publicProfile: true,
  friendRequests: true, duelInvites: true, showOnlineStatus: true, showCountry: true, showPublicStats: true,
} as const;

function publicCode(): string {
  return 'OS-' + Array.from({ length: 6 }, () => ALPHABET[randomInt(ALPHABET.length)]).join('');
}

function invalidCredentials(): never {
  throw new ApiError(401, 'INVALID_CREDENTIALS', 'Username or password is incorrect.');
}

@Injectable()
export class UsernameAuthService {
  private readonly logger = new Logger(UsernameAuthService.name);

  constructor(
    private readonly db: PrismaService,
    private readonly firebase: FirebaseService,
    private readonly redis: RedisService,
    private readonly config: Config,
    private readonly recoveryEmail: RecoveryEmailService,
  ) {}

  async register(input: { username: string; password: string }, authorization?: string, ip = 'unknown') {
    this.config.require('FEATURE_USERNAME_AUTH');
    await this.redis.rate('auth-register', ip, Math.min(10, this.config.lookupRequestsPerMinute));
    const { username, normalized } = normalizeUsername(input.username);
    const password = assertPassword(input.password);
    const passwordHash = await hashPassword(password);
    const recoveryPlain = generateRecoveryCode();
    const recoveryCodeHash = await hashRecoveryCode(recoveryPlain);

    let firebaseUid: string | undefined;
    let playerId: string | undefined;
    try {
      const guest = await this.optionalGuest(authorization);
      if (guest) {
        if (await this.db.playerCredential.findUnique({ where: { playerId: guest.id } })) {
          throw new ApiError(409, 'ACCOUNT_ALREADY_LINKED', 'This guest account already has credentials.');
        }
        firebaseUid = guest.firebaseUid;
        playerId = guest.id;
        await this.db.playerCredential.create({
          data: {
            playerId, username, normalizedUsername: normalized,
            passwordHash, recoveryCodeHash, lastLoginAt: new Date(),
          },
        });
        await this.ensureProfile(playerId);
      } else {
        firebaseUid = await this.firebase.createUser();
        for (let attempt = 0; attempt < 5; attempt += 1) {
          try {
            const created = await this.db.player.create({
              data: {
                publicCode: publicCode(),
                identity: { create: { firebaseUid: firebaseUid! } },
                profile: { create: {} },
                settings: { create: {} },
                progression: { create: {} },
                credential: {
                  create: {
                    username, normalizedUsername: normalized,
                    passwordHash, recoveryCodeHash, lastLoginAt: new Date(),
                  },
                },
              },
              select: { id: true },
            });
            playerId = created.id;
            break;
          } catch (error) {
            if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') {
              const target = String(error.meta?.target ?? '');
              if (target.includes('normalizedUsername')) {
                throw new ApiError(409, 'USERNAME_TAKEN', 'This username is already taken.');
              }
              continue;
            }
            throw error;
          }
        }
        if (!playerId) throw new ApiError(503, 'PLAYER_UNAVAILABLE', 'The online profile could not be created.');
      }
      const customToken = await this.firebase.createCustomToken(firebaseUid!, { tv: 0, username: normalized });
      const player = await this.publicPlayer(playerId!);
      await this.audit(playerId!, 'USERNAME_REGISTERED', { username: normalized });
      return {
        custom_token: customToken,
        recovery_code: formatRecoveryCode(recoveryPlain),
        player,
      };
    } catch (error) {
      if (firebaseUid && !playerId) {
        try { await this.firebase.deleteIdentity(firebaseUid); } catch { /* best effort */ }
      }
      throw error;
    }
  }

  async login(input: { username: string; password: string }, ip = 'unknown') {
    this.config.require('FEATURE_USERNAME_AUTH');
    await this.redis.rate('auth-login', ip, this.config.lookupRequestsPerMinute);
    const { normalized } = normalizeUsername(input.username);
    const password = assertPassword(input.password);
    const credential = await this.db.playerCredential.findUnique({
      where: { normalizedUsername: normalized },
      include: {
        player: {
          select: {
            id: true, deletingAt: true, publicCode: true, profile: { select: privateProfile },
            identity: { select: { firebaseUid: true } },
            suspensions: { where: activeSuspension(), select: { endsAt: true }, take: 1 },
          },
        },
      },
    });
    if (!credential?.player.identity || credential.player.deletingAt) invalidCredentials();
    const current = await this.recoveryEmail.checkPassword(credential, password);
    if (!current) invalidCredentials();
    // Checked after the password so suspension status is not disclosed to someone without the credentials.
    const suspension = credential.player.suspensions[0];
    if (suspension) throw suspendedError(suspension.endsAt);
    await this.db.playerCredential.update({
      where: { id: credential.id },
      data: { lastLoginAt: new Date() },
    });
    const customToken = await this.firebase.createCustomToken(credential.player.identity.firebaseUid, {
      tv: current.tokenVersion,
      username: credential.normalizedUsername,
    });
    await this.audit(credential.playerId, 'USERNAME_LOGIN', {});
    return {
      custom_token: customToken,
      player: this.format(credential.player, 'linked', credential.username),
    };
  }

  async guestUpgrade(player: AuthenticatedPlayer, input: { username: string; password: string }) {
    this.config.require('FEATURE_USERNAME_AUTH');
    this.config.require('FEATURE_GUEST_ACCOUNT_UPGRADE');
    if (player.accountState !== 'anonymous') {
      throw new ApiError(409, 'ACCOUNT_ALREADY_LINKED', 'This account already has credentials.');
    }
    const existing = await this.db.playerCredential.findUnique({ where: { playerId: player.id } });
    if (existing) {
      throw new ApiError(409, 'ACCOUNT_ALREADY_LINKED', 'This account already has credentials.');
    }
    const { username, normalized } = normalizeUsername(input.username);
    const password = assertPassword(input.password);
    const passwordHash = await hashPassword(password);
    const recoveryPlain = generateRecoveryCode();
    const recoveryCodeHash = await hashRecoveryCode(recoveryPlain);
    try {
      await this.db.playerCredential.create({
        data: {
          playerId: player.id, username, normalizedUsername: normalized,
          passwordHash, recoveryCodeHash, lastLoginAt: new Date(),
        },
      });
    } catch (error) {
      if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') {
        throw new ApiError(409, 'USERNAME_TAKEN', 'This username is already taken.');
      }
      throw error;
    }
    await this.ensureProfile(player.id);
    const customToken = await this.firebase.createCustomToken(player.firebaseUid, { tv: 0, username: normalized });
    await this.audit(player.id, 'GUEST_UPGRADED', { username: normalized });
    return {
      custom_token: customToken,
      recovery_code: formatRecoveryCode(recoveryPlain),
      player: await this.publicPlayer(player.id),
    };
  }

  async changePassword(player: AuthenticatedPlayer, input: { current_password: string; new_password: string }) {
    this.config.require('FEATURE_USERNAME_AUTH');
    const credential = await this.requireCredential(player.id);
    if (!await this.recoveryEmail.checkPassword(credential, assertPassword(input.current_password))) {
      invalidCredentials();
    }
    const newPassword = assertPassword(input.new_password);
    const passwordHash = await hashPassword(newPassword);
    await this.recoveryEmail.syncPassword(credential, newPassword);
    const updated = await this.db.playerCredential.update({
      where: { playerId: player.id },
      data: {
        passwordHash,
        passwordChangedAt: new Date(),
        tokenVersion: { increment: 1 },
      },
    });
    await this.firebase.revokeSessions(player.firebaseUid);
    const customToken = await this.firebase.createCustomToken(player.firebaseUid, {
      tv: updated.tokenVersion,
      username: updated.normalizedUsername,
    });
    await this.audit(player.id, 'PASSWORD_CHANGED', {});
    return { custom_token: customToken, player: await this.publicPlayer(player.id) };
  }

  async resetPassword(input: { username: string; recovery_code: string; new_password: string }, ip = 'unknown') {
    this.config.require('FEATURE_USERNAME_AUTH');
    this.config.require('FEATURE_ACCOUNT_RECOVERY');
    await this.redis.rate('auth-recovery', ip, Math.min(8, this.config.lookupRequestsPerMinute));
    const { normalized } = normalizeUsername(input.username);
    const credential = await this.db.playerCredential.findUnique({
      where: { normalizedUsername: normalized },
      include: { player: { select: { id: true, deletingAt: true, identity: { select: { firebaseUid: true } } } } },
    });
    if (!credential?.player.identity || credential.player.deletingAt) invalidCredentials();
    if (!await verifyRecoveryCode(credential.recoveryCodeHash, input.recovery_code)) invalidCredentials();
    const newPassword = assertPassword(input.new_password);
    const passwordHash = await hashPassword(newPassword);
    await this.recoveryEmail.syncPassword(credential, newPassword);
    const recoveryPlain = generateRecoveryCode();
    const recoveryCodeHash = await hashRecoveryCode(recoveryPlain);
    const updated = await this.db.playerCredential.update({
      where: { id: credential.id },
      data: {
        passwordHash,
        recoveryCodeHash,
        passwordChangedAt: new Date(),
        tokenVersion: { increment: 1 },
        lastLoginAt: new Date(),
      },
    });
    await this.firebase.revokeSessions(credential.player.identity.firebaseUid);
    const customToken = await this.firebase.createCustomToken(credential.player.identity.firebaseUid, {
      tv: updated.tokenVersion,
      username: updated.normalizedUsername,
    });
    await this.audit(credential.playerId, 'PASSWORD_RECOVERED', {});
    return {
      custom_token: customToken,
      recovery_code: formatRecoveryCode(recoveryPlain),
      player: await this.publicPlayer(credential.playerId),
    };
  }

  async regenerateRecovery(player: AuthenticatedPlayer, input: { password: string }) {
    this.config.require('FEATURE_USERNAME_AUTH');
    this.config.require('FEATURE_ACCOUNT_RECOVERY');
    const credential = await this.requireCredential(player.id);
    if (!await this.recoveryEmail.checkPassword(credential, assertPassword(input.password))) {
      invalidCredentials();
    }
    const recoveryPlain = generateRecoveryCode();
    await this.db.playerCredential.update({
      where: { playerId: player.id },
      data: { recoveryCodeHash: await hashRecoveryCode(recoveryPlain) },
    });
    await this.audit(player.id, 'RECOVERY_CODE_REGENERATED', {});
    return { recovery_code: formatRecoveryCode(recoveryPlain) };
  }

  async logoutAll(player: AuthenticatedPlayer, input: { password: string }) {
    this.config.require('FEATURE_USERNAME_AUTH');
    const credential = await this.requireCredential(player.id);
    if (!await this.recoveryEmail.checkPassword(credential, assertPassword(input.password))) {
      invalidCredentials();
    }
    await this.db.playerCredential.update({
      where: { playerId: player.id },
      data: { tokenVersion: { increment: 1 } },
    });
    await this.firebase.revokeSessions(player.firebaseUid);
    await this.audit(player.id, 'LOGOUT_ALL_DEVICES', {});
    return { status: 'revoked' };
  }

  async me(player: AuthenticatedPlayer) {
    this.config.require('FEATURE_ONLINE_AUTH');
    const row = await this.db.player.findFirst({
      where: { id: player.id, deletingAt: null },
      select: {
        id: true, publicCode: true, profile: { select: privateProfile },
        credential: { select: { username: true, lastLoginAt: true, passwordChangedAt: true, recoveryEmail: true, recoveryEmailVerifiedAt: true } },
        rankedRating: { select: { ratingPoints: true, league: true, totalMatches: true } },
        currencyWallet: { select: { balance: true } },
        progression: { select: { revision: true, snapshot: true } },
      },
    });
    if (!row) throw new ApiError(403, 'PLAYER_UNAVAILABLE', 'The online player is unavailable.');
    return {
      ...this.format(row, row.credential ? 'linked' : player.accountState, row.credential?.username),
      has_password: Boolean(row.credential),
      username: row.credential?.username ?? null,
      password_changed_at: row.credential?.passwordChangedAt ?? null,
      last_login_at: row.credential?.lastLoginAt ?? null,
      recovery_email: row.credential?.recoveryEmail ?? null,
      recovery_email_verified: Boolean(row.credential?.recoveryEmailVerifiedAt),
      ranked: row.rankedRating,
      wallet_balance: row.currencyWallet?.balance ?? null,
      sync_revision: row.progression?.revision ?? 0,
      progression_snapshot: row.progression?.snapshot ?? {},
    };
  }

  private async optionalGuest(authorization?: string): Promise<AuthenticatedPlayer | null> {
    if (!authorization) return null;
    try {
      const token = await this.firebase.verify(authorization);
      const identity = await this.db.playerIdentity.findUnique({
        where: { firebaseUid: token.uid },
        select: { playerId: true, player: { select: { deletingAt: true } } },
      });
      if (!identity || identity.player.deletingAt) return null;
      if (token.firebase.sign_in_provider !== 'anonymous') return null;
      return {
        id: identity.playerId,
        firebaseUid: token.uid,
        admin: token.admin === true,
        accountState: 'anonymous',
      };
    } catch {
      return null;
    }
  }

  private async requireCredential(playerId: string) {
    const credential = await this.db.playerCredential.findUnique({ where: { playerId } });
    if (!credential) throw new ApiError(404, 'CREDENTIAL_NOT_FOUND', 'Username credentials are not set.');
    return credential;
  }

  /** OS-44: an upgraded guest keeps its player id, public code and friendships; it must also have a social profile. */
  private async ensureProfile(playerId: string) {
    await this.db.playerProfile.upsert({ where: { playerId }, create: { playerId }, update: {} });
  }

  private async publicPlayer(playerId: string) {
    const row = await this.db.player.findFirst({
      where: { id: playerId, deletingAt: null },
      select: {
        id: true, publicCode: true, profile: { select: privateProfile },
        credential: { select: { username: true } },
      },
    });
    if (!row) throw new ApiError(403, 'PLAYER_UNAVAILABLE', 'The online player is unavailable.');
    return this.format(row, row.credential ? 'linked' : 'anonymous', row.credential?.username);
  }

  private format(
    row: { id: string; publicCode: string; profile: Record<string, unknown> | null },
    accountState: AuthenticatedPlayer['accountState'],
    username?: string | null,
  ) {
    return {
      id: row.id,
      publicCode: row.publicCode,
      accountState,
      username: username ?? null,
      has_password: Boolean(username),
      ...row.profile,
    };
  }

  private async audit(playerId: string, action: string, _detail: Record<string, unknown>) {
    try {
      await this.db.auditLog.create({ data: { playerId, action: action.slice(0, 64) } });
    } catch (error) {
      this.logger.warn({ event: 'auth_audit_failed', error: String(error) });
    }
  }
}
