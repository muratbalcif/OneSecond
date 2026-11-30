import { Body, Controller, Get, Module, Post, Query, UseGuards } from '@nestjs/common';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { CloudSyncService } from './cloud-sync.service';

@Controller('sync')
@UseGuards(AuthGuard)
class CloudSyncController {
  constructor(private readonly sync: CloudSyncService) {}

  @Post('push') push(@CurrentPlayer() player: AuthenticatedPlayer, @Body() payload: unknown) {
    return this.sync.push(player.id, payload);
  }

  @Get('pull') pull(@CurrentPlayer() player: AuthenticatedPlayer, @Query('deviceId') device: string,
    @Query('afterRevision') revision = '0') {
    return this.sync.pull(player.id, device, revision);
  }
}

@Module({ controllers: [CloudSyncController], providers: [CloudSyncService] })
export class CloudSyncModule {}
