import { IsIn, IsOptional, IsString, Length, Matches, ValidateIf } from 'class-validator';

const ALL_TIMES = ['all_time', 'daily', 'weekly', 'monthly', 'seasonal'];
const SCOPES = ['global', 'country', 'friends'];

export class LeaderboardQuery {
  @IsOptional() @IsIn(['score', 'rp'])
  board?: string;

  @ValidateIf((query: LeaderboardQuery) => (query.board ?? 'score') !== 'rp')
  @IsIn(['classic', 'survival', 'extreme', 'daily', 'ranked'])
  mode_id?: string;

  @ValidateIf((query: LeaderboardQuery) => (query.board ?? 'score') !== 'rp')
  @IsIn(['1000', '2000', '3000', '4000', '5000'])
  duration_ms?: string;

  @IsOptional() @IsString() @Length(0, 32)
  category_id?: string;
  @IsOptional() @IsString() @Length(0, 80)
  challenge_id?: string;
  @IsOptional() @IsIn(['1', '2'])
  ruleset_version?: string;
  @IsOptional() @IsIn(['1.0'])
  client_version?: string;
  @IsOptional() @IsIn(['one_handed'])
  capability_partition?: string;
  @IsOptional() @IsIn(['standard'])
  assistance_partition?: string;
  @IsOptional() @IsIn(SCOPES)
  scope?: string;
  @IsOptional() @IsIn(ALL_TIMES)
  period?: string;
  @IsOptional() @Matches(/^[a-f0-9-]{36}$/i)
  season_id?: string;
  @IsOptional() @Matches(/^[A-Z]{2}$/)
  country?: string;
  @IsOptional() @Matches(/^[a-zA-Z0-9_-]{1,128}$/)
  cursor?: string;
}
