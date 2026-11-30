import { IsBoolean, IsString, Matches, MaxLength, ValidateIf } from 'class-validator';

export const PUBLIC_CODE_PATTERN = /^OS-[A-HJ-NP-Z2-9]{6}$/;

export class ProfilePatch {
  @ValidateIf((_object, value) => value !== undefined && value !== null)
  @IsString()
  @MaxLength(24)
  displayName?: string | null;

  @ValidateIf((_object, value) => value !== undefined)
  @IsString()
  @Matches(/^avatar_[a-z0-9_]{1,48}$/)
  avatarId?: string;

  @ValidateIf((_object, value) => value !== undefined && value !== null)
  @IsString()
  @Matches(/^[A-Z]{2}$/)
  country?: string | null;

  @ValidateIf((_object, value) => value !== undefined)
  @IsBoolean()
  publicProfile?: boolean;

  @ValidateIf((_object, value) => value !== undefined)
  @IsBoolean()
  friendRequests?: boolean;

  @ValidateIf((_object, value) => value !== undefined)
  @IsBoolean()
  duelInvites?: boolean;
}
