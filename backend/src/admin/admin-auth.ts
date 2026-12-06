import { createHash, createHmac, timingSafeEqual } from 'node:crypto';
import { ROLES, type Role } from './permissions';

/**
 * OS-43A server-to-server signing (MZG Studio admin gateway → Reflex Rush).
 *
 * canonical = "RRADMIN1\n{timestamp}\n{nonce}\n{METHOD}\n{path with query}\n{sha256(raw body) hex}\n{actor id}\n{role}"
 * signature = hex(HMAC-SHA256(secret, canonical))
 *
 * Headers: X-Admin-Key-Id, X-Admin-Timestamp (unix seconds), X-Admin-Nonce, X-Admin-Actor, X-Admin-Role, X-Admin-Signature.
 * Separate from PURCHASE_GRANT_SECRET by design.
 */
export const SIGNATURE_VERSION = 'RRADMIN1';
export const MAX_CLOCK_SKEW_SECONDS = 300;

export interface AdminKey {
  id: string;
  secret: string;
  roles: ReadonlySet<Role>;
}

export interface SignedRequest {
  timestamp: string;
  nonce: string;
  method: string;
  path: string;
  body: Buffer | string;
  actorId: string;
  role: string;
}

export const KEY_ID = /^[a-z0-9][a-z0-9_-]{2,31}$/;
export const NONCE = /^[A-Za-z0-9_-]{16,64}$/;
export const ACTOR = /^[A-Za-z0-9@._:-]{3,64}$/;

/**
 * ADMIN_API_KEYS = "keyId:secret:ROLE|ROLE,keyId2:secret2:ROLE".
 * Two entries with different ids may be active at once: that is how secrets rotate.
 */
export function parseAdminKeys(raw: string | undefined): AdminKey[] {
  const value = raw?.trim() ?? '';
  if (!value) return [];
  const keys: AdminKey[] = [];
  for (const entry of value.split(',')) {
    const [id, secret, roleList, ...rest] = entry.trim().split(':');
    if (!id || !secret || !roleList || rest.length || !KEY_ID.test(id)) {
      throw new Error('ADMIN_API_KEYS entries must be keyId:secret:ROLE|ROLE');
    }
    if (secret.length < 32) throw new Error('ADMIN_API_KEYS secrets must be at least 32 characters');
    const roles = roleList.split('|');
    if (!roles.every((role): role is Role => (ROLES as readonly string[]).includes(role))) {
      throw new Error('ADMIN_API_KEYS contains an unknown role');
    }
    if (keys.some((key) => key.id === id)) throw new Error('ADMIN_API_KEYS contains a duplicate key id');
    keys.push({ id, secret, roles: new Set(roles) });
  }
  return keys;
}

export function bodyHash(body: Buffer | string): string {
  return createHash('sha256').update(body).digest('hex');
}

export function canonical(request: SignedRequest): string {
  return [SIGNATURE_VERSION, request.timestamp, request.nonce, request.method.toUpperCase(), request.path,
    bodyHash(request.body), request.actorId, request.role].join('\n');
}

export function sign(secret: string, request: SignedRequest): string {
  return createHmac('sha256', secret).update(canonical(request)).digest('hex');
}

/** Constant-time comparison of hex signatures. */
export function signatureMatches(secret: string, request: SignedRequest, signature: string): boolean {
  if (!/^[a-f0-9]{64}$/i.test(signature)) return false;
  const expected = Buffer.from(sign(secret, request), 'hex');
  const given = Buffer.from(signature.toLowerCase(), 'hex');
  return expected.length === given.length && timingSafeEqual(expected, given);
}

export function timestampFresh(timestamp: string, nowMs: number): boolean {
  if (!/^\d{10}$/.test(timestamp)) return false;
  return Math.abs(nowMs / 1000 - Number(timestamp)) <= MAX_CLOCK_SKEW_SECONDS;
}
