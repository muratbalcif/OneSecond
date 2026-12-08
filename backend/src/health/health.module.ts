import { Controller, Get, Module } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { ApiError } from '../common/http';
import { Config } from '../config/config';
import { LiveConfigService } from '../admin/live-config.service';

@ApiTags('operations')
@Controller('health')
class HealthController {
  constructor(private readonly prisma: PrismaService, private readonly redis: RedisService) {}

  @Get('live')
  live() { return { status: 'ok' }; }

  @Get('ready')
  async ready() {
    try {
      if (!this.redis.client.isReady) throw new Error('Redis not ready');
      await Promise.all([this.prisma.$queryRaw`SELECT 1`, this.redis.client.ping()]);
      return { status: 'ready' };
    } catch {
      throw new ApiError(503, 'SERVICE_UNAVAILABLE', 'The service is not ready.');
    }
  }
}

@ApiTags('operations')
@Controller('config')
class ConfigController {
  constructor(private readonly config: Config, private readonly live: LiveConfigService) {}

  @Get()
  read() {
    return {
      features: this.config.effectiveFlags(), utcTime: new Date().toISOString(),
      matchmaking: {
        timeout_seconds: this.config.aiPolicy.timeout_seconds ?? this.config.matchmakingTimeoutSeconds,
        bot_fallback_seconds: this.config.aiPolicy.fallback_seconds ?? this.config.matchmakingBotFallbackSeconds,
        ai_battle_round_count: this.config.aiBattleRoundCount,
      },
      live: this.live.publicSnapshot(),
    };
  }
}

@Module({ controllers: [HealthController, ConfigController] })
export class HealthModule {}
