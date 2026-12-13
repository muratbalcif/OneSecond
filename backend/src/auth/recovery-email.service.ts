import { Injectable, Logger } from '@nestjs/common';
import type { PlayerCredential } from '@prisma/client';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { Config } from '../config/config';
import type { AuthenticatedPlayer } from './auth.guard';
import { FirebaseService } from './firebase.service';
import { hashPassword, verifyPassword } from './password';
import { normalizeUsername } from './username';

export type MailLanguage = 'en' | 'tr';

const HOUR = 3600;

/**
 * Optional recovery address. Firebase sends the links and hosts the pages. Once an address is
 * verified, Firebase's copy of the password decides sign-ins, because a reset happens there first;
 * every password change on our side is written to Firebase too.
 */
@Injectable()
export class RecoveryEmailService {
  private readonly logger = new Logger(RecoveryEmailService.name);

  constructor(
    private readonly db: PrismaService,
    private readonly redis: RedisService,
    private readonly config: Config,
    private readonly firebase: FirebaseService,
  ) {}

  /** Replaces any previous address; resets stay off until the new one is verified. */
  async start(player: AuthenticatedPlayer, input: { password: string; email: string; language: MailLanguage }) {
    await this.authorize(player, input.password);
    const email = input.email.toLowerCase();
    await this.redis.rate('recovery-email-player', player.id, 5, HOUR);
    await this.redis.rate('recovery-email-address', email, 5, HOUR);
    await this.firebase.claimRecoveryEmail(player.id, email);
    // Saved as unverified first: if Firebase fails below, sign-in still uses our own password.
    await this.save(player.id, email, null);
    await this.firebase.startRecoveryEmail(player.id, email, input.password, input.language);
    return { recovery_email: email, recovery_email_verified: false };
  }

  /** Called when the player returns from the link in the email. */
  async verify(player: AuthenticatedPlayer) {
    this.requireEnabled();
    await this.redis.rate('recovery-email-verify', player.id, 20);
    const credential = await this.credential(player.id);
    if (!await this.isVerified(credential)) {
      throw new ApiError(409, 'EMAIL_NOT_VERIFIED', 'The email is not verified yet.');
    }
    return { recovery_email: credential.recoveryEmail, recovery_email_verified: true };
  }

  async remove(player: AuthenticatedPlayer, input: { password: string }) {
    await this.authorize(player, input.password);
    await this.save(player.id, null, null);
    await this.firebase.deleteIdentity(this.firebase.recoveryUid(player.id));
    await this.audit(player.id, 'RECOVERY_EMAIL_REMOVED');
    return { recovery_email: null, recovery_email_verified: false };
  }

  /** Same answer for every username, sent before the lookup, so it does not reveal who has an email. */
  async requestReset(input: { username: string; language: MailLanguage }, ip: string) {
    this.requireEnabled();
    await this.redis.rate('recovery-reset-ip', ip, Math.min(8, this.config.lookupRequestsPerMinute));
    const { normalized } = normalizeUsername(input.username);
    await this.redis.rate('recovery-reset-username', normalized, 5, HOUR);
    void this.sendReset(normalized, input.language).catch((error: unknown) => {
      this.logger.error({ event: 'recovery_email_failed', type: error instanceof ApiError ? error.code : 'ERROR' });
    });
    return { status: 'accepted' };
  }

  /** The current credential when the password is right, otherwise null. Takes over a password reset by email. */
  async checkPassword<T extends PlayerCredential>(credential: T, password: string): Promise<T | null> {
    const local = await verifyPassword(credential.passwordHash, password);
    if (!this.config.enabled('FEATURE_RECOVERY_EMAIL') || !credential.recoveryEmail || !credential.recoveryEmailVerifiedAt) {
      return local ? credential : null;
    }
    const session = await this.firebase.passwordSignIn(credential.recoveryEmail, password);
    if (session?.uid !== this.firebase.recoveryUid(credential.playerId)) {
      // The Firebase user was deleted outside the game: our own password is all that is left.
      if (!local || await this.firebase.recoveryUser(credential.playerId)) return null;
      await this.save(credential.playerId, null, null);
      return { ...credential, recoveryEmail: null, recoveryEmailVerifiedAt: null };
    }
    if (local) return credential;
    const identity = await this.db.playerIdentity.findUnique({ where: { playerId: credential.playerId } });
    const data = { passwordHash: await hashPassword(password), passwordChangedAt: new Date() };
    const updated = await this.db.playerCredential.update({
      where: { id: credential.id }, data: { ...data, tokenVersion: { increment: 1 } }, select: { tokenVersion: true },
    });
    if (identity) await this.firebase.revokeSessions(identity.firebaseUid);
    await this.audit(credential.playerId, 'PASSWORD_RECOVERED');
    return { ...credential, ...data, tokenVersion: updated.tokenVersion };
  }

  /** Call before storing a new password, also while the feature is off, so the old one never works again. */
  async syncPassword(credential: PlayerCredential, password: string): Promise<void> {
    if (credential.recoveryEmail) await this.firebase.setRecoveryPassword(credential.playerId, password);
  }

  private async sendReset(normalizedUsername: string, language: MailLanguage): Promise<void> {
    const credential = await this.db.playerCredential.findFirst({
      where: { normalizedUsername, player: { deletingAt: null } },
    });
    if (!credential?.recoveryEmail || !await this.isVerified(credential)) return;
    await this.firebase.sendPasswordReset(credential.recoveryEmail, language);
  }

  /** Also picks up a link that was opened without returning to the game. */
  private async isVerified(credential: PlayerCredential): Promise<boolean> {
    if (!credential.recoveryEmail) return false;
    if (credential.recoveryEmailVerifiedAt) return true;
    const user = await this.firebase.recoveryUser(credential.playerId);
    if (!user?.emailVerified || user.email !== credential.recoveryEmail) return false;
    await this.save(credential.playerId, credential.recoveryEmail, new Date());
    await this.audit(credential.playerId, 'RECOVERY_EMAIL_VERIFIED');
    return true;
  }

  private requireEnabled(): void {
    this.config.require('FEATURE_USERNAME_AUTH');
    this.config.require('FEATURE_ACCOUNT_RECOVERY');
    this.config.require('FEATURE_RECOVERY_EMAIL');
  }

  private async authorize(player: AuthenticatedPlayer, password: string): Promise<void> {
    this.requireEnabled();
    await this.redis.rate('recovery-email-password', player.id, 10);
    if (!await this.checkPassword(await this.credential(player.id), password)) {
      // 403: the session is fine, so the client must not refresh its token and retry as it does on 401.
      throw new ApiError(403, 'INVALID_CREDENTIALS', 'The password is incorrect.');
    }
  }

  private async credential(playerId: string): Promise<PlayerCredential> {
    const credential = await this.db.playerCredential.findUnique({ where: { playerId } });
    if (!credential) throw new ApiError(404, 'CREDENTIAL_NOT_FOUND', 'Username credentials are not set.');
    return credential;
  }

  private async save(playerId: string, recoveryEmail: string | null, recoveryEmailVerifiedAt: Date | null) {
    await this.db.playerCredential.update({ where: { playerId }, data: { recoveryEmail, recoveryEmailVerifiedAt } });
  }

  private async audit(playerId: string, action: string): Promise<void> {
    await this.db.auditLog.create({ data: { playerId, action } });
  }
}
