import { Controller, Get, Module } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { PrismaService } from '../common/prisma.service';
import { RedisService } from '../common/redis.service';
import { ApiError } from '../common/http';
import { Config } from '../config/config';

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
  constructor(private readonly config: Config) {}

  @Get()
  read() { return { features: this.config.flags, utcTime: new Date().toISOString() }; }
}

@Module({ controllers: [HealthController, ConfigController] })
export class HealthModule {}
