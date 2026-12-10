import { createHash } from 'node:crypto';
import { ApiError } from '../common/http';

/** OS-45 support ticket vocabulary. Pure helpers, unit-tested in test/os45-support.test.cjs. */
export const STATUSES = ['OPEN', 'IN_PROGRESS', 'WAITING_FOR_USER', 'RESOLVED', 'CLOSED'] as const;
export type TicketStatus = typeof STATUSES[number];
export const CATEGORIES = ['TECHNICAL', 'PURCHASE', 'ACCOUNT', 'PLAYER_REPORT', 'FEEDBACK', 'OTHER'] as const;
export const PRIORITIES = ['LOW', 'NORMAL', 'HIGH', 'URGENT'] as const;
export const MAX_OPEN_TICKETS = 5;
export const MAX_ATTACHMENT_BYTES = 600_000;

/** Admin status changes; same-status moves are refused by the caller. */
const ADMIN_TRANSITIONS: Record<TicketStatus, readonly TicketStatus[]> = {
  OPEN: ['IN_PROGRESS', 'WAITING_FOR_USER', 'RESOLVED', 'CLOSED'],
  IN_PROGRESS: ['OPEN', 'WAITING_FOR_USER', 'RESOLVED', 'CLOSED'],
  WAITING_FOR_USER: ['IN_PROGRESS', 'RESOLVED', 'CLOSED'],
  RESOLVED: ['OPEN', 'CLOSED'],
  CLOSED: ['OPEN'],
};

export function canTransition(from: string, to: string): boolean {
  return (ADMIN_TRANSITIONS[from as TicketStatus] ?? []).includes(to as TicketStatus);
}

/** Status after the player writes: a reply re-opens a waiting or resolved ticket; closed tickets take no replies. */
export function statusAfterPlayerReply(current: string): TicketStatus {
  if (current === 'CLOSED') throw new ApiError(409, 'TICKET_CLOSED', 'This request is closed. Open a new request instead.');
  return current === 'WAITING_FOR_USER' || current === 'RESOLVED' ? 'OPEN' : current as TicketStatus;
}

const SECRET_PATTERNS = [
  /eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}/g, // JWT / Firebase ID tokens
  /\bBearer\s+\S{16,}/gi,
  /\b[A-Za-z0-9._-]{80,}\b/g, // store purchase tokens and other long opaque secrets
  /(password|parola|şifre|sifre)\s*[:=]\s*\S+/gi,
];

/** Players paste things they should not; stored text never keeps tokens or "password: x" pairs. */
export function scrubSecrets(text: string): string {
  return SECRET_PATTERNS.reduce((out, pattern) => out.replace(pattern, '[redacted]'), text);
}

export function cleanText(value: unknown, min: number, max: number, field: string): string {
  const text = typeof value === 'string' ? value.replace(/\r\n/g, '\n').replace(/[\u0000-\u0008\u000B-\u001F\u007F]/g, '').trim() : '';
  if (text.length < min || text.length > max) {
    throw new ApiError(400, 'INVALID_REQUEST', `${field} must be ${min}-${max} characters.`);
  }
  return scrubSecrets(text);
}

export interface DecodedAttachment { mime: 'image/png' | 'image/jpeg'; data: Buffer; sha256: string }

/** Validates by content (magic bytes), never by the client-declared type. */
export function decodeAttachment(base64: unknown): DecodedAttachment | null {
  if (base64 === undefined || base64 === null || base64 === '') return null;
  if (typeof base64 !== 'string' || !/^[A-Za-z0-9+/]+={0,2}$/.test(base64) || base64.length > Math.ceil(MAX_ATTACHMENT_BYTES / 3) * 4) {
    throw new ApiError(400, 'ATTACHMENT_INVALID', 'The screenshot must be a PNG or JPEG image under 600 KB.');
  }
  const data = Buffer.from(base64, 'base64');
  const png = data.length > 8 && data.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]));
  const jpeg = data.length > 3 && data[0] === 0xff && data[1] === 0xd8 && data[2] === 0xff;
  if ((!png && !jpeg) || data.length > MAX_ATTACHMENT_BYTES) {
    throw new ApiError(400, 'ATTACHMENT_INVALID', 'The screenshot must be a PNG or JPEG image under 600 KB.');
  }
  return { mime: png ? 'image/png' : 'image/jpeg', data, sha256: createHash('sha256').update(data).digest('hex') };
}

const DIAGNOSTIC_KEYS: Record<string, number> = {
  app_version: 32, build: 16, platform: 16, os_version: 64, device_model: 64, locale: 8,
};

/** Diagnostics are kept only with explicit consent and only for allow-listed, short, scalar keys. */
export function consentedDiagnostics(consent: unknown, raw: unknown): Record<string, string> | null {
  if (consent !== true || !raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const out: Record<string, string> = {};
  for (const [key, max] of Object.entries(DIAGNOSTIC_KEYS)) {
    const value = (raw as Record<string, unknown>)[key];
    if (typeof value === 'string' && value.trim()) out[key] = value.trim().slice(0, max);
  }
  return Object.keys(out).length ? out : null;
}
