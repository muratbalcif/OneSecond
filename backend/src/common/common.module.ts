import { Global, Module } from '@nestjs/common';
import { Config } from '../config/config';
import { PrismaService } from './prisma.service';
import { RedisService } from './redis.service';

@Global()
@Module({
  providers: [Config, PrismaService, RedisService],
  exports: [Config, PrismaService, RedisService],
})
export class CommonModule {}
