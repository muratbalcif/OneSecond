import { Global, Module } from '@nestjs/common';
import { Config } from '../config/config';
import { LiveConfigService } from '../admin/live-config.service';
import { PrismaService } from './prisma.service';
import { RedisService } from './redis.service';

@Global()
@Module({
  providers: [Config, PrismaService, RedisService, LiveConfigService],
  exports: [Config, PrismaService, RedisService, LiveConfigService],
})
export class CommonModule {}
