import { Body, Controller, Delete, Get, Param, Post, Put, UseGuards } from '@nestjs/common';
import { IsBoolean, IsInt, IsObject, IsOptional, IsString, Max, Min } from 'class-validator';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { PushService } from './push.service';

class RegisterDeviceDto {
  @IsString() device_id!: string;
  @IsString() platform!: string;
  @IsOptional() @IsString() push_token?: string;
  @IsOptional() @IsString() app_version?: string;
}

class PreferencesDto {
  @IsOptional() @IsBoolean() social?: boolean;
  @IsOptional() @IsBoolean() duels?: boolean;
  @IsOptional() @IsBoolean() daily?: boolean;
  @IsOptional() @IsBoolean() seasons?: boolean;
  @IsOptional() @IsInt() @Min(0) @Max(23) quiet_hours_start?: number | null;
  @IsOptional() @IsInt() @Min(0) @Max(23) quiet_hours_end?: number | null;
  @IsOptional() @IsInt() @Min(0) @Max(23) daily_reminder_hour?: number;
  @IsOptional() @IsString() timezone?: string;
}

@Controller('notifications')
@UseGuards(AuthGuard)
export class PushController {
  constructor(private readonly push: PushService) {}

  @Post('devices')
  register(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: RegisterDeviceDto) {
    return this.push.registerDevice(player.id, body);
  }

  @Delete('devices/:deviceId')
  unregister(@CurrentPlayer() player: AuthenticatedPlayer, @Param('deviceId') deviceId: string) {
    return this.push.unregisterDevice(player.id, deviceId);
  }

  @Get('preferences')
  preferences(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.push.preferences(player.id);
  }

  @Put('preferences')
  updatePreferences(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: PreferencesDto) {
    return this.push.updatePreferences(player.id, body as Record<string, unknown>);
  }
}
