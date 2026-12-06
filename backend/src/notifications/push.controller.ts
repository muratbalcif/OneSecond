import { Body, Controller, Delete, Get, Param, Patch, Post, Put, Query, UseGuards } from '@nestjs/common';
import { IsBoolean, IsIn, IsInt, IsOptional, IsString, Matches, Max, MaxLength, Min } from 'class-validator';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { Config } from '../config/config';
import { CATEGORIES } from './catalog';
import { ACTIVITY_KINDS, EngagementService } from './engagement.service';
import { InboxService } from './inbox.service';
import { PushService } from './push.service';

const PERMISSIONS = ['granted', 'denied', 'not_determined', 'provisional', 'unknown'];
const CLOCK = /^([01]\d|2[0-3]):([0-5]\d)$/;

class RegisterDeviceDto {
  @IsOptional() @IsString() @MaxLength(128) installation_id?: string;
  /** Pre-OS-40 clients send device_id. */
  @IsOptional() @IsString() @MaxLength(128) device_id?: string;
  @IsString() @MaxLength(16) platform!: string;
  @IsOptional() @IsString() @MaxLength(512) push_token?: string;
  @IsOptional() @IsString() @MaxLength(32) app_version?: string;
  @IsOptional() @IsString() @MaxLength(16) build_number?: string;
  @IsOptional() @IsString() @MaxLength(16) locale?: string;
  @IsOptional() @IsString() @MaxLength(64) timezone?: string;
  @IsOptional() @IsIn(PERMISSIONS) permission?: string;
  @IsOptional() @IsBoolean() enabled?: boolean;
}

class UpdateDeviceDto {
  @IsOptional() @IsString() @MaxLength(512) push_token?: string;
  @IsOptional() @IsString() @MaxLength(32) app_version?: string;
  @IsOptional() @IsString() @MaxLength(16) build_number?: string;
  @IsOptional() @IsString() @MaxLength(16) locale?: string;
  @IsOptional() @IsString() @MaxLength(64) timezone?: string;
  @IsOptional() @IsIn(PERMISSIONS) permission?: string;
  @IsOptional() @IsBoolean() enabled?: boolean;
}

class LegacyPreferencesDto {
  @IsOptional() @IsBoolean() social?: boolean;
  @IsOptional() @IsBoolean() duels?: boolean;
  @IsOptional() @IsBoolean() daily?: boolean;
  @IsOptional() @IsBoolean() seasons?: boolean;
  @IsOptional() @IsInt() @Min(0) @Max(23) quiet_hours_start?: number | null;
  @IsOptional() @IsInt() @Min(0) @Max(23) quiet_hours_end?: number | null;
  @IsOptional() @IsInt() @Min(0) @Max(23) daily_reminder_hour?: number;
  @IsOptional() @IsString() timezone?: string;
}

class PreferencesPatchDto {
  @IsOptional() @IsBoolean() enabled?: boolean;
  @IsOptional() @IsBoolean() social?: boolean;
  @IsOptional() @IsBoolean() duels?: boolean;
  @IsOptional() @IsBoolean() challenges?: boolean;
  @IsOptional() @IsBoolean() rewards?: boolean;
  @IsOptional() @IsBoolean() seasons?: boolean;
  @IsOptional() @IsBoolean() achievements?: boolean;
  @IsOptional() @IsBoolean() reminders?: boolean;
  @IsOptional() @IsBoolean() announcements?: boolean;
  @IsOptional() @IsBoolean() quiet_hours_enabled?: boolean;
  @IsOptional() @Matches(CLOCK) quiet_hours_start?: string;
  @IsOptional() @Matches(CLOCK) quiet_hours_end?: string;
  @IsOptional() @IsString() @MaxLength(64) timezone?: string;
  @IsOptional() @IsIn(['en', 'tr']) locale?: string;
}

class InboxQuery {
  @IsOptional() @IsString() @MaxLength(128) cursor?: string;
  @IsOptional() @Matches(/^\d{1,2}$/) limit?: string;
  @IsOptional() @IsIn([...CATEGORIES]) category?: string;
  @IsOptional() @IsIn(['true', 'false']) unread?: string;
  @IsOptional() @IsIn(['en', 'tr']) locale?: string;
}

class ReadAllDto {
  @IsOptional() @IsIn([...CATEGORIES]) category?: string;
}

class ActivityDto {
  @IsIn([...ACTIVITY_KINDS]) kind!: string;
  @IsOptional() @IsString() @MaxLength(64) timezone?: string;
  @IsOptional() @IsString() @MaxLength(16) locale?: string;
}


/** Player-scoped endpoints: the player always comes from the verified Firebase token, never from the body. */
@Controller('notifications')
@UseGuards(AuthGuard)
export class PushController {
  constructor(
    private readonly push: PushService,
    private readonly inbox: InboxService,
    private readonly engagement: EngagementService,
    private readonly config: Config,
  ) {}

  /** Legacy path (pre-OS-40 clients) — same behaviour as devices/register. */
  @Post('devices')
  register(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: RegisterDeviceDto) {
    return this.push.registerDevice(player.id, body);
  }

  @Post('devices/register')
  registerV2(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: RegisterDeviceDto) {
    return this.push.registerDevice(player.id, body);
  }

  @Patch('devices/:installationId')
  updateDevice(@CurrentPlayer() player: AuthenticatedPlayer, @Param('installationId') id: string, @Body() body: UpdateDeviceDto) {
    return this.push.updateDevice(player.id, id.slice(0, 128), body);
  }

  @Delete('devices/:installationId')
  unregister(@CurrentPlayer() player: AuthenticatedPlayer, @Param('installationId') id: string) {
    return this.push.unregisterDevice(player.id, id.slice(0, 128));
  }

  @Get('preferences')
  preferences(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.push.preferences(player.id);
  }

  @Put('preferences')
  updatePreferences(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: LegacyPreferencesDto) {
    return this.push.updatePreferences(player.id, body as Record<string, unknown>);
  }

  @Patch('preferences')
  patchPreferences(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: PreferencesPatchDto) {
    this.config.require('FEATURE_NOTIFICATION_PREFERENCES');
    return this.push.patchPreferences(player.id, body as Record<string, unknown>);
  }

  @Get()
  list(@CurrentPlayer() player: AuthenticatedPlayer, @Query() query: InboxQuery) {
    this.config.require('FEATURE_NOTIFICATION_INBOX');
    return this.inbox.list(player.id, query);
  }

  @Get('unread-count')
  unread(@CurrentPlayer() player: AuthenticatedPlayer) {
    this.config.require('FEATURE_NOTIFICATION_INBOX');
    return this.inbox.unreadCount(player.id);
  }

  @Post('read-all')
  readAll(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: ReadAllDto) {
    this.config.require('FEATURE_NOTIFICATION_INBOX');
    return this.inbox.markAllRead(player.id, body.category);
  }

  @Post('activity')
  activity(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: ActivityDto) {
    this.config.require('FEATURE_PUSH_NOTIFICATIONS');
    return this.engagement.recordActivity(player.id, body);
  }

  @Post(':id/read')
  read(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    this.config.require('FEATURE_NOTIFICATION_INBOX');
    return this.inbox.markRead(player.id, id);
  }

  @Post(':id/opened')
  opened(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    this.config.require('FEATURE_NOTIFICATION_INBOX');
    return this.inbox.markOpened(player.id, id);
  }

  @Delete(':id')
  remove(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') id: string) {
    this.config.require('FEATURE_NOTIFICATION_INBOX');
    return this.inbox.remove(player.id, id);
  }
}

// OS-43: campaign administration moved to /api/v1/admin/notifications/* (HMAC + RBAC, src/admin).
