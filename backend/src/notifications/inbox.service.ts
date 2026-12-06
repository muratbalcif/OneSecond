import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { CATEGORIES, CATALOG, catalogType, categoryOf, deepLink, leagueName, localizedParams, normalizeLocale, render } from './catalog';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Notification Center over the existing SocialNotification table (shared with the social inbox endpoints). */
@Injectable()
export class InboxService {
  constructor(private readonly db: PrismaService) {}

  async list(playerId: string, query: { cursor?: string; limit?: string | number; category?: string; unread?: string | boolean; locale?: string }) {
    const limit = Math.min(50, Math.max(1, Number(query.limit) || 20));
    const where: Prisma.SocialNotificationWhereInput = { playerId, deletedAt: null };
    if (query.category) {
      if (!(CATEGORIES as readonly string[]).includes(query.category)) throw new ApiError(400, 'INVALID_CATEGORY', 'Category is invalid.');
      where.category = query.category;
    }
    if (query.unread === true || query.unread === 'true') where.readAt = null;
    if (query.cursor) {
      const [stamp, id] = Buffer.from(query.cursor, 'base64url').toString('utf8').split('|');
      const at = new Date(Number(stamp));
      if (!id || !UUID.test(id) || Number.isNaN(at.getTime())) throw new ApiError(400, 'INVALID_CURSOR', 'Cursor is invalid.');
      where.OR = [{ createdAt: { lt: at } }, { createdAt: at, id: { lt: id } }];
    }
    const rows = await this.db.socialNotification.findMany({
      where, orderBy: [{ createdAt: 'desc' }, { id: 'desc' }], take: limit + 1,
    });
    const page = rows.slice(0, limit);
    const last = page[page.length - 1];
    const locale = normalizeLocale(query.locale);
    return {
      items: page.map((row) => this.present(row, locale)),
      next_cursor: rows.length > limit && last ? Buffer.from(`${last.createdAt.getTime()}|${last.id}`).toString('base64url') : null,
    };
  }

  present(row: { id: string; kind: string; category: string; payload: Prisma.JsonValue; readAt: Date | null; openedAt: Date | null; createdAt: Date }, locale: 'en' | 'tr') {
    const payload = (row.payload && typeof row.payload === 'object' && !Array.isArray(row.payload) ? row.payload : {}) as Record<string, unknown>;
    const type = catalogType(row.kind);
    const params: Record<string, unknown> = { ...payload };
    if (type === 'RANK_PROMOTION' && typeof payload.league_id === 'string') params.league = leagueName(payload.league_id, locale);
    if (type) Object.assign(params, localizedParams(type, locale, payload));
    const text = type ? render(type, locale, params) : { title: 'Reflex Rush', body: '' };
    const link = type ? deepLink(type, row.id, payload) : { destination: 'NOTIFICATION_CENTER', entity_id: '' };
    return {
      id: row.id,
      type: type ?? row.kind,
      kind: row.kind,
      category: row.category || categoryOf(row.kind),
      title: text.title,
      body: text.body,
      destination: link.destination,
      entity_id: link.entity_id,
      payload,
      read: row.readAt !== null,
      opened: row.openedAt !== null,
      created_at: row.createdAt.toISOString(),
      template_version: type ? CATALOG[type].version : 0,
    };
  }

  async unreadCount(playerId: string) {
    return { unread: await this.db.socialNotification.count({ where: { playerId, readAt: null, deletedAt: null } }) };
  }

  async markRead(playerId: string, id: string) {
    this.assertId(id);
    const updated = await this.db.socialNotification.updateMany({ where: { id, playerId, deletedAt: null, readAt: null }, data: { readAt: new Date() } });
    if (!updated.count) await this.owned(playerId, id);
    return this.unreadCount(playerId);
  }

  async markAllRead(playerId: string, category?: string) {
    await this.db.socialNotification.updateMany({
      where: { playerId, deletedAt: null, readAt: null, ...(category && (CATEGORIES as readonly string[]).includes(category) ? { category } : {}) },
      data: { readAt: new Date() },
    });
    return this.unreadCount(playerId);
  }

  async markOpened(playerId: string, id: string) {
    this.assertId(id);
    const now = new Date();
    await this.owned(playerId, id);
    await this.db.socialNotification.updateMany({ where: { id, playerId, openedAt: null }, data: { openedAt: now } });
    await this.db.socialNotification.updateMany({ where: { id, playerId, readAt: null }, data: { readAt: now } });
    return this.unreadCount(playerId);
  }

  /** Soft delete keeps the dedupe key so the same event cannot reappear. */
  async remove(playerId: string, id: string) {
    this.assertId(id);
    await this.owned(playerId, id);
    await this.db.socialNotification.updateMany({ where: { id, playerId }, data: { deletedAt: new Date(), readAt: new Date() } });
    return this.unreadCount(playerId);
  }

  private assertId(id: string) {
    if (!UUID.test(id)) throw new ApiError(400, 'INVALID_NOTIFICATION', 'Notification id is invalid.');
  }

  private async owned(playerId: string, id: string) {
    const row = await this.db.socialNotification.findFirst({ where: { id, playerId, deletedAt: null }, select: { id: true } });
    if (!row) throw new ApiError(404, 'NOTIFICATION_NOT_FOUND', 'Notification not found.');
  }
}
