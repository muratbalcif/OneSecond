import { ApiError } from '../common/http';

const RESERVED = new Set([
  'admin', 'administrator', 'support', 'official', 'reflexrush', 'onesecond', 'system',
  'moderator', 'mod', 'staff', 'root', 'null', 'undefined', 'guest', 'anonymous', 'bot',
]);

const BLOCKED = [
  'nazi', 'hitler', 'rape', 'porn', 'fuck', 'shit', 'cunt', 'nigg',
];

export function normalizeUsername(raw: string): { username: string; normalized: string } {
  if (typeof raw !== 'string') {
    throw new ApiError(400, 'INVALID_USERNAME', 'Username must be 3–20 letters, numbers, or underscores.');
  }
  const username = raw.normalize('NFC').trim();
  if (username !== raw.trim() || /\s/.test(username)) {
    throw new ApiError(400, 'INVALID_USERNAME', 'Username cannot contain leading, trailing, or internal spaces.');
  }
  if (username.length < 3 || username.length > 20 || !/^[A-Za-z0-9_]+$/.test(username)) {
    throw new ApiError(400, 'INVALID_USERNAME', 'Username must be 3–20 letters, numbers, or underscores.');
  }
  const normalized = username.toLowerCase();
  if (RESERVED.has(normalized) || BLOCKED.some((term) => normalized.includes(term))) {
    throw new ApiError(400, 'USERNAME_UNAVAILABLE', 'This username is unavailable.');
  }
  return { username, normalized };
}

const COMMON = new Set([
  'password12345', 'password123456', 'qwerty123456', '123456789012', '111111111111',
  'letmein123456', 'welcome123456', 'iloveyou1234', 'adminadmin12', 'changeme1234',
]);

export function assertPassword(raw: string): string {
  if (typeof raw !== 'string' || raw.length < 12 || raw.length > 128) {
    throw new ApiError(400, 'INVALID_PASSWORD', 'Password must be between 12 and 128 characters.');
  }
  if (/\s/.test(raw[0]!) || /\s/.test(raw[raw.length - 1]!)) {
    throw new ApiError(400, 'INVALID_PASSWORD', 'Password cannot start or end with whitespace.');
  }
  if (COMMON.has(raw.toLowerCase())) {
    throw new ApiError(400, 'WEAK_PASSWORD', 'Choose a less common password.');
  }
  return raw;
}
