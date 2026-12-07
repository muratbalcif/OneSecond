import { Type } from 'class-transformer';
import {
  ArrayMaxSize, IsArray, IsBoolean, IsIn, IsInt, IsObject, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min, MinLength,
  ValidateNested,
} from 'class-validator';
import { PLAYER_SECTIONS } from './admin-players.service';

const ISO = /^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}(:\d{2}(\.\d{1,3})?)?(Z|[+-]\d{2}:\d{2}))?$/;
const DATE = /^\d{4}-\d{2}-\d{2}$/;
const CURSOR = /^[A-Za-z0-9_:-]{1,64}$/;

/** Every mutation states why; the reason is copied into the audit log. */
class Reasoned {
  @IsString() @MinLength(3) @MaxLength(500) reason!: string;
}

export class PageQuery {
  @IsOptional() @Matches(CURSOR) cursor?: string;
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) limit?: number;
}

export class OffsetQuery {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) limit?: number;
  @IsOptional() @Type(() => Number) @IsInt() @Min(0) @Max(10_000) offset?: number;
}

export class RangeQuery {
  @IsOptional() @Matches(ISO) from?: string;
  @IsOptional() @Matches(ISO) to?: string;
  @IsOptional() @IsString() @MaxLength(64) tz?: string;
}

export class PlayerSearchQuery extends PageQuery {
  @IsOptional() @IsString() @MinLength(2) @MaxLength(120) q?: string;
  @IsOptional() @IsIn(['active', 'suspended', 'deleting']) status?: 'active' | 'suspended' | 'deleting';
  @IsOptional() @IsIn(['registered', 'guest']) account?: 'registered' | 'guest';
  @IsOptional() @IsIn(['created_desc', 'created_asc']) sort?: 'created_desc' | 'created_asc';
  @IsOptional() @IsString() @MaxLength(32) league?: string;
  @IsOptional() @IsIn(['android', 'ios', 'web', 'desktop']) platform?: string;
  @IsOptional() @Matches(ISO) registered_from?: string;
  @IsOptional() @Matches(ISO) registered_to?: string;
  @IsOptional() @Matches(ISO) active_from?: string;
  @IsOptional() @Matches(ISO) active_to?: string;
}

export class PlayerSectionParam {
  @IsUUID() id!: string;
  @IsIn(PLAYER_SECTIONS as unknown as string[]) section!: (typeof PLAYER_SECTIONS)[number];
}

export class SuspendDto extends Reasoned {
  @IsOptional() @IsUUID() confirm?: string;
  @IsIn(['TEMPORARY', 'PERMANENT']) kind!: 'TEMPORARY' | 'PERMANENT';
  @IsOptional() @Matches(ISO) ends_at?: string;
}

export class ReasonDto extends Reasoned {}

export class OptionalReasonDto {
  @IsOptional() @IsString() @MinLength(3) @MaxLength(500) reason?: string;
}

export class WalletAdjustDto extends Reasoned {
  @IsInt() @Min(-1_000_000) @Max(1_000_000) amount!: number;
  @IsIn(['GRANT', 'CORRECTION']) kind!: 'GRANT' | 'CORRECTION';
  @IsOptional() @IsString() @MaxLength(120) reference?: string;
}

export class CosmeticGrantDto extends Reasoned {
  @IsString() @Matches(/^[a-z0-9_.-]{1,64}$/) cosmetic_id!: string;
}

export class PlayerMessageDto extends Reasoned {
  @IsString() @MaxLength(80) title_en!: string;
  @IsString() @MaxLength(240) body_en!: string;
  @IsString() @MaxLength(80) title_tr!: string;
  @IsString() @MaxLength(240) body_tr!: string;
}

export class NoteDto {
  @IsString() @MinLength(1) @MaxLength(2000) body!: string;
}

export class ReportNoteDto extends NoteDto {
  @IsString() @MinLength(3) @MaxLength(500) reason!: string;
}

export class DeletionReviewDto extends Reasoned {
  @IsIn(['ACKNOWLEDGED', 'ESCALATED']) decision!: 'ACKNOWLEDGED' | 'ESCALATED';
}

class LocalizedText {
  @IsOptional() @IsString() @MaxLength(80) title?: string;
  @IsOptional() @IsString() @MaxLength(400) description?: string;
}

class SeasonNames {
  @IsOptional() @ValidateNested() @Type(() => LocalizedText) en?: LocalizedText;
  @IsOptional() @ValidateNested() @Type(() => LocalizedText) tr?: LocalizedText;
}

export class SeasonDraftDto {
  @IsOptional() @IsInt() @Min(1) @Max(10_000) season_number?: number;
  @IsOptional() @Matches(/^[A-Z0-9_-]{2,32}$/) code?: string;
  @IsOptional() @IsString() @MaxLength(80) title_key?: string;
  @IsOptional() @IsString() @MaxLength(80) description_key?: string;
  @IsOptional() @ValidateNested() @Type(() => SeasonNames) names?: SeasonNames;
  @IsOptional() @Matches(ISO) starts_at?: string;
  @IsOptional() @Matches(ISO) ends_at?: string;
  @IsOptional() @IsObject() rules?: Record<string, unknown>;
}

export class SeasonDuplicateDto {
  @Matches(ISO) starts_at!: string;
  @IsOptional() @Matches(ISO) ends_at?: string;
}

export class SeasonScheduleDto {
  @IsOptional() @Matches(ISO) starts_at?: string;
  @IsOptional() @Matches(ISO) ends_at?: string;
}

export class ConfirmDto extends Reasoned {
  @IsOptional() @IsString() @MaxLength(80) confirm?: string;
}

export class RunsQuery extends PageQuery {
  @IsOptional() @IsString() @MaxLength(32) status?: string;
  @IsOptional() @IsUUID() player_id?: string;
  @IsOptional() @IsString() @MaxLength(64) partition?: string;
}

export class GlobalBoardQuery extends OffsetQuery {
  @IsOptional() @Matches(/^[A-Z]{2}$/) country?: string;
}

export class RunReviewDto extends Reasoned {
  @IsIn(['CLEAR', 'REJECT']) decision!: 'CLEAR' | 'REJECT';
}

export class RpCorrectionDto extends Reasoned {
  @IsInt() @Min(-5000) @Max(5000) delta!: number;
}

export class RefreshBoardsDto extends Reasoned {
  @IsArray() @ArrayMaxSize(20) @IsString({ each: true }) @MaxLength(64, { each: true }) partitions!: string[];
}

export class DailyPreviewQuery {
  @Matches(DATE) date!: string;
}

export class DaysQuery {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(90) days?: number;
}

export class LimitQuery {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(60) limit?: number;
}

export class ConfigDraftDto {
  @IsOptional() @IsString() @MinLength(3) @MaxLength(500) reason?: string;
  @IsObject() payload!: Record<string, unknown>;
  @IsOptional() @IsString() @MaxLength(500) note?: string;
  @IsOptional() @IsString() @MaxLength(20) min_client_version?: string;
}

export class ConfigRollbackDto extends Reasoned {
  @IsInt() @Min(1) to_version!: number;
}

export class TransactionsQuery extends PageQuery {
  @IsOptional() @IsUUID() player_id?: string;
  @IsOptional() @IsString() @MaxLength(40) source_type?: string;
  @IsOptional() @Matches(ISO) from?: string;
  @IsOptional() @Matches(ISO) to?: string;
}

export class CosmeticUpdateDto extends Reasoned {
  @IsInt() @Min(0) expected_catalog_version!: number;
  @IsOptional() @IsInt() @Min(0) @Max(1_000_000) price_sc?: number;
  @IsOptional() @IsBoolean() enabled?: boolean;
  @IsOptional() @IsInt() @Min(0) @Max(100_000) sort_order?: number;
}

export class PurchasesQuery extends PageQuery {
  @IsOptional() @IsString() @MaxLength(32) status?: string;
  @IsOptional() @IsIn(['android', 'ios']) platform?: string;
  @IsOptional() @IsUUID() player_id?: string;
}

export class KillSwitchDto extends Reasoned {
  @IsBoolean() active!: boolean;
}

export class CampaignDto {
  @IsString() @MaxLength(80) name!: string;
  @IsString() @MaxLength(80) title_en!: string;
  @IsString() @MaxLength(240) body_en!: string;
  @IsString() @MaxLength(80) title_tr!: string;
  @IsString() @MaxLength(240) body_tr!: string;
  @IsOptional() @IsString() @MaxLength(32) destination?: string;
  @IsOptional() @IsObject() audience?: Record<string, unknown>;
  @IsOptional() @Matches(ISO) scheduled_at?: string;
}

export class CampaignTestDto {
  @IsUUID() player_id!: string;
}

export class AdTransactionsQuery extends PageQuery {
  @IsOptional() @IsIn(['GRANTED', 'LIMIT_REACHED', 'PENDING']) status?: string;
  @IsOptional() @IsIn(['shop_bonus', 'daily_bonus']) reward_type?: string;
  @IsOptional() @IsUUID() player_id?: string;
  @IsOptional() @Matches(/^[A-Za-z0-9_:.-]{8,128}$/) request_id?: string;
}

export class OutboxQuery extends PageQuery {
  @IsOptional() @IsIn(['DEAD', 'BLOCKED', 'EXPIRED', 'SKIPPED', 'CANCELLED', 'PENDING', 'SENDING', 'SENT']) status?: string;
  @IsOptional() @Matches(/^[A-Za-z0-9_]{2,32}$/) kind?: string;
  @IsOptional() @IsUUID() campaign_id?: string;
}

export class CampaignTransitionDto extends Reasoned {
  @IsIn(['SCHEDULED', 'ACTIVE', 'PAUSED', 'CANCELLED', 'EXPIRED']) status!: string;
  @IsOptional() @IsString() @MaxLength(80) confirm?: string;
}

export const REPORT_PRIORITIES = ['LOW','NORMAL','HIGH','URGENT'] as const;

export class ReportsQuery extends PageQuery {
  @IsOptional() @IsIn(REPORT_PRIORITIES) priority?: string;
  @IsOptional() @IsString() @MaxLength(32) status?: string;
  @IsOptional() @IsString() @MaxLength(32) category?: string;
  @IsOptional() @IsUUID() target_id?: string;
  @IsOptional() @IsString() @MaxLength(64) assigned_to?: string;
}

class EvidenceRef {
  @IsIn(['RUN', 'DUEL', 'NOTE', 'MESSAGE']) type!: 'RUN' | 'DUEL' | 'NOTE' | 'MESSAGE';
  @IsUUID() id!: string;
}

export class ReportUpdateDto extends Reasoned {
  @IsOptional() @IsIn(REPORT_PRIORITIES) priority?: string;
  @IsOptional() @IsUUID() confirm?: string;
  @IsOptional() @IsIn(['PENDING', 'IN_REVIEW', 'ACTIONED', 'DISMISSED']) status?: string;
  @IsOptional() @IsString() @MaxLength(64) assigned_to?: string | null;
  @IsOptional() @IsString() @MaxLength(32) resolution?: string;
  @IsOptional() @IsArray() @ArrayMaxSize(20) @ValidateNested({ each: true }) @Type(() => EvidenceRef) evidence?: EvidenceRef[];
}

export class AppealsQuery {
  @IsOptional() @IsIn(['PENDING', 'UPHELD', 'OVERTURNED']) status?: string;
}

export class AppealRecordDto extends Reasoned {
  @IsString() @MinLength(3) @MaxLength(2000) note!: string;
}

export class AppealDecisionDto extends Reasoned {
  @IsUUID() confirm!: string;
  @IsIn(['UPHELD', 'OVERTURNED']) decision!: 'UPHELD' | 'OVERTURNED';
}

export class AuditQuery extends PageQuery {
  @IsOptional() @Matches(/^[A-Za-z0-9@._:-]{1,64}$/) actor_id?: string;
  @IsOptional() @Matches(/^[a-z0-9_.]{1,64}$/) action?: string;
  @IsOptional() @Matches(/^[A-Z_]{1,32}$/) target_type?: string;
  @IsOptional() @IsString() @MaxLength(64) target_id?: string;
  @IsOptional() @Matches(ISO) from?: string;
  @IsOptional() @Matches(ISO) to?: string;
}
