const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { normalizeUsername, assertPassword } = require('../dist/auth/username');
const {
  hashPassword, verifyPassword, generateRecoveryCode, formatRecoveryCode,
  normalizeRecoveryCode, hashRecoveryCode, verifyRecoveryCode,
} = require('../dist/auth/password');

test('usernames normalize case-insensitively and reject reserved names', () => {
  assert.deepEqual(normalizeUsername('ReflexMaster'), {
    username: 'ReflexMaster',
    normalized: 'reflexmaster',
  });
  assert.equal(normalizeUsername('NeonPlayer_42').normalized, 'neonplayer_42');
  assert.throws(() => normalizeUsername('ab'), { code: 'INVALID_USERNAME' });
  assert.throws(() => normalizeUsername('Reflex Master'), { code: 'INVALID_USERNAME' });
  assert.throws(() => normalizeUsername('Admin'), { code: 'USERNAME_UNAVAILABLE' });
  assert.throws(() => normalizeUsername('xxfuckyy'), { code: 'USERNAME_UNAVAILABLE' });
});

test('passwords enforce length and reject common secrets', () => {
  assert.equal(assertPassword('correct horse battery staple'), 'correct horse battery staple');
  assert.throws(() => assertPassword('short'), { code: 'INVALID_PASSWORD' });
  assert.throws(() => assertPassword('password12345'), { code: 'WEAK_PASSWORD' });
});

test('argon2id password hashing verifies and rejects mismatches', async () => {
  const password = 'unique-passphrase-42';
  const digest = await hashPassword(password);
  assert.match(digest, /^\$argon2id\$/);
  assert.equal(await verifyPassword(digest, password), true);
  assert.equal(await verifyPassword(digest, 'wrong-passphrase'), false);
});

test('recovery codes are single-use friendly hashes with display formatting', async () => {
  const plain = generateRecoveryCode();
  assert.equal(plain.length, 20);
  const formatted = formatRecoveryCode(plain);
  assert.match(formatted, /^[A-Z0-9]{4}(-[A-Z0-9]{4}){4}$/);
  const digest = await hashRecoveryCode(formatted);
  assert.equal(await verifyRecoveryCode(digest, formatted), true);
  assert.equal(await verifyRecoveryCode(digest, plain), true);
  assert.equal(await verifyRecoveryCode(digest, 'AAAA-BBBB-CCCC-DDDD-EEEE'), false);
  assert.equal(normalizeRecoveryCode('abcd-efgh'), 'ABCDEFGH');
});

test('PlayerCredential migration is additive and ordered', () => {
  const migration = fs.readFileSync(
    path.join(__dirname, '../prisma/migrations/20261204230000_username_auth_os28/migration.sql'),
    'utf8',
  );
  assert.match(migration, /CREATE TABLE "PlayerCredential"/);
  assert.match(migration, /normalizedUsername/);
  assert.match(migration, /passwordHash/);
  assert.match(migration, /recoveryCodeHash/);
  assert.match(migration, /tokenVersion/);
  assert.doesNotMatch(migration, /DROP TABLE "Player"/);
});

test('username auth feature flags are registered', () => {
  const { FEATURES } = require('../dist/common/features');
  for (const flag of [
    'FEATURE_USERNAME_AUTH',
    'FEATURE_GUEST_ACCOUNT_UPGRADE',
    'FEATURE_ACCOUNT_RECOVERY',
  ]) {
    assert.ok(FEATURES.includes(flag), flag);
  }
});
