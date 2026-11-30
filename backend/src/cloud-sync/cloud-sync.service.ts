import { Injectable } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { createHash } from 'node:crypto';
import { PrismaService } from '../common/prisma.service';
import { Config } from '../config/config';
import { ApiError } from '../common/http';

const MAX_BATCH = 32;
const MAX_COUNTER = 100_000_000;
const preferences = new Set(['language', 'high_contrast', 'reduced_motion', 'one_handed', 'round_duration_ms']);
const statistics = new Set(['total_completed_runs', 'total_successful_rounds', 'total_failed_rounds',
  'longest_correct_streak', 'total_active_playtime_ms']);
type Values = Record<string, string | number | boolean>;

function invalid(): never {
  throw new ApiError(400, 'INVALID_SYNC_OPERATION', 'The synchronization operation is invalid.');
}

function object(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return invalid();
  return value as Record<string, unknown>;
}

function identifier(value: unknown): string {
  if (typeof value !== 'string' || !/^[a-zA-Z0-9_-]{8,128}$/.test(value)) return invalid();
  return value;
}

function number(value: unknown, upper: number): number {
  if (typeof value !== 'number' || !Number.isSafeInteger(value) || value < 0 || value > upper) return invalid();
  return value;
}

function projection(kind: string, raw: unknown): Values {
  const payload = object(raw);
  const entries = Object.entries(payload);
  if (entries.length === 0 || entries.length > 5) return invalid();
  const normalized: Values = {};
  for (const [key, value] of entries.sort(([a], [b]) => a < b ? -1 : a > b ? 1 : 0)) {
    if (kind === 'local_statistics' && statistics.has(key)) {
      normalized[key] = number(value, key === 'total_active_playtime_ms' ? 1_000_000_000_000 : MAX_COUNTER);
    } else if (kind === 'preferences' && preferences.has(key)) {
      if (key === 'language' && (value === 'tr' || value === 'en')) normalized[key] = value;
      else if (key === 'round_duration_ms' && typeof value === 'number' &&
        [1000, 2000, 3000, 4000, 5000].includes(value)) normalized[key] = value;
      else if (key !== 'language' && key !== 'round_duration_ms' && typeof value === 'boolean') normalized[key] = value;
      else return invalid();
    } else return invalid();
  }
  return normalized;
}

export function parseBatch(value: unknown) {
  const body = object(value);
  const deviceId = identifier(body.deviceId);
  if (!Array.isArray(body.operations) || body.operations.length > MAX_BATCH || body.operations.length < 1) return invalid();
  return {
    deviceId, operations: body.operations.map((raw: unknown) => {
      const operation = object(raw);
      const operationId = identifier(operation.operationId);
      const operationType = operation.operationType;
      const schemaVersion = operation.schemaVersion;
      if (schemaVersion !== 1 || (operationType !== 'preferences' && operationType !== 'local_statistics')) return invalid();
      const baseRevision = number(operation.baseRevision, 2_147_483_646);
      return { operationId, operationType, schemaVersion, baseRevision, payload: projection(operationType, operation.payload) };
    }),
  };
}

@Injectable()
export class CloudSyncService {
  constructor(private readonly db: PrismaService, private readonly config: Config) {}

  async push(playerId: string, raw: unknown) {
    this.config.require('FEATURE_CLOUD_SYNC');
    const { deviceId, operations } = parseBatch(raw);
    for (let attempt = 0; ; attempt += 1) {
      try {
        return await this.db.$transaction(async (tx) => {
          await tx.playerDevice.upsert({ where: { playerId_deviceId: { playerId, deviceId } },
            create: { playerId, deviceId }, update: { updatedAt: new Date() } });
          const progress = await tx.playerProgression.upsert({ where: { playerId },
            create: { playerId }, update: {} });
          const receipt = [];
          let revision = progress.revision;
          for (const operation of operations) {
            const digest = createHash('sha256').update(JSON.stringify({ deviceId, ...operation })).digest('hex');
            const old = await tx.syncOperation.findUnique({ where: { playerId_id: { playerId, id: operation.operationId } } });
            if (old) {
              if (old.digest !== digest) throw new ApiError(409, 'SYNC_OPERATION_CONFLICT', 'The operation ID was already used.');
              receipt.push({ operationId: old.id, revision: old.revision });
              continue;
            }
            if (operation.baseRevision > revision || (operation.operationType === 'preferences' &&
              operation.baseRevision !== progress.revision)) {
              throw new ApiError(409, 'SYNC_REVISION_CONFLICT', 'Pull the current revision before resubmitting preferences.');
            }
            revision += 1;
            const row = await tx.syncOperation.create({ data: { playerId, id: operation.operationId, deviceId,
              digest, revision, payload: operation } });
            receipt.push({ operationId: row.id, revision: row.revision });
          }
          if (revision !== progress.revision) {
            await tx.playerProgression.update({ where: { playerId }, data: { revision } });
          }
          return { revision, receipt };
        }, { isolationLevel: 'Serializable' });
      } catch (error) {
        if (!(error instanceof Prisma.PrismaClientKnownRequestError) ||
            !['P2034', 'P2002'].includes(error.code) || attempt === 3) throw error;
      }
    }
  }

  async pull(playerId: string, device: string, cursor: string) {
    this.config.require('FEATURE_CLOUD_SYNC');
    identifier(device);
    if (typeof cursor !== 'string' || !/^\d{1,10}$/.test(cursor)) return invalid();
    const afterRevision = number(Number(cursor), 2_147_483_647);
    const rows = await this.db.syncOperation.findMany({ where: { playerId, revision: { gt: afterRevision } },
      orderBy: { revision: 'asc' }, take: MAX_BATCH + 1 });
    const page = rows.slice(0, MAX_BATCH);
    return { revision: page.at(-1)?.revision ?? afterRevision, hasMore: rows.length > MAX_BATCH,
      operations: page.map((row) => ({ revision: row.revision, deviceId: row.deviceId, operation: row.payload })) };
  }
}
