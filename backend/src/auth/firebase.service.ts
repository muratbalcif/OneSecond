import { Injectable, type OnApplicationShutdown } from '@nestjs/common';
import { readFileSync } from 'node:fs';
import {
  applicationDefault, cert, deleteApp, initializeApp, type App, type ServiceAccount,
} from 'firebase-admin/app';
import { getAuth, type Auth, type DecodedIdToken } from 'firebase-admin/auth';
import { ApiError } from '../common/http';
import { Config } from '../config/config';

@Injectable()
export class FirebaseService implements OnApplicationShutdown {
  private readonly app?: App;
  private readonly auth?: Auth;

  constructor(private readonly config: Config) {
    if (!config.enabled('FEATURE_ONLINE_AUTH')) return;
    let credential = applicationDefault();
    if (config.firebaseServiceAccountPath) {
      try {
        const value = JSON.parse(readFileSync(config.firebaseServiceAccountPath, 'utf8')) as ServiceAccount
          & { project_id?: string };
        if ((value.projectId ?? value.project_id) !== config.firebaseProjectId) {
          throw new Error('Firebase project mismatch');
        }
        credential = cert(value);
      } catch {
        throw new Error('FIREBASE_SERVICE_ACCOUNT_PATH is invalid or does not match the configured project');
      }
    }
    this.app = initializeApp({ credential, projectId: config.firebaseProjectId });
    this.auth = getAuth(this.app);
  }

  async verify(authorization?: string): Promise<DecodedIdToken> {
    this.config.require('FEATURE_ONLINE_AUTH');
    const match = /^Bearer ([A-Za-z0-9._-]{20,8192})$/i.exec(authorization ?? '');
    if (!this.auth || !match?.[1]) {
      throw new ApiError(401, 'AUTH_REQUIRED', 'A Firebase ID token is required.');
    }
    let token: DecodedIdToken;
    try {
      token = await this.auth.verifyIdToken(match[1], true);
    } catch {
      throw new ApiError(401, 'INVALID_TOKEN', 'The Firebase session is invalid or expired.');
    }
    // Firebase passwords exist only for recovery emails; players always sign in through our own endpoints.
    if (token.firebase.sign_in_provider === 'password') {
      throw new ApiError(401, 'INVALID_TOKEN', 'The Firebase session is invalid or expired.');
    }
    return token;
  }

  async createUser(): Promise<string> {
    if (!this.auth) throw new Error('Firebase authentication unavailable');
    const user = await this.auth.createUser({});
    return user.uid;
  }

  async createCustomToken(uid: string, claims: Record<string, string | number | boolean> = {}): Promise<string> {
    if (!this.auth) throw new Error('Firebase authentication unavailable');
    return this.auth.createCustomToken(uid, claims);
  }

  async revokeSessions(uid: string): Promise<void> {
    if (!this.auth) throw new Error('Firebase authentication unavailable');
    await this.auth.revokeRefreshTokens(uid);
  }

  async deleteIdentity(uid: string): Promise<void> {
    if (!this.auth) throw new Error('Firebase authentication unavailable');
    try {
      await this.auth.revokeRefreshTokens(uid);
      await this.auth.deleteUser(uid);
    } catch (error) {
      if ((error as { code?: string }).code !== 'auth/user-not-found') throw error;
    }
  }

  /**
   * Each recovery address lives on its own Firebase user, never on the player's identity, so a
   * Firebase password cannot open the player's session directly.
   */
  recoveryUid(playerId: string): string {
    return `recovery_${playerId}`;
  }

  /** Frees an address held by someone who never verified it; a verified owner keeps it. */
  async claimRecoveryEmail(playerId: string, email: string): Promise<void> {
    const owner = await this.lookup(() => this.admin().getUserByEmail(email));
    if (!owner || owner.uid === this.recoveryUid(playerId)) return;
    if (owner.emailVerified || !owner.uid.startsWith('recovery_')) {
      throw new ApiError(409, 'EMAIL_IN_USE', 'This email is already in use.');
    }
    await this.deleteIdentity(owner.uid);
  }

  /** Stores the address as unverified and emails Firebase's verification link to it. */
  async startRecoveryEmail(playerId: string, email: string, password: string, language: string): Promise<void> {
    const uid = this.recoveryUid(playerId);
    const values = { email, password, emailVerified: false };
    if (await this.recoveryUser(playerId)) await this.admin().updateUser(uid, values);
    else await this.admin().createUser({ uid, ...values });
    const session = await this.passwordSignIn(email, password);
    if (!session) throw new ApiError(503, 'EMAIL_UNAVAILABLE', 'The email could not be sent.');
    await this.sendMail({ requestType: 'VERIFY_EMAIL', idToken: session.idToken }, language);
  }

  async sendPasswordReset(email: string, language: string): Promise<void> {
    await this.sendMail({ requestType: 'PASSWORD_RESET', email }, language);
  }

  async recoveryUser(playerId: string): Promise<{ email?: string; emailVerified: boolean } | null> {
    return this.lookup(() => this.admin().getUser(this.recoveryUid(playerId)));
  }

  async setRecoveryPassword(playerId: string, password: string): Promise<void> {
    await this.lookup(() => this.admin().updateUser(this.recoveryUid(playerId), { password }));
  }

  /** The signed-in Firebase user, or null when the email and password do not match. */
  async passwordSignIn(email: string, password: string): Promise<{ uid: string; idToken: string } | null> {
    const { ok, body } = await this.identityToolkit('signInWithPassword', { email, password, returnSecureToken: true });
    if (ok && typeof body.localId === 'string' && typeof body.idToken === 'string') {
      return { uid: body.localId, idToken: body.idToken };
    }
    const message = String((body.error as { message?: unknown } | undefined)?.message ?? '');
    if (/^(INVALID_LOGIN_CREDENTIALS|INVALID_PASSWORD|EMAIL_NOT_FOUND|USER_DISABLED)/.test(message)) return null;
    if (message.startsWith('TOO_MANY_ATTEMPTS')) throw new ApiError(429, 'RATE_LIMITED', 'Too many requests.');
    throw new ApiError(503, 'SERVICE_UNAVAILABLE', 'The service is temporarily unavailable.');
  }

  private async sendMail(payload: Record<string, unknown>, language: string): Promise<void> {
    const { ok } = await this.identityToolkit('sendOobCode', payload, language);
    if (!ok) throw new ApiError(503, 'EMAIL_UNAVAILABLE', 'The email could not be sent.');
  }

  private async identityToolkit(action: string, payload: Record<string, unknown>, language?: string) {
    const emulator = process.env.FIREBASE_AUTH_EMULATOR_HOST;
    const origin = emulator ? `http://${emulator}/identitytoolkit.googleapis.com` : 'https://identitytoolkit.googleapis.com';
    try {
      const response = await fetch(`${origin}/v1/accounts:${action}?key=${encodeURIComponent(this.config.firebaseWebApiKey)}`, {
        method: 'POST',
        redirect: 'error',
        headers: { 'Content-Type': 'application/json', ...(language ? { 'X-Firebase-Locale': language } : {}) },
        body: JSON.stringify(payload),
        signal: AbortSignal.timeout(8000),
      });
      return { ok: response.ok, body: await response.json() as Record<string, unknown> };
    } catch {
      throw new ApiError(503, 'SERVICE_UNAVAILABLE', 'The service is temporarily unavailable.');
    }
  }

  private admin(): Auth {
    if (!this.auth) throw new Error('Firebase authentication unavailable');
    return this.auth;
  }

  private async lookup<T>(run: () => Promise<T>): Promise<T | null> {
    try {
      return await run();
    } catch (error) {
      if ((error as { code?: string }).code === 'auth/user-not-found') return null;
      throw error;
    }
  }

  async onApplicationShutdown(): Promise<void> {
    if (this.app) await deleteApp(this.app);
  }
}
