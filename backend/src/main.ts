import 'reflect-metadata';
import { ConsoleLogger, type LogLevel } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { json, type Request, type Response, type NextFunction } from 'express';
import helmet from 'helmet';
import { AppModule } from './app.module';
import { ApiExceptionFilter, ApiError, requestId, validationPipe } from './common/http';
import { RedisService } from './common/redis.service';
import { Config } from './config/config';

export async function createApi(): Promise<NestExpressApplication> {
  const loggerOptions: Record<string, LogLevel[]> = {
    trace: ['fatal', 'error', 'warn', 'log', 'debug', 'verbose'],
    debug: ['fatal', 'error', 'warn', 'log', 'debug'],
    info: ['fatal', 'error', 'warn', 'log'],
    warn: ['fatal', 'error', 'warn'],
    error: ['fatal', 'error'],
  };
  const app = await NestFactory.create<NestExpressApplication>(AppModule, {
    bodyParser: false,
    // OS-43: admin HMAC signatures cover the exact request bytes (req.rawBody).
    rawBody: true,
    logger: new StructuredLogger(loggerOptions[process.env.LOG_LEVEL ?? 'info'] ?? loggerOptions.info),
    abortOnError: false,
  });
  const config = app.get(Config);
  const redis = app.get(RedisService);
  app.setGlobalPrefix('api/v1', { exclude: ['internal/(.*)'] });
  app.disable('x-powered-by');
  if (config.trustProxy) app.set('trust proxy', config.trustProxy);
  app.use(requestId);
  app.use(helmet({ contentSecurityPolicy: config.production ? undefined : false }));
  if (config.allowedOrigins.length) app.enableCors({ origin: [...config.allowedOrigins] });
  // OS-45: support tickets may carry one screenshot (≤600 KB binary, base64 in JSON); every other route keeps bodyLimit.
  app.use('/api/v1/support', json({ limit: 900_000, inflate: false }));
  app.useBodyParser('json', { limit: config.bodyLimit, inflate: false });
  app.use((_req: Request, res: Response, next: NextFunction) => {
    res.setHeader('Cache-Control', 'no-store');
    next();
  });
  app.use((req: Request, _res: Response, next: NextFunction) => {
    if (req.path.startsWith('/api/v1/health/')) { next(); return; }
    void redis.rate('ip', req.ip ?? req.socket.remoteAddress ?? 'unknown', config.ipRequestsPerMinute)
      .then(() => next())
      .catch((error: unknown) => next(error));
  });
  app.useGlobalFilters(new ApiExceptionFilter());
  app.useGlobalPipes(validationPipe());

  const openApi = new DocumentBuilder().setTitle('Reflex Rush API').setVersion('1.0.0')
    .addBearerAuth().build();
  const document = SwaggerModule.createDocument(app, openApi);
  SwaggerModule.setup('docs', app, document, {
    ui: !config.production,
    // Keep OpenAPI JSON off the public edge in production.
    raw: config.production ? false : ['json'],
    jsonDocumentUrl: '/api/v1/openapi.json',
  });

  // Map Express body-parser and middleware errors through the same HTTP envelope.
  app.use((error: unknown, _req: Request, res: Response, next: NextFunction) => {
    if (res.headersSent) { next(error); return; }
    const requestIdValue = res.getHeader('X-Request-Id');
    const bodyType = typeof error === 'object' && error !== null && 'type' in error ? error.type : undefined;
    const failure = error instanceof ApiError ? error
      : bodyType === 'entity.too.large' ? new ApiError(413, 'PAYLOAD_TOO_LARGE', 'The request body exceeds the allowed size.')
      : bodyType === 'entity.parse.failed' || bodyType === 'encoding.unsupported'
        ? new ApiError(400, 'INVALID_REQUEST', 'The request is invalid.')
        : new ApiError(500, 'INTERNAL_ERROR', 'An unexpected server error occurred.');
    res.status(failure.getStatus()).json({
      error: { code: failure.code, message: failure.message, requestId: requestIdValue },
    });
  });
  app.enableShutdownHooks();
  return app;
}

class StructuredLogger extends ConsoleLogger {
  constructor(private readonly levels?: LogLevel[]) { super({ json: true, logLevels: levels }); }

  override log(message: unknown, ..._optional: unknown[]): void { this.write('log', message); }
  override error(message: unknown, ..._optional: unknown[]): void { this.write('error', message); }
  override warn(message: unknown, ..._optional: unknown[]): void { this.write('warn', message); }
  override debug(message: unknown, ..._optional: unknown[]): void { this.write('debug', message); }
  override verbose(message: unknown, ..._optional: unknown[]): void { this.write('verbose', message); }
  override fatal(message: unknown, ..._optional: unknown[]): void { this.write('fatal', message); }

  private write(level: LogLevel, value: unknown): void {
    if (this.levels && !this.levels.includes(level)) return;
    let event = 'framework_event';
    const publicFields: Record<string, unknown> = {};
    if (value && typeof value === 'object' && 'event' in value && typeof value.event === 'string') {
      event = value.event;
      for (const field of ['requestId', 'method', 'status', 'type'] as const) {
        if (field in value) publicFields[field] = (value as Record<string, unknown>)[field];
      }
    }
    process.stderr.write(JSON.stringify({ timestamp: new Date().toISOString(), level, event, ...publicFields }) + '\n');
  }
}

async function main(): Promise<void> {
  const app = await createApi();
  try {
    await app.listen(app.get(Config).port, '0.0.0.0');
  } catch (error) {
    await app.close();
    throw error;
  }
}

if (require.main === module) {
  void main().catch((error: unknown) => {
    process.stderr.write(JSON.stringify({
      event: 'startup_failed',
      type: error instanceof Error ? error.name : typeof error,
    }) + '\n');
    process.exitCode = 1;
  });
}
