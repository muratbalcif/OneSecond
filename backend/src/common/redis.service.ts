import { Injectable, Logger, type OnApplicationShutdown, type OnModuleInit } from '@nestjs/common';
import { createHash } from 'node:crypto';
import { createClient } from 'redis';
import { Config } from '../config/config';
import { ApiError } from './http';

const RATE_LIMIT = `
local count = redis.call("INCR", KEYS[1])
if count == 1 then redis.call("EXPIRE", KEYS[1], ARGV[1]) end
return count
`;

@Injectable()
export class RedisService implements OnModuleInit, OnApplicationShutdown {
  private readonly logger = new Logger(RedisService.name);
  readonly client: ReturnType<typeof createClient>;

  constructor(private readonly config: Config) {
    this.client = createClient({
      url: config.redisUrl,
      disableOfflineQueue: true,
      socket: { connectTimeout: 3000, reconnectStrategy: (retries) => Math.min(3000, 100 * (retries + 1)) },
    });
    this.client.on('error', () => this.logger.warn({ event: 'redis_connection_error' }));
  }

  onModuleInit(): void {
    void this.client.connect().catch(() => this.logger.error({ event: 'redis_start_failed' }));
  }

  onApplicationShutdown(): void {
    if (this.client.isOpen) this.client.destroy();
  }

  async rate(scope: string, subject: string, maximum: number, windowSeconds = 60): Promise<void> {
    if (!this.config.rateLimitEnabled) return;
    const hash = createHash('sha256').update(subject).digest('hex');
    let count: unknown;
    try {
      count = await this.client.eval(RATE_LIMIT, { keys: [`os:rate:${scope}:${hash}`], arguments: [String(windowSeconds)] });
    } catch {
      throw new ApiError(503, 'SERVICE_UNAVAILABLE', 'The service is temporarily unavailable.');
    }
    if (typeof count !== 'number' || count > maximum) {
      throw new ApiError(429, 'RATE_LIMITED', 'Too many requests.');
    }
  }
}
