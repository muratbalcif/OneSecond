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
    try {
      return await this.auth.verifyIdToken(match[1], true);
    } catch {
      throw new ApiError(401, 'INVALID_TOKEN', 'The Firebase session is invalid or expired.');
    }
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

  async onApplicationShutdown(): Promise<void> {
    if (this.app) await deleteApp(this.app);
  }
}
