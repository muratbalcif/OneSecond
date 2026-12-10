import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import type { AdminActor } from '../admin/admin-context';
import { AdminAuditService } from '../admin/admin-audit.service';
import { raiseNotification } from '../notifications/outbox';
import {
  CATEGORIES, MAX_OPEN_TICKETS, PRIORITIES, STATUSES, canTransition, cleanText, consentedDiagnostics, decodeAttachment,
  statusAfterPlayerReply, type DecodedAttachment,
} from './support.rules';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
type Db = Prisma.TransactionClient;
type TicketRow = Prisma.SupportTicketGetPayload<object>;

export interface CreateTicketInput {
  category?: unknown; subject?: unknown; description?: unknown; screenshot?: unknown;
  share_diagnostics?: unknown; diagnostics?: unknown; locale?: unknown;
}

@Injectable()
export class SupportService {
  constructor(
    private readonly db: PrismaService,
    private readonly redis: RedisService,
    private readonly audit: AdminAuditService,
  ) {}

  // ---------------------------------------------------------------- player side

  async create(playerId: string, input: CreateTicketInput) {
    await this.redis.rate('support_create', playerId, 3);
    const category = this.oneOf(input.category, CATEGORIES, 'category');
    const subject = cleanText(input.subject, 3, 120, 'subject');
    const description = cleanText(input.description, 10, 4000, 'description');
    const attachment = decodeAttachment(input.screenshot);
    const diagnostics = consentedDiagnostics(input.share_diagnostics, input.diagnostics);
    const locale = input.locale === 'tr' ? 'tr' : 'en';
    const open = await this.db.supportTicket.count({ where: { playerId, status: { notIn: ['RESOLVED', 'CLOSED'] } } });
    if (open >= MAX_OPEN_TICKETS) {
      throw new ApiError(409, 'TOO_MANY_OPEN_TICKETS', 'You already have several open requests. Please wait for a reply.');
    }
    const id = await this.db.$transaction(async (tx) => {
      const ticket = await tx.supportTicket.create({
        data: { playerId, category, subject, locale, diagnostics: diagnostics ?? Prisma.JsonNull },
      });
      const message = await tx.supportMessage.create({ data: { ticketId: ticket.id, author: 'PLAYER', body: description } });
      await this.attach(tx, ticket.id, message.id, attachment);
      await tx.supportStatusEvent.create({ data: { ticketId: ticket.id, toStatus: 'OPEN', actorType: 'PLAYER' } });
      await tx.auditLog.create({ data: { playerId, action: 'SUPPORT_TICKET_CREATED' } });
      return ticket.id;
    });
    return this.playerTicket(playerId, id);
  }

  async listForPlayer(playerId: string, cursor?: string) {
    const take = 20;
    const rows = await this.db.supportTicket.findMany({
      where: { playerId }, orderBy: [{ lastMessageAt: 'desc' }, { id: 'desc' }], take: take + 1,
      ...(cursor && UUID.test(cursor) ? { cursor: { id: cursor }, skip: 1 } : {}),
    });
    const items = rows.slice(0, take).map((row) => this.summary(row));
    return { items, next_cursor: rows.length > take ? items[items.length - 1]?.id ?? null : null };
  }

  async playerTicket(playerId: string, id: string) {
    const ticket = await this.owned(playerId, id);
    const [messages, events] = await Promise.all([
      this.db.supportMessage.findMany({
        where: { ticketId: ticket.id, author: { in: ['PLAYER', 'SUPPORT'] } }, orderBy: { createdAt: 'asc' },
        include: { attachments: { select: { id: true, mime: true, size: true } } },
      }),
      this.db.supportStatusEvent.findMany({ where: { ticketId: ticket.id }, orderBy: { createdAt: 'asc' } }),
    ]);
    if (ticket.playerUnread) await this.db.supportTicket.update({ where: { id: ticket.id }, data: { playerUnread: false } });
    return {
      ...this.summary({ ...ticket, playerUnread: false }),
      // Staff identities stay private: players see "support", never an admin id.
      messages: messages.map((m) => ({
        id: m.id, author: m.author === 'PLAYER' ? 'player' : 'support', body: m.body, created_at: m.createdAt.toISOString(),
        attachments: m.attachments.map((a) => ({ id: a.id, mime: a.mime, size: a.size })),
      })),
      status_history: events.map((e) => ({ status: e.toStatus, at: e.createdAt.toISOString() })),
    };
  }

  async playerReply(playerId: string, id: string, input: { body?: unknown; screenshot?: unknown }) {
    await this.redis.rate('support_reply', playerId, 10);
    const body = cleanText(input.body, 1, 4000, 'message');
    const attachment = decodeAttachment(input.screenshot);
    const ticket = await this.owned(playerId, id);
    const next = statusAfterPlayerReply(ticket.status);
    await this.db.$transaction(async (tx) => {
      const message = await tx.supportMessage.create({ data: { ticketId: ticket.id, author: 'PLAYER', body } });
      await this.attach(tx, ticket.id, message.id, attachment);
      await this.move(tx, ticket, next, 'PLAYER', null, null, { lastMessageAt: new Date() });
    });
    return this.playerTicket(playerId, id);
  }

  async playerClose(playerId: string, id: string) {
    const ticket = await this.owned(playerId, id);
    if (ticket.status !== 'CLOSED') {
      await this.db.$transaction((tx) => this.move(tx, ticket, 'CLOSED', 'PLAYER', null, null));
    }
    return this.playerTicket(playerId, id);
  }

  async playerAttachment(playerId: string, id: string) {
    const row = await this.db.supportAttachment.findFirst({
      where: { id: this.uuid(id), ticket: { playerId }, OR: [{ messageId: null }, { message: { author: { not: 'INTERNAL' } } }] },
    });
    if (!row) throw new ApiError(404, 'ATTACHMENT_NOT_FOUND', 'The attachment was not found.');
    return row;
  }

  // ---------------------------------------------------------------- admin side

  async adminSummary() {
    const [byStatus, unassigned, urgent] = await Promise.all([
      this.db.supportTicket.groupBy({ by: ['status'], _count: { _all: true } }),
      this.db.supportTicket.count({ where: { assigneeId: null, status: { notIn: ['RESOLVED', 'CLOSED'] } } }),
      this.db.supportTicket.count({ where: { priority: 'URGENT', status: { notIn: ['RESOLVED', 'CLOSED'] } } }),
    ]);
    const counts = Object.fromEntries(STATUSES.map((s) => [s, byStatus.find((row) => row.status === s)?._count._all ?? 0]));
    return { by_status: counts, unassigned_open: unassigned, urgent_open: urgent };
  }

  async adminList(query: {
    status?: string; category?: string; priority?: string; assignee?: string; q?: string; player_id?: string; cursor?: string; limit?: number;
  }) {
    const take = Math.min(100, Math.max(1, Number(query.limit) || 50));
    const where: Prisma.SupportTicketWhereInput = {
      ...(query.status ? { status: this.oneOf(query.status, STATUSES, 'status') } : {}),
      ...(query.category ? { category: this.oneOf(query.category, CATEGORIES, 'category') } : {}),
      ...(query.priority ? { priority: this.oneOf(query.priority, PRIORITIES, 'priority') } : {}),
      ...(query.assignee === 'none' ? { assigneeId: null } : query.assignee ? { assigneeId: query.assignee.slice(0, 64) } : {}),
      ...(query.player_id ? { playerId: this.uuid(query.player_id) } : {}),
    };
    const q = query.q?.trim().slice(0, 64);
    if (q) {
      where.OR = [
        { subject: { contains: q, mode: 'insensitive' } },
        { player: { publicCode: { equals: q.toUpperCase() } } },
        { player: { credential: { normalizedUsername: { equals: q.toLowerCase().replace(/^@/, '') } } } },
        ...(UUID.test(q) ? [{ id: q }, { playerId: q }] : []),
      ];
    }
    const rows = await this.db.supportTicket.findMany({
      where, orderBy: [{ lastMessageAt: 'desc' }, { id: 'desc' }], take: take + 1,
      ...(query.cursor && UUID.test(query.cursor) ? { cursor: { id: query.cursor }, skip: 1 } : {}),
      include: { player: { select: { publicCode: true, credential: { select: { username: true } } } } },
    });
    const items = rows.slice(0, take).map((row) => ({
      ...this.summary(row), player_id: row.playerId, assignee_id: row.assigneeId, priority: row.priority,
      player_code: row.player.publicCode, player_username: row.player.credential?.username ?? null,
    }));
    return { items, next_cursor: rows.length > take ? items[items.length - 1]?.id ?? null : null };
  }

  async adminTicket(actor: AdminActor, id: string) {
    const ticket = await this.db.supportTicket.findUnique({
      where: { id: this.uuid(id) },
      include: {
        player: { select: { id: true, publicCode: true, createdAt: true, deletingAt: true, credential: { select: { username: true } } } },
        messages: { orderBy: { createdAt: 'asc' }, include: { attachments: { select: { id: true, mime: true, size: true } } } },
        statusEvents: { orderBy: { createdAt: 'asc' } },
      },
    });
    if (!ticket) throw new ApiError(404, 'TICKET_NOT_FOUND', 'The ticket was not found.');
    const [audit, purchases] = await Promise.all([
      this.db.adminAuditLog.findMany({ where: { targetType: 'SUPPORT_TICKET', targetId: ticket.id }, orderBy: { createdAt: 'desc' }, take: 50 }),
      // Reconciliation references only (no tokens/receipts); the admin opens the existing purchase detail to act.
      ticket.category === 'PURCHASE'
        ? this.db.monetizationPurchase.findMany({
          where: { playerId: ticket.playerId }, orderBy: { createdAt: 'desc' }, take: 10,
          select: { id: true, productId: true, platform: true, status: true, environment: true, createdAt: true, verifiedAt: true },
        })
        : Promise.resolve([]),
    ]);
    await this.audit.record(actor, { action: 'SUPPORT_TICKET_VIEWED', targetType: 'SUPPORT_TICKET', targetId: ticket.id });
    return {
      ...this.summary(ticket), priority: ticket.priority, assignee_id: ticket.assigneeId, locale: ticket.locale,
      diagnostics: ticket.diagnostics,
      player: {
        id: ticket.player.id, public_code: ticket.player.publicCode, username: ticket.player.credential?.username ?? null,
        created_at: ticket.player.createdAt, deleting: Boolean(ticket.player.deletingAt),
      },
      messages: ticket.messages.map((m) => ({
        id: m.id, author: m.author, actor_id: m.actorId, body: m.body, created_at: m.createdAt.toISOString(), attachments: m.attachments,
      })),
      status_history: ticket.statusEvents.map((e) => ({
        from: e.fromStatus, to: e.toStatus, actor_type: e.actorType, actor_id: e.actorId, reason: e.reason, at: e.createdAt.toISOString(),
      })),
      audit: audit.map((a) => ({ id: a.id, action: a.action, actor_id: a.actorId, actor_role: a.actorRole, reason: a.reason, at: a.createdAt })),
      purchases,
    };
  }

  async adminReply(actor: AdminActor, id: string, input: { body?: unknown; status?: unknown }) {
    const body = cleanText(input.body, 1, 4000, 'message');
    const ticket = await this.adminOwned(id);
    if (ticket.status === 'CLOSED') throw new ApiError(409, 'TICKET_CLOSED', 'Reopen the ticket before replying.');
    const next = input.status === undefined ? 'WAITING_FOR_USER' : this.oneOf(input.status, STATUSES, 'status');
    await this.db.$transaction(async (tx) => {
      const message = await tx.supportMessage.create({ data: { ticketId: ticket.id, author: 'SUPPORT', actorId: actor.actorId, body } });
      await this.move(tx, ticket, next, 'ADMIN', actor.actorId, null, { lastMessageAt: new Date(), playerUnread: true });
      await raiseNotification(tx, ticket.playerId, 'SUPPORT_TICKET_REPLY', `support:${message.id}`, { ticket_id: ticket.id });
      await this.audit.record(actor, { action: 'SUPPORT_TICKET_REPLIED', targetType: 'SUPPORT_TICKET', targetId: ticket.id, next: { status: next } }, tx);
    });
    return this.adminTicket(actor, ticket.id);
  }

  async adminNote(actor: AdminActor, id: string, input: { body?: unknown }) {
    const body = cleanText(input.body, 1, 2000, 'note');
    const ticket = await this.adminOwned(id);
    await this.db.$transaction(async (tx) => {
      await tx.supportMessage.create({ data: { ticketId: ticket.id, author: 'INTERNAL', actorId: actor.actorId, body } });
      await this.audit.record(actor, { action: 'SUPPORT_TICKET_NOTE', targetType: 'SUPPORT_TICKET', targetId: ticket.id }, tx);
    });
    return this.adminTicket(actor, ticket.id);
  }

  async adminAssign(actor: AdminActor, id: string, input: { assignee_id?: unknown }) {
    const assignee = input.assignee_id === null ? null
      : typeof input.assignee_id === 'string' && /^[A-Za-z0-9_.:@-]{1,64}$/.test(input.assignee_id) ? input.assignee_id : undefined;
    if (assignee === undefined) throw new ApiError(400, 'INVALID_REQUEST', 'assignee_id must be an admin id or null.');
    const ticket = await this.adminOwned(id);
    await this.db.$transaction(async (tx) => {
      await tx.supportTicket.update({ where: { id: ticket.id }, data: { assigneeId: assignee } });
      await this.audit.record(actor, {
        action: 'SUPPORT_TICKET_ASSIGNED', targetType: 'SUPPORT_TICKET', targetId: ticket.id,
        previous: { assignee_id: ticket.assigneeId }, next: { assignee_id: assignee },
      }, tx);
    });
    return this.adminTicket(actor, ticket.id);
  }

  async adminPriority(actor: AdminActor, id: string, input: { priority?: unknown }) {
    const priority = this.oneOf(input.priority, PRIORITIES, 'priority');
    const ticket = await this.adminOwned(id);
    await this.db.$transaction(async (tx) => {
      await tx.supportTicket.update({ where: { id: ticket.id }, data: { priority } });
      await this.audit.record(actor, {
        action: 'SUPPORT_TICKET_PRIORITY', targetType: 'SUPPORT_TICKET', targetId: ticket.id,
        previous: { priority: ticket.priority }, next: { priority },
      }, tx);
    });
    return this.adminTicket(actor, ticket.id);
  }

  async adminStatus(actor: AdminActor, id: string, input: { status?: unknown; reason?: unknown }) {
    const next = this.oneOf(input.status, STATUSES, 'status');
    const reason = input.reason === undefined ? null : cleanText(input.reason, 3, 500, 'reason');
    const ticket = await this.adminOwned(id);
    if (!canTransition(ticket.status, next)) {
      throw new ApiError(409, 'INVALID_TRANSITION', `A ${ticket.status} ticket cannot move to ${next}.`);
    }
    await this.db.$transaction(async (tx) => {
      await this.move(tx, ticket, next, 'ADMIN', actor.actorId, reason);
      if (next === 'RESOLVED') {
        await raiseNotification(tx, ticket.playerId, 'SUPPORT_TICKET_RESOLVED', `support:resolved:${ticket.id}:${Date.now()}`, { ticket_id: ticket.id });
        await tx.supportTicket.update({ where: { id: ticket.id }, data: { playerUnread: true } });
      }
      await this.audit.record(actor, {
        action: 'SUPPORT_TICKET_STATUS', targetType: 'SUPPORT_TICKET', targetId: ticket.id,
        previous: { status: ticket.status }, next: { status: next }, reason: reason ?? undefined,
      }, tx);
    });
    return this.adminTicket(actor, ticket.id);
  }

  async adminAttachment(actor: AdminActor, id: string) {
    const row = await this.db.supportAttachment.findUnique({ where: { id: this.uuid(id) } });
    if (!row) throw new ApiError(404, 'ATTACHMENT_NOT_FOUND', 'The attachment was not found.');
    await this.audit.record(actor, { action: 'SUPPORT_ATTACHMENT_VIEWED', targetType: 'SUPPORT_TICKET', targetId: row.ticketId });
    return row;
  }

  // ---------------------------------------------------------------- shared

  private summary(row: TicketRow) {
    return {
      id: row.id, category: row.category, subject: row.subject, status: row.status,
      has_unread_reply: row.playerUnread, created_at: row.createdAt.toISOString(),
      updated_at: row.lastMessageAt.toISOString(), resolved_at: row.resolvedAt?.toISOString() ?? null,
      closed_at: row.closedAt?.toISOString() ?? null,
    };
  }

  private async move(
    tx: Db, ticket: TicketRow, next: string, actorType: 'PLAYER' | 'ADMIN', actorId: string | null, reason: string | null,
    extra: Prisma.SupportTicketUpdateInput = {},
  ) {
    const changed = next !== ticket.status;
    await tx.supportTicket.update({
      where: { id: ticket.id },
      data: {
        ...extra, status: next,
        ...(changed && next === 'RESOLVED' ? { resolvedAt: new Date() } : {}),
        ...(changed && next === 'CLOSED' ? { closedAt: new Date() } : {}),
        ...(changed && next === 'OPEN' ? { resolvedAt: null, closedAt: null } : {}),
      },
    });
    if (changed) {
      await tx.supportStatusEvent.create({ data: { ticketId: ticket.id, fromStatus: ticket.status, toStatus: next, actorType, actorId, reason } });
    }
  }

  private async attach(tx: Db, ticketId: string, messageId: string, file: DecodedAttachment | null) {
    if (!file) return;
    await tx.supportAttachment.create({
      data: { ticketId, messageId, mime: file.mime, size: file.data.length, sha256: file.sha256, data: new Uint8Array(file.data) },
    });
  }

  /** Ownership check: other players' tickets are indistinguishable from missing ones. */
  private async owned(playerId: string, id: string) {
    const ticket = await this.db.supportTicket.findFirst({ where: { id: this.uuid(id), playerId } });
    if (!ticket) throw new ApiError(404, 'TICKET_NOT_FOUND', 'The ticket was not found.');
    return ticket;
  }

  private async adminOwned(id: string) {
    const ticket = await this.db.supportTicket.findUnique({ where: { id: this.uuid(id) } });
    if (!ticket) throw new ApiError(404, 'TICKET_NOT_FOUND', 'The ticket was not found.');
    return ticket;
  }

  private uuid(id: string): string {
    if (!UUID.test(id)) throw new ApiError(404, 'TICKET_NOT_FOUND', 'The ticket was not found.');
    return id;
  }

  private oneOf<T extends string>(value: unknown, allowed: readonly T[], field: string): T {
    if (typeof value !== 'string' || !(allowed as readonly string[]).includes(value)) {
      throw new ApiError(400, 'INVALID_REQUEST', `${field} is invalid.`);
    }
    return value as T;
  }
}
