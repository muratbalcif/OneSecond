import { Injectable, Logger } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../common/prisma.service';
import { redact, type AdminActor } from './admin-context';

export interface AuditEntry {
  action: string;
  targetType?: string;
  targetId?: string;
  previous?: unknown;
  next?: unknown;
  reason?: string;
  outcome?: 'SUCCESS' | 'FAILURE' | 'DENIED';
}

type Db = PrismaService | Prisma.TransactionClient;

@Injectable()
export class AdminAuditService {
  private readonly log = new Logger('AdminAudit');

  constructor(private readonly db: PrismaService) {}

  /** Writes inside the caller's transaction when one is given, so the mutation and its audit commit together. */
  async record(actor: AdminActor, entry: AuditEntry, db: Db = this.db): Promise<void> {
    await db.adminAuditLog.create({
      data: {
        actorId: actor.actorId, actorRole: actor.role, keyId: actor.keyId,
        action: entry.action.slice(0, 64),
        targetType: entry.targetType?.slice(0, 32) ?? null,
        targetId: entry.targetId?.slice(0, 128) ?? null,
        previousState: json(entry.previous), newState: json(entry.next),
        reason: entry.reason?.slice(0, 500) ?? null,
        requestId: actor.requestId?.slice(0, 64) ?? null,
        outcome: entry.outcome ?? 'SUCCESS',
      },
    });
  }

  /** Denials and failures must not break the response path. */
  async recordQuietly(actor: AdminActor, entry: AuditEntry): Promise<void> {
    await this.record(actor, entry).catch(() => this.log.warn({ event: 'admin_audit_write_failed' }));
  }

  async list(query: {
    cursor?: string; limit?: number; actor_id?: string; action?: string; target_type?: string; target_id?: string;
    from?: string; to?: string;
  }) {
    const take = Math.min(100, Math.max(1, query.limit ?? 50));
    const where: Prisma.AdminAuditLogWhereInput = {
      ...(query.actor_id ? { actorId: query.actor_id } : {}),
      ...(query.action ? { action: { startsWith: query.action } } : {}),
      ...(query.target_type ? { targetType: query.target_type } : {}),
      ...(query.target_id ? { targetId: query.target_id } : {}),
      ...(query.from || query.to ? { createdAt: { ...(query.from ? { gte: new Date(query.from) } : {}), ...(query.to ? { lt: new Date(query.to) } : {}) } } : {}),
    };
    const rows = await this.db.adminAuditLog.findMany({
      where, orderBy: [{ createdAt: 'desc' }, { id: 'desc' }], take: take + 1,
      ...(query.cursor ? { cursor: { id: query.cursor }, skip: 1 } : {}),
    });
    const more = rows.length > take;
    const items = rows.slice(0, take);
    return { items, next_cursor: more ? items[items.length - 1]?.id ?? null : null };
  }
}

function json(value: unknown): Prisma.InputJsonValue | typeof Prisma.DbNull {
  if (value === undefined || value === null) return Prisma.DbNull;
  return redact(value) as Prisma.InputJsonValue;
}
