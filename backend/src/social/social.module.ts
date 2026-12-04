import {
  Body, Controller, Delete, Get, Module, Param, Patch, Post, Query, UseGuards, forwardRef,
} from '@nestjs/common';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { CompetitionModule } from '../competitive-runs/competition.module';
import { DuelsService } from './duels.service';
import { PresenceService } from './presence.service';
import { SocialService } from './social.service';

@Controller('friends')
@UseGuards(AuthGuard)
class FriendsController {
  constructor(private readonly social: SocialService) {}

  @Get()
  list(
    @CurrentPlayer() player: AuthenticatedPlayer,
    @Query('sort') sort?: string,
  ) {
    return this.social.friends(player.id, sort ?? 'online');
  }

  @Get('me/code')
  code(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.myCode(player.id);
  }

  @Get('summary')
  summary(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.summary(player.id);
  }

  @Get('search')
  search(
    @CurrentPlayer() player: AuthenticatedPlayer,
    @Query('q') query = '',
  ) {
    return this.social.search(player.id, query);
  }

  @Get('requests')
  requests(
    @CurrentPlayer() player: AuthenticatedPlayer,
    @Query('direction') direction?: string,
  ) {
    if (direction === 'outgoing') return this.social.requests(player.id, false);
    return this.social.requests(player.id, true);
  }

  @Get('requests/incoming')
  incoming(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.requests(player.id, true);
  }

  @Get('requests/outgoing')
  outgoing(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.requests(player.id, false);
  }

  @Post('requests')
  invite(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: unknown) {
    return this.social.inviteFriend(player.id, body);
  }

  @Post('requests/:id/accept')
  accept(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.respondFriend(player.id, id, 'ACCEPTED');
  }

  @Post('requests/:id/decline')
  decline(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.respondFriend(player.id, id, 'DECLINED');
  }

  @Delete('requests/:id')
  cancel(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.respondFriend(player.id, id, 'CANCELLED');
  }

  @Get('blocked')
  blocked(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.blocked(player.id);
  }

  @Post('block')
  block(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: unknown) {
    return this.social.block(player.id, body);
  }

  @Delete('block/:playerId')
  unblock(@CurrentPlayer() player: AuthenticatedPlayer, @Param('playerId') playerId: string) {
    return this.social.unblock(player.id, playerId);
  }

  @Get('notifications')
  notifications(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.notifications(player.id);
  }

  @Post('notifications/read')
  readNotifications(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.markNotificationsRead(player.id);
  }

  @Delete(':id')
  remove(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.removeFriend(player.id, id);
  }
}

@Controller('social')
@UseGuards(AuthGuard)
class SocialPrivacyController {
  constructor(private readonly social: SocialService) {}

  @Get('privacy')
  privacy(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.privacy(player.id);
  }

  @Patch('privacy')
  update(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: unknown) {
    return this.social.updatePrivacy(player.id, body);
  }
}

@Controller('presence')
@UseGuards(AuthGuard)
class PresenceController {
  constructor(private readonly social: SocialService) {}

  @Post('heartbeat')
  heartbeat(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: unknown) {
    return this.social.heartbeat(player.id, body);
  }
}

@Controller('players')
@UseGuards(AuthGuard)
class PublicProfileController {
  constructor(private readonly social: SocialService) {}

  @Get('me/blocks')
  blocks(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.social.blocked(player.id);
  }

  @Get(':id/public-profile')
  profile(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.social.publicProfile(player.id, id);
  }
}

@Controller('duels')
@UseGuards(AuthGuard)
class DuelsController {
  constructor(private readonly duels: DuelsService) {}

  @Get()
  list(
    @CurrentPlayer() player: AuthenticatedPlayer,
    @Query('filter') filter?: string,
  ) {
    return this.duels.list(player.id, filter);
  }

  @Get('summary')
  summary(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.duels.summary(player.id);
  }

  @Get('stats')
  stats(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.duels.stats(player.id);
  }

  @Get('incoming')
  incoming(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.duels.list(player.id, 'incoming');
  }

  @Get('outgoing')
  outgoing(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.duels.list(player.id, 'outgoing');
  }

  @Get('history')
  history(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.duels.list(player.id, 'history');
  }

  @Get('head-to-head/:playerId')
  headToHead(
    @CurrentPlayer() player: AuthenticatedPlayer,
    @Param('playerId') otherId: string,
  ) {
    return this.duels.headToHead(player.id, otherId);
  }

  @Post()
  inviteLegacy(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: unknown) {
    return this.duels.invite(player.id, body);
  }

  @Post('invite')
  invite(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: unknown) {
    return this.duels.invite(player.id, body);
  }

  @Get(':id')
  details(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.duels.duel(player.id, id);
  }

  @Get(':id/result')
  result(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.duels.duel(player.id, id);
  }

  @Post(':id/accept')
  accept(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.duels.respond(player.id, id, 'ACCEPTED');
  }

  @Post(':id/decline')
  decline(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.duels.respond(player.id, id, 'DECLINED');
  }

  @Post(':id/cancel')
  cancel(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.duels.respond(player.id, id, 'CANCELLED');
  }

  @Post(':id/start')
  start(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.duels.start(player.id, id);
  }

  @Post(':id/rematch')
  rematch(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    return this.duels.rematch(player.id, id);
  }
}

@Module({
  imports: [forwardRef(() => CompetitionModule)],
  controllers: [
    FriendsController, SocialPrivacyController, PresenceController,
    PublicProfileController, DuelsController,
  ],
  providers: [SocialService, PresenceService, DuelsService],
  exports: [SocialService, PresenceService, DuelsService],
})
export class SocialModule {}
