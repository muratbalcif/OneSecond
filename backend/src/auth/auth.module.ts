import { Global, Module } from '@nestjs/common';
import { AuthGuard } from './auth.guard';
import { FirebaseService } from './firebase.service';
import { UsernameAuthController } from './username-auth.controller';
import { UsernameAuthService } from './username-auth.service';

@Global()
@Module({
  controllers: [UsernameAuthController],
  providers: [AuthGuard, FirebaseService, UsernameAuthService],
  exports: [AuthGuard, FirebaseService, UsernameAuthService],
})
export class AuthModule {}
