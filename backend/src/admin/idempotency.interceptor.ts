import { Injectable, type CallHandler, type ExecutionContext, type NestInterceptor } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import type { Response } from 'express';
import { createHash } from 'node:crypto';
import { from, lastValueFrom, type Observable } from 'rxjs';
import { ApiError } from '../common/http';
import { PrismaService } from '../common/prisma.service';
import { bodyHash } from './admin-auth';
import type { AdminRequest } from './admin-context';

const KEY = /^[A-Za-z0-9_-]{8,96}$/;

/**
 * Every admin mutation carries an Idempotency-Key. Same key + same request → stored response (Idempotent-Replay: true);
 * same key + different request → 422; same key while the first is still running → 409.
 */
@Injectable()
export class AdminIdempotencyInterceptor implements NestInterceptor {
  constructor(private readonly db: PrismaService) {}

  intercept(context: ExecutionContext, next: CallHandler): Observable<unknown> {
    const request = context.switchToHttp().getRequest<AdminRequest>();
    if (request.method === 'GET' || request.method === 'HEAD') return next.handle();
    return from(this.run(request, context.switchToHttp().getResponse<Response>(), next));
  }

  private async run(request: AdminRequest, response: Response, next: CallHandler): Promise<unknown> {
    const actor = request.admin;
    if (!actor) throw new ApiError(401, 'ADMIN_AUTH_REQUIRED', 'Administrative authentication is required.');
    const raw = request.headers['idempotency-key'];
    const key = typeof raw === 'string' ? raw.trim() : '';
    if (!KEY.test(key)) {
      throw new ApiError(400, 'IDEMPOTENCY_KEY_REQUIRED', 'Mutations require an Idempotency-Key header (8-96 characters).');
    }
    const path = request.originalUrl;
    const requestHash = createHash('sha256')
      .update(`${request.method}\n${path}\n${actor.actorId}\n${bodyHash(request.rawBody ?? '')}`).digest('hex');
    const id = { keyId_idempotencyKey: { keyId: actor.keyId, idempotencyKey: key } };
    try {
      await this.db.adminIdempotencyKey.create({
        data: { keyId: actor.keyId, idempotencyKey: key, actorId: actor.actorId, method: request.method, path: path.slice(0, 256), requestHash, status: 'IN_PROGRESS' },
      });
    } catch (error) {
      if (!(error instanceof Prisma.PrismaClientKnownRequestError) || error.code !== 'P2002') throw error;
      const existing = await this.db.adminIdempotencyKey.findUnique({ where: id });
      if (!existing) throw new ApiError(409, 'IDEMPOTENCY_CONFLICT', 'Retry the request.');
      if (existing.requestHash !== requestHash) {
        throw new ApiError(422, 'IDEMPOTENCY_KEY_REUSED', 'This Idempotency-Key was used for a different request.');
      }
      if (existing.status !== 'COMPLETED') {
        throw new ApiError(409, 'IDEMPOTENCY_IN_PROGRESS', 'The original request is still being processed.');
      }
      response.status(existing.statusCode ?? 200);
      response.setHeader('Idempotent-Replay', 'true');
      return existing.response;
    }
    let result: unknown;
    try {
      result = await lastValueFrom(next.handle(), { defaultValue: null });
    } catch (error) {
      await this.db.adminIdempotencyKey.delete({ where: id }).catch(() => undefined);
      throw error;
    }
    // The domain transaction may already have committed. Keep the reservation if recording fails.
    await this.db.adminIdempotencyKey.update({
      where: id,
      data: { status: 'COMPLETED', statusCode: response.statusCode, response: plain(result) },
    });
    return result;
  }
}

function plain(value: unknown): Prisma.InputJsonValue {
  return JSON.parse(JSON.stringify(value ?? null, (_key, item: unknown) => typeof item === 'bigint' ? item.toString() : item)) as Prisma.InputJsonValue;
}
