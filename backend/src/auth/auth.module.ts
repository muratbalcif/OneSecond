import { Global, Module } from '@nestjs/common';
import { AuthGuard } from './auth.guard';
import { FirebaseService } from './firebase.service';

@Global()
@Module({ providers: [AuthGuard, FirebaseService], exports: [AuthGuard, FirebaseService] })
export class AuthModule {}
