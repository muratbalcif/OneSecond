import { Prisma } from '@prisma/client';

/** Best-effort push outbox insert inside an existing transaction (deduped). */
export async function enqueuePushOutbox(
  tx: Prisma.TransactionClient,
  playerId: string,
  kind: string,
  dedupeKey: string,
  payload: Prisma.InputJsonValue = {},
) {
  await tx.pushOutbox.createMany({
    data: [{
      playerId,
      kind,
      dedupeKey: dedupeKey.slice(0, 96),
      payload,
      status: 'PENDING',
      availableAt: new Date(),
    }],
    skipDuplicates: true,
  });
}
