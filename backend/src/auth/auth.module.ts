import { Global, Module } from '@nestjs/common';
import { AuthGuard } from './auth.guard';
import { FirebaseService } from './firebase.service';
import { RecoveryEmailService } from './recovery-email.service';
import { UsernameAuthController } from './username-auth.controller';
import { UsernameAuthService } from './username-auth.service';

@Global()
@Module({
  controllers: [UsernameAuthController],
  providers: [AuthGuard, FirebaseService, RecoveryEmailService, UsernameAuthService],
  exports: [AuthGuard, FirebaseService, UsernameAuthService],
})
export class AuthModule {}
