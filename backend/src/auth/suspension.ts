import type { Prisma } from '@prisma/client';
import { ApiError } from '../common/http';

/** OS-43A: a suspension is active from startsAt until endsAt (null = permanent) unless lifted. */
export function activeSuspension(now = new Date()): Prisma.PlayerSuspensionWhereInput {
  return { liftedAt: null, startsAt: { lte: now }, OR: [{ endsAt: null }, { endsAt: { gt: now } }] };
}

export function suspendedError(endsAt: Date | null): ApiError {
  return new ApiError(403, 'PLAYER_SUSPENDED', endsAt
    ? `This account is suspended until ${endsAt.toISOString()}.`
    : 'This account is suspended.');
}
