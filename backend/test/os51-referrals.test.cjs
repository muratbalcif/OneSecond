const test = require('node:test');
const assert = require('node:assert/strict');
const rules = require('../dist/referrals/referral.rules');

test('OS-51 invite codes are normalized and validated', () => {
  assert.equal(rules.normalizeCode(' os-k7m2qx '), 'OS-K7M2QX');
  assert.equal(rules.normalizeCode('k7m2qx'), 'OS-K7M2QX');
  assert.equal(rules.normalizeCode('x'), '');
  assert.equal(rules.normalizeCode('AB_12'), '');
  assert.equal(rules.normalizeCode(42), '');
});

test('OS-51 only new players can redeem, rewards are 100 / 300 SC', () => {
  const now = new Date('2026-12-10T00:00:00Z');
  assert.ok(rules.withinRedeemWindow(new Date('2026-12-04T00:00:00Z'), now));
  assert.ok(!rules.withinRedeemWindow(new Date('2026-12-01T00:00:00Z'), now));
  assert.equal(rules.INVITER_REWARD_SC, 100);
  assert.equal(rules.INVITEE_REWARD_SC, 300);
});
