import { BadRequestException, Body, Controller, Get, Param, ParseUUIDPipe, Post, UseGuards } from '@nestjs/common';
import { ValidateNested, ArrayMaxSize, IsArray, IsBoolean, IsIn, IsInt, IsOptional, IsString, Length, Matches, Max, Min } from 'class-validator';
import { Type } from 'class-transformer';
import { AuthGuard, AuthenticatedPlayer, CurrentPlayer } from '../auth/auth.guard';
import { CompetitionService } from './competition.service';
import { RANKED_GAME_IDS } from './catalog';
import { Evidence, RunConfig, Submission } from './rules';

export class RunRequest implements RunConfig {
  @IsIn(['classic', 'survival', 'extreme', 'daily', 'ranked'])
  mode_id!: string;
  @IsIn([1000, 2000, 3000, 4000, 5000])
  duration_ms!: number;
  @IsOptional() @IsIn(['practice'])
  category_id?: string;
  @IsOptional() @IsString() @Length(0, 80)
  challenge_id?: string;
  @IsIn([1, 2])
  ruleset_version!: number;
  @IsString() @Length(3, 20)
  client_version!: string;
  @IsIn(['one_handed'])
  capability_partition!: string;
  @IsIn(['standard'])
  assistance_partition!: string;
}

class InputSample {
  @IsInt() @Min(0) @Max(1000)
  x!: number;
  @IsInt() @Min(0) @Max(1000)
  y!: number;
  @IsInt() @Min(0) @Max(5000)
  at_ms!: number;
}
class PauseInterval {
  @IsInt() @Min(0) @Max(3600000)
  start_ms!: number;
  @IsInt() @Min(0) @Max(3600000)
  end_ms!: number;
}
class RoundEvidence implements Evidence {
  @IsInt() @Min(1) @Max(2048)
  round_id!: number;
  @IsIn([...RANKED_GAME_IDS, 'tap_target'])
  microgame_id!: string;
  @Matches(/^[a-f0-9]{64}$/)
  challenge_digest!: string;
  @IsIn(['success', 'failed'])
  outcome!: string;
  @IsInt() @Min(0) @Max(5000)
  active_elapsed_ms!: number;
  @IsArray() @ArrayMaxSize(1) @ValidateNested({ each: true }) @Type(() => InputSample)
  inputs!: InputSample[];
  @IsArray() @ArrayMaxSize(16) @ValidateNested({ each: true }) @Type(() => PauseInterval)
  pause_intervals!: PauseInterval[];
}

class ChunkRequest {
  @Matches(/^[a-f0-9]{64}$/)
  ticket!: string;
  @IsInt() @Min(0) @Max(2047)
  index!: number;
  @Matches(/^(?:[a-f0-9]{64})?$/)
  previous_digest!: string;
  @Matches(/^[a-f0-9]{64}$/)
  digest!: string;
  @IsArray() @ArrayMaxSize(64) @ValidateNested({ each: true }) @Type(() => RoundEvidence)
  rounds!: RoundEvidence[];
}

class SubmissionRequest implements Submission {
  @Matches(/^[a-f0-9]{64}$/)
  ticket!: string;
  @IsIn([1, 2])
  ruleset_version!: number;
  @IsInt() @Min(0) @Max(2048)
  final_score!: number;
  @IsArray() @ArrayMaxSize(64) @ValidateNested({ each: true }) @Type(() => RoundEvidence)
  rounds!: RoundEvidence[];
  @IsInt() @Min(0) @Max(3600000)
  session_duration_ms!: number;
  @IsIn(['completed', 'failed'])
  completion_reason!: string;
  @Matches(/^[a-zA-Z0-9_-]{8,96}$/)
  idempotency_key!: string;
}

class BeginRequest {
  @Matches(/^[a-f0-9]{64}$/)
  ticket!: string;
}

class AbandonRequest {
  @Matches(/^[a-f0-9]{64}$/)
  ticket!: string;
  @IsIn(['player_exit', 'network', 'server_error'])
  reason!: 'player_exit' | 'network' | 'server_error';
  @Matches(/^[a-zA-Z0-9_-]{8,96}$/)
  idempotency_key!: string;
}

class ManagedRunRequest {
  @Matches(/^\d{1,3}\.\d{1,3}\.\d{1,3}$/) client_version!: string;
  @Matches(/^[a-zA-Z0-9_-]{8,96}$/) idempotency_key!: string;
  @IsOptional() @IsBoolean() practice?: boolean;
}

@Controller('competitive-runs')
@UseGuards(AuthGuard)
export class CompetitionController {
  constructor(private readonly runs: CompetitionService) {}

  @Post('managed/:id/start')
  startManaged(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id',ParseUUIDPipe) id: string, @Body() body: ManagedRunRequest) {
    return this.runs.issueManaged(player.id,id,body);
  }

  @Post('start')
  start(@CurrentPlayer() player: AuthenticatedPlayer, @Body() config: RunRequest) {
    if (config.mode_id === 'duel') throw new BadRequestException('UNSUPPORTED_RULESET');
    return this.runs.issue(player.id, config);
  }

  @Post(':id/begin')
  begin(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') runId: string, @Body() input: BeginRequest) {
    return this.runs.begin(player.id, runId, input.ticket);
  }

  @Post(':id/abandon')
  abandon(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') runId: string, @Body() input: AbandonRequest) {
    return this.runs.abandon(player.id, runId, input);
  }

  @Post(':id/evidence')
  evidence(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') runId: string, @Body() input: ChunkRequest) {
    return this.runs.chunk(player.id, runId, input);
  }

  @Post(':id/submit')
  submit(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') runId: string, @Body() input: SubmissionRequest) {
    return this.runs.submit(player.id, runId, input);
  }

  @Get(':id/status')
  status(@CurrentPlayer() player: AuthenticatedPlayer, @Param('id') runId: string) {
    return this.runs.status(player.id, runId);
  }
}
