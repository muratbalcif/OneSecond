import { createParamDecorator, SetMetadata, type ExecutionContext } from '@nestjs/common';
import type { Request } from 'express';
import { ApiError } from '../common/http';
import type { Permission, Role } from './permissions';

export interface AdminActor {
  keyId: string;
  actorId: string;
  role: Role;
  requestId: string | null;
}

export type AdminRequest = Request & { admin?: AdminActor; rawBody?: Buffer };

export const PERMISSION_KEY = 'os43:permission';
/** Every admin route declares exactly one permission; routes without one are refused (default deny). */
export const RequirePermission = (permission: Permission) => SetMetadata(PERMISSION_KEY, permission);

export const Actor = createParamDecorator((_: unknown, ctx: ExecutionContext): AdminActor => {
  const actor = ctx.switchToHttp().getRequest<AdminRequest>().admin;
  if (!actor) throw new ApiError(401, 'ADMIN_AUTH_REQUIRED', 'Administrative authentication is required.');
  return actor;
});

const SENSITIVE = /token|secret|password|hash|authorization|receipt|credential|private|signature|recovery/i;

/** Drops secret-looking keys and masks e-mail addresses before anything is stored or returned in an audit record. */
export function redact(value: unknown, depth = 0): unknown {
  if (value === null || value === undefined) return value ?? null;
  if (depth > 6) return '[depth]';
  if (typeof value === 'bigint') return value.toString();
  if (value instanceof Date) return value.toISOString();
  if (typeof value === 'string') return value.includes('@') && /^[^\s@]+@[^\s@]+$/.test(value) ? maskEmail(value) : value;
  if (Array.isArray(value)) return value.slice(0, 100).map((item) => redact(item, depth + 1));
  if (typeof value === 'object') {
    const out: Record<string, unknown> = {};
    for (const [key, item] of Object.entries(value as Record<string, unknown>)) {
      out[key] = SENSITIVE.test(key) ? '[redacted]' : redact(item, depth + 1);
    }
    return out;
  }
  return value;
}

export function maskEmail(email: string): string {
  const [local = '', domain = ''] = email.split('@');
  return `${local.slice(0, 1)}***@${domain}`;
}
