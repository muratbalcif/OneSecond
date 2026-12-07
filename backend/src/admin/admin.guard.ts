import { AnalyticsService } from '../analytics/analytics.service';
import { Injectable, Logger, type CanActivate, type ExecutionContext, type OnModuleDestroy, type OnModuleInit } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { Prisma } from '@prisma/client';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { Config } from '../config/config';
import { ACTOR, KEY_ID, MAX_CLOCK_SKEW_SECONDS, NONCE, signatureMatches, timestampFresh } from './admin-auth';
import { PERMISSION_KEY, type AdminActor, type AdminRequest } from './admin-context';
import { AdminAuditService } from './admin-audit.service';
import { can, ROLES, type Permission, type Role } from './permissions';

function header(request: AdminRequest, name: string): string {
  const value = request.headers[name];
  return typeof value === 'string' ? value.trim() : '';
}

const denied = () => new ApiError(401, 'ADMIN_SIGNATURE_INVALID', 'The administrative request signature is invalid.');

/**
 * Gateway-signed server-to-server authentication + RBAC for /api/v1/admin/*.
 * Order: flag → key → clock → signature (constant time) → nonce (single use, PostgreSQL) → rate limit → permission.
 */
@Injectable()
export class AdminGuard implements CanActivate {
  private readonly log = new Logger('AdminGuard');

  constructor(
    private readonly reflector: Reflector,
    private readonly config: Config,
    private readonly db: PrismaService,
    private readonly redis: RedisService,
    private readonly audit: AdminAuditService,
  ) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<AdminRequest>();
    this.config.require('FEATURE_ADMIN_API');
    if (!this.config.adminKeys.length) {
      throw new ApiError(503, 'ADMIN_AUTH_UNAVAILABLE', 'Administrative credentials are not configured.');
    }
    const keyId = header(request, 'x-admin-key-id');
    const timestamp = header(request, 'x-admin-timestamp');
    const nonce = header(request, 'x-admin-nonce');
    const actorId = header(request, 'x-admin-actor');
    const role = header(request, 'x-admin-role');
    const signature = header(request, 'x-admin-signature');
    if (!KEY_ID.test(keyId) || !NONCE.test(nonce) || !ACTOR.test(actorId) || !(ROLES as readonly string[]).includes(role)) {
      throw denied();
    }
    const key = this.config.adminKeys.find((entry) => entry.id === keyId);
    if (!key) throw denied();
    if (!timestampFresh(timestamp, Date.now())) {
      throw new ApiError(401, 'ADMIN_TIMESTAMP_INVALID', 'The request timestamp is outside the allowed window.');
    }
    const signed = {
      timestamp, nonce, method: request.method, path: request.originalUrl, body: request.rawBody ?? '', actorId, role,
    };
    if (!signatureMatches(key.secret, signed, signature)) {
      this.log.warn({ event: 'admin_signature_rejected', requestId: (request as { requestId?: string }).requestId });
      throw denied();
    }
    if (!key.roles.has(role as Role)) {
      throw new ApiError(403, 'ADMIN_ROLE_NOT_ALLOWED', 'This credential cannot act with the requested role.');
    }
    try {
      await this.db.adminRequestNonce.create({ data: { keyId, nonce } });
    } catch (error) {
      if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') {
        throw new ApiError(401, 'ADMIN_REPLAY', 'This request was already processed.');
      }
      throw error;
    }
    await this.redis.rate('admin', `${keyId}:${actorId}`, this.config.adminRateLimitPerMinute);

    const actor: AdminActor = {
      keyId, actorId, role: role as Role, requestId: (request as { requestId?: string }).requestId ?? null,
    };
    request.admin = actor;
    const permission = this.reflector.getAllAndOverride<Permission | undefined>(PERMISSION_KEY, [
      context.getHandler(), context.getClass(),
    ]);
    if (!permission) throw new ApiError(403, 'FORBIDDEN', 'This operation is forbidden.');
    if (!can(actor.role, permission)) {
      await this.audit.recordQuietly(actor, {
        action: 'ACCESS_DENIED', targetType: 'ROUTE', targetId: `${request.method} ${request.route?.path ?? ''}`.slice(0, 128),
        next: { permission }, outcome: 'DENIED',
      });
      throw new ApiError(403, 'ADMIN_PERMISSION_DENIED', 'The administrative role lacks this permission.');
    }
    return true;
  }
}

/** Prunes expired nonces and idempotency records. */
@Injectable()
export class AdminMaintenance implements OnModuleInit, OnModuleDestroy {
  private timer?: ReturnType<typeof setInterval>;

  constructor(private readonly db: PrismaService, private readonly config: Config, private readonly analytics: AnalyticsService) {}

  onModuleInit(): void {
    this.timer = setInterval(() => {
      if (this.config.enabled('FEATURE_ADMIN_API')) void this.prune().catch(() => undefined);
      void this.analytics.prune().catch(() => undefined);
    }, 300_000);
    this.timer.unref?.();
  }

  onModuleDestroy(): void {
    if (this.timer) clearInterval(this.timer);
  }

  async prune(now = new Date()) {
    const nonces = await this.db.adminRequestNonce.deleteMany({
      where: { createdAt: { lt: new Date(now.getTime() - 3 * MAX_CLOCK_SKEW_SECONDS * 1000) } },
    });
    const keys = await this.db.adminIdempotencyKey.deleteMany({
      where: { createdAt: { lt: new Date(now.getTime() - 86_400_000) } },
    });
    return { nonces: nonces.count, idempotency_keys: keys.count };
  }
}
