const { test } = require('node:test');
const assert = require('node:assert/strict');
const R = require('../dist/support/support.rules');
const { can } = require('../dist/admin/permissions');
const { CATALOG, deepLink } = require('../dist/notifications/catalog');

test('admin transitions follow the support lifecycle', () => {
  assert.ok(R.canTransition('OPEN', 'IN_PROGRESS'));
  assert.ok(R.canTransition('RESOLVED', 'OPEN'));
  assert.ok(R.canTransition('CLOSED', 'OPEN'));
  assert.ok(!R.canTransition('CLOSED', 'RESOLVED'));
  assert.ok(!R.canTransition('OPEN', 'OPEN'));
  assert.ok(!R.canTransition('BOGUS', 'OPEN'));
});

test('player replies reopen waiting/resolved tickets and are refused on closed ones', () => {
  assert.equal(R.statusAfterPlayerReply('WAITING_FOR_USER'), 'OPEN');
  assert.equal(R.statusAfterPlayerReply('RESOLVED'), 'OPEN');
  assert.equal(R.statusAfterPlayerReply('IN_PROGRESS'), 'IN_PROGRESS');
  assert.throws(() => R.statusAfterPlayerReply('CLOSED'), (e) => e.getStatus() === 409);
});

test('secrets pasted by players are scrubbed', () => {
  const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abcdefghijklmnop';
  const token = 'a'.repeat(120);
  const out = R.scrubSecrets(`id ${jwt} token ${token} password: hunter22 şifre=abc ok`);
  assert.ok(!out.includes(jwt) && !out.includes(token) && !out.includes('hunter22') && !out.includes('=abc'));
  assert.ok(out.endsWith('ok'));
});

test('attachments are validated by magic bytes and size', () => {
  const png = Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), Buffer.alloc(32)]);
  assert.equal(R.decodeAttachment(png.toString('base64')).mime, 'image/png');
  const jpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff]), Buffer.alloc(32)]);
  assert.equal(R.decodeAttachment(jpeg.toString('base64')).mime, 'image/jpeg');
  assert.equal(R.decodeAttachment(undefined), null);
  assert.throws(() => R.decodeAttachment(Buffer.from('GIF89a........').toString('base64')));
  assert.throws(() => R.decodeAttachment('not base64!'));
  const big = Buffer.concat([png, Buffer.alloc(R.MAX_ATTACHMENT_BYTES)]);
  assert.throws(() => R.decodeAttachment(big.toString('base64')));
});

test('diagnostics need consent and only keep allow-listed keys', () => {
  const raw = { app_version: '1.2.3', platform: 'android', password: 'x', push_token: 'y', device_model: 'Pixel' };
  assert.equal(R.consentedDiagnostics(false, raw), null);
  assert.equal(R.consentedDiagnostics('true', raw), null);
  assert.deepEqual(R.consentedDiagnostics(true, raw), { app_version: '1.2.3', platform: 'android', device_model: 'Pixel' });
});

test('RBAC: support permissions', () => {
  assert.ok(can('PLAYER_SUPPORT', 'support.manage'));
  assert.ok(can('MODERATOR', 'support.reply'));
  assert.ok(!can('MODERATOR', 'support.manage'));
  assert.ok(!can('ANALYTICS_VIEWER', 'support.read'));
  assert.ok(!can('MARKETING_MANAGER', 'support.read'));
});

test('reply notifications deep link to the ticket', () => {
  assert.equal(CATALOG.SUPPORT_TICKET_REPLY.destination, 'SUPPORT_TICKET');
  assert.equal(deepLink('SUPPORT_TICKET_REPLY', null, { ticket_id: 'abc' }).entity_id, 'abc');
});
