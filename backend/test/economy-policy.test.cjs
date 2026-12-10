const { test } = require('node:test');
const assert = require('node:assert/strict');
const { validate, economyPolicy, LIVE_DOMAINS } = require('../dist/admin/live-config');
const { PERMISSIONS } = require('../dist/admin/permissions');

const env = { adminLargeGrantSc: 5000, adminMaxGrantSc: 100000 };

test('economy is a live domain with its own write permission', () => {
  assert.ok(LIVE_DOMAINS.includes('economy'));
  assert.deepEqual(PERMISSIONS['liveconfig.economy.write'], ['SUPER_ADMIN', 'ECONOMY_MANAGER']);
});

test('economy validator accepts bounded rewards and rejects the rest', () => {
  assert.deepEqual(validate('economy', { daily_completion_sc: 80, streak_milestones: { 7: 200 }, duel_victory_bonus_sc: 20,
    duel_daily_rewarded: 8, admin_large_grant_sc: 1000, admin_max_grant_sc: 20000 }), []);
  assert.deepEqual(validate('economy', { daily_completion_sc: -1 }), ['DAILY_COMPLETION_SC_RANGE']);
  assert.deepEqual(validate('economy', { duel_completion_sc: 10001 }), ['DUEL_COMPLETION_SC_RANGE']);
  assert.deepEqual(validate('economy', { streak_milestones: { 5: 10 } }), ['UNKNOWN_STREAK_MILESTONE:5']);
  assert.deepEqual(validate('economy', { admin_large_grant_sc: 9, admin_max_grant_sc: 8 }), ['LARGE_GRANT_ABOVE_MAX_GRANT']);
  assert.deepEqual(validate('economy', { script: 'x' }), ['UNKNOWN_FIELD:script']);
});

test('economy policy falls back to code defaults and never exceeds env grant limits', () => {
  const base = economyPolicy({}, env);
  assert.equal(base.daily_completion_sc, 50);
  assert.equal(base.duel.completionSc, 10);
  assert.deepEqual(base.admin_limits, { large_grant_sc: 5000, max_grant_sc: 100000 });
  const tuned = economyPolicy({ daily_completion_sc: 0, streak_milestones: { 30: 900 }, admin_max_grant_sc: 500000, admin_large_grant_sc: 4000 }, env);
  assert.equal(tuned.daily_completion_sc, 0);
  assert.equal(tuned.streak_milestones.find((m) => m.streak === 30).sc, 900);
  assert.equal(tuned.streak_milestones.find((m) => m.streak === 30).claim_id, 'streak:30');
  assert.deepEqual(tuned.admin_limits, { large_grant_sc: 4000, max_grant_sc: 100000 });
  assert.equal(economyPolicy({ admin_max_grant_sc: 3000 }, env).admin_limits.large_grant_sc, 3000);
});
