import { Body, Controller, Post, Req, UseGuards } from '@nestjs/common';
import type { Request } from 'express';
import { AuthGuard, CurrentPlayer, type AuthenticatedPlayer } from '../auth/auth.guard';
import { ApiError } from '../common/http';
import { RedisService } from '../common/redis.service';
import { Config } from '../config/config';
import { AnalyticsService } from './analytics.service';

@Controller('analytics')
@UseGuards(AuthGuard)
export class AnalyticsController {
  constructor(private readonly config: Config, private readonly redis: RedisService, private readonly analytics: AnalyticsService) {}

  @Post('events')
  async events(@CurrentPlayer() player: AuthenticatedPlayer, @Req() req: Request & {rawBody?: Buffer}, @Body() body: unknown) {
    this.config.require('FEATURE_ANALYTICS_INGESTION');
    if ((req.rawBody?.length ?? Buffer.byteLength(JSON.stringify(body ?? null)))>32_768) {
      throw new ApiError(413,'ANALYTICS_TOO_LARGE','The analytics batch is too large.');
    }
    await this.redis.rate('analytics',player.id,6);
    return this.analytics.ingest(player.id,body);
  }
}
