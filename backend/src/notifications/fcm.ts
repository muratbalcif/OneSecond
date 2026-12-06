import type { Category } from './catalog';

/** Push transport. Tokens never leave this boundary in logs or errors. */
export interface PushMessage {
  tokens: string[];
  title: string;
  body: string;
  category: Category;
  data: Record<string, string>;
  ttlSeconds: number;
  collapseKey: string;
  badge?: number;
}

export type PushErrorClass = 'UNREGISTERED' | 'INVALID_ARGUMENT' | 'QUOTA_EXCEEDED' | 'UNAVAILABLE' | 'INTERNAL' | 'SENDER_ID_MISMATCH' | 'UNKNOWN';

export interface PushResult {
  configured: boolean;
  successCount: number;
  /** One entry per token, same order as the request; null = success. */
  errors: (PushErrorClass | null)[];
}

export interface PushProvider {
  send(message: PushMessage): Promise<PushResult>;
}

/** Maps firebase-admin messaging error codes to the OS-40 classes. */
export function classifyFcmError(code: string | undefined): PushErrorClass {
  switch (code) {
    case 'messaging/registration-token-not-registered':
    case 'messaging/unregistered':
      return 'UNREGISTERED';
    case 'messaging/invalid-registration-token':
    case 'messaging/invalid-argument':
    case 'messaging/invalid-recipient':
      return 'INVALID_ARGUMENT';
    case 'messaging/mismatched-credential':
    case 'messaging/sender-id-mismatch':
      return 'SENDER_ID_MISMATCH';
    case 'messaging/message-rate-exceeded':
    case 'messaging/device-message-rate-exceeded':
    case 'messaging/topics-message-rate-exceeded':
    case 'messaging/quota-exceeded':
      return 'QUOTA_EXCEEDED';
    case 'messaging/server-unavailable':
    case 'messaging/unavailable':
      return 'UNAVAILABLE';
    case 'messaging/internal-error':
    case 'messaging/unknown-error':
      return 'INTERNAL';
    default:
      return 'UNKNOWN';
  }
}

/** Token-level errors that mean "drop this token"; the rest are retryable or message-level. */
export function isDeadToken(error: PushErrorClass | null): boolean {
  return error === 'UNREGISTERED' || error === 'INVALID_ARGUMENT' || error === 'SENDER_ID_MISMATCH';
}

export function isRetryable(error: PushErrorClass | null): boolean {
  return error === 'QUOTA_EXCEEDED' || error === 'UNAVAILABLE' || error === 'INTERNAL';
}

/**
 * FCM HTTP v1 through the firebase-admin app that FirebaseService already initialises for auth (no legacy server
 * key). Without an initialised app the result is `configured:false` and the worker marks rows BLOCKED.
 */
export class FirebaseMessagingProvider implements PushProvider {
  async send(message: PushMessage): Promise<PushResult> {
    const { getApps } = await import('firebase-admin/app');
    if (!getApps().length) return { configured: false, successCount: 0, errors: [] };
    const { getMessaging } = await import('firebase-admin/messaging');
    const response = await getMessaging().sendEachForMulticast({
      tokens: message.tokens,
      notification: { title: message.title, body: message.body },
      data: message.data,
      android: {
        ttl: message.ttlSeconds * 1000,
        collapseKey: message.collapseKey,
        priority: message.category === 'duels' || message.category === 'social' ? 'high' : 'normal',
        notification: { channelId: message.category, tag: message.collapseKey },
      },
      apns: {
        headers: {
          'apns-expiration': String(Math.floor(Date.now() / 1000) + message.ttlSeconds),
          'apns-collapse-id': message.collapseKey.slice(0, 64),
          'apns-priority': message.category === 'duels' || message.category === 'social' ? '10' : '5',
        },
        payload: { aps: { sound: 'default', 'thread-id': message.category, ...(message.badge !== undefined ? { badge: message.badge } : {}) } },
      },
    });
    return {
      configured: true,
      successCount: response.successCount,
      errors: response.responses.map((entry) => (entry.success ? null : classifyFcmError(entry.error?.code))),
    };
  }
}

/** Deterministic provider for tests and load runs: never contacts FCM or real devices. */
export class MockPushProvider implements PushProvider {
  readonly sent: PushMessage[] = [];
  constructor(private readonly behaviour: (token: string, index: number) => PushErrorClass | null = () => null) {}

  async send(message: PushMessage): Promise<PushResult> {
    this.sent.push(message);
    const errors = message.tokens.map((token, index) => this.behaviour(token, index));
    return { configured: true, successCount: errors.filter((e) => e === null).length, errors };
  }
}
