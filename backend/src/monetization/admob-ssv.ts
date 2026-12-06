import { createVerify } from 'node:crypto';
import { ApiError } from '../common/http';

/** Google's rotating public keys for AdMob rewarded server-side verification. */
export const ADMOB_KEYS_URL = 'https://www.gstatic.com/admob/reward/verifier-keys.json';

/** Server-authoritative payouts; the AdMob console reward item is ignored. Mirrors data/monetization/reward_config.tres. */
export const AD_REWARD_RULES: Record<string, { amount: number; perDay: number }> = {
  shop_bonus: { amount: 25, perDay: 5 },
  daily_bonus: { amount: 50, perDay: 1 },
};
/** Combined daily cap for currency rewards (shop + daily bonus). */
export const CURRENCY_REWARDS_PER_DAY = 5;
/** AdMob retries failed callbacks for a while; older signed callbacks are refused. */
export const SSV_MAX_AGE_MS = 3 * 24 * 60 * 60 * 1000;

export interface SsvCallback {
  message: string;
  adUnit: string;
  customData: string;
  keyId: string;
  signature: string;
  timestampMs: number;
  transactionId: string;
  userId: string;
}

/** Splits the raw query: Google signs everything before `&signature=`; signature and key_id come last. */
export function parseSsvQuery(rawQuery: string): SsvCallback {
  const query = rawQuery.startsWith('?') ? rawQuery.slice(1) : rawQuery;
  const cut = query.indexOf('&signature=');
  if (cut <= 0) throw new ApiError(400, 'SSV_MALFORMED', 'The SSV callback has no signature.');
  const params = new URLSearchParams(query);
  const field = (name: string) => params.get(name) ?? '';
  const callback: SsvCallback = {
    message: query.slice(0, cut),
    adUnit: field('ad_unit'),
    customData: field('custom_data'),
    keyId: field('key_id'),
    signature: field('signature'),
    timestampMs: Number(field('timestamp')),
    transactionId: field('transaction_id'),
    userId: field('user_id'),
  };
  if (!/^\d{1,20}$/.test(callback.keyId) || !callback.signature || !/^[A-Za-z0-9_\-=+/]{1,128}$/.test(callback.transactionId)
      || !Number.isFinite(callback.timestampMs)) {
    throw new ApiError(400, 'SSV_MALFORMED', 'The SSV callback is missing required fields.');
  }
  return callback;
}

/** ECDSA P-256 / SHA-256, DER signature in URL-safe base64. */
export function verifySsvSignature(message: string, signature: string, publicKeyPem: string): boolean {
  try {
    const verifier = createVerify('SHA256');
    verifier.update(message);
    return verifier.verify(publicKeyPem, Buffer.from(signature, 'base64url'));
  } catch {
    return false;
  }
}

/** custom_data is set by the client as `v1|<reward_type>|<request_id>`. */
export function parseRewardCustomData(customData: string): { rewardType: string; requestId: string } {
  const match = /^v1\|([a-z_]{3,32})\|([A-Za-z0-9_:-]{8,128})$/.exec(customData);
  const rewardType = match?.[1] ?? '';
  const requestId = match?.[2] ?? '';
  if (!AD_REWARD_RULES[rewardType] || !requestId) {
    throw new ApiError(400, 'SSV_INVALID_CUSTOM_DATA', 'The reward request is not recognised.');
  }
  return { rewardType, requestId };
}

type KeyFetcher = () => Promise<{ keys?: Array<{ keyId?: number | string; pem?: string }> }>;

/** Caches Google's verifier keys; an unknown key id forces one refresh (rotation), at most once a minute. */
export class AdMobKeyCache {
  private keys = new Map<string, string>();
  private fetchedAt = 0;

  constructor(
    private readonly fetcher: KeyFetcher = async () => {
      const response = await fetch(ADMOB_KEYS_URL, { signal: AbortSignal.timeout(5000) });
      if (!response.ok) throw new Error(`verifier keys HTTP ${response.status}`);
      return response.json() as Promise<{ keys?: Array<{ keyId?: number | string; pem?: string }> }>;
    },
    private readonly ttlMs = 24 * 60 * 60 * 1000,
    private readonly now: () => number = Date.now,
  ) {}

  async key(keyId: string): Promise<string | undefined> {
    const stale = this.now() - this.fetchedAt > this.ttlMs;
    const missing = !this.keys.has(keyId) && this.now() - this.fetchedAt > 60_000;
    if (stale || missing) await this.refresh();
    return this.keys.get(keyId);
  }

  private async refresh(): Promise<void> {
    try {
      const payload = await this.fetcher();
      const next = new Map<string, string>();
      for (const entry of payload.keys ?? []) {
        if (entry.keyId !== undefined && typeof entry.pem === 'string') next.set(String(entry.keyId), entry.pem);
      }
      if (next.size > 0) this.keys = next;
    } finally {
      this.fetchedAt = this.now();
    }
  }
}

export function utcDayStart(date: Date): Date {
  return new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
}
