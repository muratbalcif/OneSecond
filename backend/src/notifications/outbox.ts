import { Prisma } from '@prisma/client';
import { CATALOG, catalogType, categoryOf, deepLink, type NotificationType } from './catalog';

/**
 * Durable push outbox insert inside the caller's transaction (deduped on playerId+kind+dedupeKey), so the push
 * exists if and only if the domain change commits. Inbox-only kinds (no catalog push) are not queued.
 */
export async function enqueuePushOutbox(
  tx: Prisma.TransactionClient,
  playerId: string,
  kind: string,
  dedupeKey: string,
  payload: Prisma.InputJsonValue = {},
  options: { availableAt?: Date; campaignId?: string } = {},
) {
  const type = catalogType(kind);
  if (!type || !CATALOG[type].push) return;
  const entry = CATALOG[type];
  const availableAt = options.availableAt ?? new Date();
  await tx.pushOutbox.createMany({
    data: [{
      playerId,
      kind,
      dedupeKey: dedupeKey.slice(0, 96),
      payload: sanitizePayload(payload),
      status: 'PENDING',
      availableAt,
      category: entry.category,
      engagement: entry.engagement,
      expiresAt: new Date(availableAt.getTime() + entry.ttlSeconds * 1000),
      templateVersion: entry.version,
      campaignId: options.campaignId ?? null,
    }],
    skipDuplicates: true,
  });
}

/** Inbox row + push in one transaction, for OS-40 event types raised outside the legacy notify() helpers. */
export async function raiseNotification(
  tx: Prisma.TransactionClient,
  playerId: string,
  type: NotificationType,
  dedupeKey: string,
  payload: Record<string, unknown> = {},
  options: { availableAt?: Date; inbox?: boolean; campaignId?: string } = {},
) {
  const safe = sanitizePayload(payload) as Record<string, unknown>;
  if (options.inbox !== false) {
    const link = deepLink(type, null, safe);
    await tx.socialNotification.createMany({
      data: [{
        playerId, kind: type, dedupeKey: dedupeKey.slice(0, 96), payload: safe as Prisma.InputJsonValue,
        category: categoryOf(type), destination: link.destination, entityId: link.entity_id || null,
      }],
      skipDuplicates: true,
    });
  }
  await enqueuePushOutbox(tx, playerId, type, dedupeKey, safe as Prisma.InputJsonValue, options);
}

/** Drops secret-looking keys (token|secret|password|authorization|receipt) and non-scalar values. */
export function sanitizePayload(payload: unknown): Prisma.InputJsonValue {
  const blocked = /token|secret|password|authorization|receipt|credential|private/i;
  const out: Record<string, unknown> = {};
  if (!payload || typeof payload !== 'object' || Array.isArray(payload)) return out as Prisma.InputJsonValue;
  for (const [key, value] of Object.entries(payload as Record<string, unknown>)) {
    if (blocked.test(key)) continue;
    if (typeof value === 'string') out[key] = value.slice(0, 240);
    else if (typeof value === 'number' || typeof value === 'boolean' || value === null) out[key] = value;
  }
  return out as Prisma.InputJsonValue;
}
