import { hash, verify, type Options } from 'argon2';
import { randomBytes } from 'node:crypto';

const OPTIONS: Options = {
  type: 2, // argon2id
  memoryCost: 19_456,
  timeCost: 2,
  parallelism: 1,
  hashLength: 32,
};

export async function hashPassword(password: string): Promise<string> {
  return hash(password, OPTIONS);
}

export async function verifyPassword(passwordHash: string, password: string): Promise<boolean> {
  try {
    return await verify(passwordHash, password, OPTIONS);
  } catch {
    return false;
  }
}

export function generateRecoveryCode(): string {
  // 20-char Crockford-ish code, grouped for display as XXXX-XXXX-XXXX-XXXX-XXXX
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const bytes = randomBytes(20);
  let out = '';
  for (let i = 0; i < 20; i += 1) {
    out += alphabet[bytes[i]! % alphabet.length];
  }
  return out;
}

export function formatRecoveryCode(code: string): string {
  return code.match(/.{1,4}/g)?.join('-') ?? code;
}

export function normalizeRecoveryCode(raw: string): string {
  return raw.replace(/[^A-Za-z0-9]/g, '').toUpperCase();
}

export async function hashRecoveryCode(code: string): Promise<string> {
  return hash(normalizeRecoveryCode(code), OPTIONS);
}

export async function verifyRecoveryCode(hashValue: string, code: string): Promise<boolean> {
  try {
    return await verify(hashValue, normalizeRecoveryCode(code), OPTIONS);
  } catch {
    return false;
  }
}
