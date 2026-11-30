import { Body, Controller, Delete, Get, Headers, HttpCode, Module, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { AuthGuard, CurrentPlayer, type AuthenticatedPlayer } from '../auth/auth.guard';
import { FirebaseService } from '../auth/firebase.service';
import { ProfilePatch } from './profile.dto';
import { PlayersService } from './players.service';

@ApiTags('auth')
@ApiBearerAuth()
@Controller('auth')
class BootstrapController {
  constructor(private readonly firebase: FirebaseService, private readonly players: PlayersService) {}

  @Post('bootstrap')
  @HttpCode(200)
  async bootstrap(@Headers('authorization') token?: string) {
    return this.players.bootstrap(await this.firebase.verify(token));
  }
}

@ApiTags('players')
@ApiBearerAuth()
@UseGuards(AuthGuard)
@Controller('players')
class PlayersController {
  constructor(private readonly players: PlayersService) {}

  @Get('me')
  me(@CurrentPlayer() player: AuthenticatedPlayer) { return this.players.me(player); }

  @Patch('me')
  update(@CurrentPlayer() player: AuthenticatedPlayer, @Body() patch: ProfilePatch) {
    return this.players.update(player, patch);
  }

  @Post('me/export')
  @HttpCode(200)
  export(@CurrentPlayer() player: AuthenticatedPlayer) { return this.players.exportData(player); }

  @Delete('me')
  delete(@CurrentPlayer() player: AuthenticatedPlayer) { return this.players.deleteAccount(player); }

  @Get(':publicCode')
  lookup(@CurrentPlayer() player: AuthenticatedPlayer, @Param('publicCode') code: string) {
    return this.players.lookup(player, code);
  }
}

@Module({ controllers: [BootstrapController, PlayersController], providers: [PlayersService] })
export class PlayersModule {}
