import {
  ArgumentsHost, Catch, ExceptionFilter, HttpException, Logger, ValidationPipe,
} from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import type { Request, Response, NextFunction } from 'express';

export class ApiError extends HttpException {
  constructor(status: number, readonly code: string, message: string) {
    super(message, status);
  }
}

type RequestContext = Request & { requestId?: string };

export function requestId(req: RequestContext, res: Response, next: NextFunction) {
  req.requestId = randomUUID();
  res.setHeader('X-Request-Id', req.requestId);
  next();
}

const standardErrors: Record<number, [string, string]> = {
  400: ['INVALID_REQUEST', 'The request is invalid.'],
  401: ['AUTH_REQUIRED', 'Authentication is required.'],
  403: ['FORBIDDEN', 'This operation is forbidden.'],
  404: ['NOT_FOUND', 'The requested resource was not found.'],
  409: ['CONFLICT', 'The request conflicts with the current state.'],
  413: ['PAYLOAD_TOO_LARGE', 'The request body exceeds the allowed size.'],
  422: ['INVALID_REQUEST', 'The request could not be processed.'],
  429: ['RATE_LIMITED', 'Too many requests.'],
  503: ['SERVICE_UNAVAILABLE', 'The service is temporarily unavailable.'],
};

@Catch()
export class ApiExceptionFilter implements ExceptionFilter {
  private readonly logger = new Logger(ApiExceptionFilter.name);

  catch(exception: unknown, host: ArgumentsHost): void {
    const ctx = host.switchToHttp();
    const req = ctx.getRequest<RequestContext>();
    const res = ctx.getResponse<Response>();
    const status = exception instanceof HttpException ? exception.getStatus()
      : typeof exception === 'object' && exception !== null && 'type' in exception
        ? ({ 'entity.parse.failed': 400, 'entity.too.large': 413 }[String(exception.type)] ?? 500)
        : 500;
    const [code, message] = exception instanceof ApiError
      ? [exception.code, exception.message]
      : standardErrors[status] ?? ['INTERNAL_ERROR', 'An unexpected server error occurred.'];
    if (status >= 500) {
      this.logger.error({ event: 'request_failed', requestId: req.requestId, status,
        method: req.method, type: exception instanceof Error ? exception.name : typeof exception });
    }
    if (!res.headersSent) {
      res.status(status).json({ error: { code, message, requestId: req.requestId ?? randomUUID() } });
    }
  }
}

export function validationPipe(): ValidationPipe {
  return new ValidationPipe({
    transform: true,
    whitelist: true,
    forbidNonWhitelisted: true,
    forbidUnknownValues: true,
    validationError: { target: false, value: false },
    exceptionFactory: () => new ApiError(400, 'INVALID_REQUEST', 'The request is invalid.'),
  });
}
