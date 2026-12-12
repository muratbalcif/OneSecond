import {
  Body, Controller, Get, Headers, HttpCode, Ip, Post, Req, UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { IsEmail, IsIn, IsString, MaxLength, MinLength } from 'class-validator';
import type { Request } from 'express';
import { AuthGuard, CurrentPlayer, type AuthenticatedPlayer } from './auth.guard';
import { RecoveryEmailService, type MailLanguage } from './recovery-email.service';
import { UsernameAuthService } from './username-auth.service';

class UsernamePasswordDto {
  @IsString() @MinLength(3) @MaxLength(20) username!: string;
  @IsString() @MinLength(6) @MaxLength(128) password!: string;
}

class ChangePasswordDto {
  @IsString() @MinLength(6) @MaxLength(128) current_password!: string;
  @IsString() @MinLength(6) @MaxLength(128) new_password!: string;
}

class ResetPasswordDto {
  @IsString() @MinLength(3) @MaxLength(20) username!: string;
  @IsString() @MinLength(8) @MaxLength(64) recovery_code!: string;
  @IsString() @MinLength(6) @MaxLength(128) new_password!: string;
}

class PasswordOnlyDto {
  @IsString() @MinLength(6) @MaxLength(128) password!: string;
}

class RecoveryEmailDto extends PasswordOnlyDto {
  @IsEmail() @MaxLength(254) email!: string;
  @IsIn(['en', 'tr']) language!: MailLanguage;
}

class RequestResetDto {
  @IsString() @MinLength(3) @MaxLength(20) username!: string;
  @IsIn(['en', 'tr']) language!: MailLanguage;
}

@ApiTags('auth')
@Controller('auth')
export class UsernameAuthController {
  constructor(
    private readonly auth: UsernameAuthService,
    private readonly recoveryEmail: RecoveryEmailService,
  ) {}

  @Post('register')
  @HttpCode(200)
  register(
    @Body() body: UsernamePasswordDto,
    @Headers('authorization') authorization: string | undefined,
    @Ip() ip: string,
  ) {
    return this.auth.register(body, authorization, ip || 'unknown');
  }

  @Post('login')
  @HttpCode(200)
  login(@Body() body: UsernamePasswordDto, @Ip() ip: string) {
    return this.auth.login(body, ip || 'unknown');
  }

  @Post('guest-upgrade')
  @HttpCode(200)
  @ApiBearerAuth()
  @UseGuards(AuthGuard)
  guestUpgrade(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: UsernamePasswordDto) {
    return this.auth.guestUpgrade(player, body);
  }

  @Post('recovery/reset-password')
  @HttpCode(200)
  resetPassword(@Body() body: ResetPasswordDto, @Ip() ip: string) {
    return this.auth.resetPassword(body, ip || 'unknown');
  }

  @Post('change-password')
  @HttpCode(200)
  @ApiBearerAuth()
  @UseGuards(AuthGuard)
  changePassword(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: ChangePasswordDto) {
    return this.auth.changePassword(player, body);
  }

  @Post('recovery/regenerate')
  @HttpCode(200)
  @ApiBearerAuth()
  @UseGuards(AuthGuard)
  regenerate(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: PasswordOnlyDto) {
    return this.auth.regenerateRecovery(player, body);
  }

  @Post('recovery/request-reset')
  @HttpCode(200)
  requestReset(@Body() body: RequestResetDto, @Ip() ip: string) {
    return this.recoveryEmail.requestReset(body, ip || 'unknown');
  }

  @Post('recovery/email')
  @HttpCode(200)
  @ApiBearerAuth()
  @UseGuards(AuthGuard)
  startEmail(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: RecoveryEmailDto) {
    return this.recoveryEmail.start(player, body);
  }

  @Post('recovery/email/verify')
  @HttpCode(200)
  @ApiBearerAuth()
  @UseGuards(AuthGuard)
  verifyEmail(@CurrentPlayer() player: AuthenticatedPlayer) {
    return this.recoveryEmail.verify(player);
  }

  @Post('recovery/email/remove')
  @HttpCode(200)
  @ApiBearerAuth()
  @UseGuards(AuthGuard)
  removeEmail(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: PasswordOnlyDto) {
    return this.recoveryEmail.remove(player, body);
  }

  @Post('logout-all')
  @HttpCode(200)
  @ApiBearerAuth()
  @UseGuards(AuthGuard)
  logoutAll(@CurrentPlayer() player: AuthenticatedPlayer, @Body() body: PasswordOnlyDto) {
    return this.auth.logoutAll(player, body);
  }

  @Get('me')
  @ApiBearerAuth()
  @UseGuards(AuthGuard)
  me(@CurrentPlayer() player: AuthenticatedPlayer, @Req() _req: Request) {
    return this.auth.me(player);
  }
}
