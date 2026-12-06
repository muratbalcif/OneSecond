const { test } = require('node:test');
const assert = require('node:assert/strict');
const { CATALOG, DESTINATIONS, LEGACY_KINDS, render, deepLink, catalogType, categoryOf } = require('../dist/notifications/catalog');
const { decide, normalizePrefs, applyPrefsPatch, localParts, dueRetentionStage, backoffMs, DEFAULT_PREFS } = require('../dist/notifications/policy');
const { sanitizePayload } = require('../dist/notifications/outbox');
const { classifyFcmError, isDeadToken, isRetryable } = require('../dist/notifications/fcm');
const { validateAudience, versionAtLeast } = require('../dist/notifications/campaign.service');
const { FEATURES } = require('../dist/common/features');

const LIMITS = { maxDaily: 2, maxWeekly: 5, minIntervalHours: 6, quietStart: 22 * 60, quietEnd: 9 * 60 };
const SPEC_TYPES = [
  'FRIEND_REQUEST_RECEIVED', 'FRIEND_REQUEST_ACCEPTED', 'DUEL_INVITE_RECEIVED', 'DUEL_INVITE_ACCEPTED',
  'DUEL_OPPONENT_COMPLETED', 'DUEL_RESULT_READY', 'DUEL_EXPIRING', 'DAILY_CHALLENGE_AVAILABLE', 'DAILY_CHALLENGE_INCOMPLETE',
  'WEEKLY_CHALLENGE_AVAILABLE', 'WEEKLY_CHALLENGE_EXPIRING', 'DAILY_REWARD_AVAILABLE', 'REWARD_CLAIM_AVAILABLE',
  'SEASON_REWARD_AVAILABLE', 'SEASON_STARTED', 'SEASON_ENDING', 'RANK_PROMOTION', 'ACHIEVEMENT_UNLOCKED',
  'PERSONAL_RECORD_BROKEN', 'RETENTION_DAY_2', 'RETENTION_DAY_5', 'RETENTION_DAY_10', 'RETENTION_DAY_30',
];

test('catalog covers every spec event with EN+TR text and allowlisted destinations', () => {
  for (const type of SPEC_TYPES) {
    const entry = CATALOG[type];
    assert.ok(entry, type);
    assert.ok(entry.text.en && entry.text.tr && entry.text.en !== entry.text.tr, `${type} EN/TR`);
    assert.ok(DESTINATIONS.includes(entry.destination), `${type} destination`);
  }
  assert.equal(render('RANK_PROMOTION', 'tr', { league: 'Altın' }).body, 'Tebrikler! Altın ligine yükseldin.');
  assert.equal(render('DUEL_INVITE_RECEIVED', 'en').body, "You've been challenged!");
  assert.equal(CATALOG.ACHIEVEMENT_UNLOCKED.push, false, 'achievements prefer in-app presentation');
  assert.equal(CATALOG.PERSONAL_RECORD_BROKEN.push, false);
});

test('legacy domain kinds map to catalog types and categories', () => {
  for (const [kind, type] of Object.entries(LEGACY_KINDS)) {
    if (type) assert.ok(CATALOG[type], kind);
  }
  assert.equal(catalogType('friend_request'), 'FRIEND_REQUEST_RECEIVED');
  assert.equal(catalogType('DUEL_COMPLETED'), 'DUEL_RESULT_READY');
  assert.equal(catalogType('DUEL_DECLINED'), null);
  assert.equal(categoryOf('DUEL_DECLINED'), 'duels');
  assert.equal(categoryOf('SEASON_REWARD_GRANTED'), 'seasons');
});

test('deep-link payload is versioned and carries only the entity id', () => {
  const link = deepLink('DUEL_RESULT_READY', 'n-1', { duel_id: 'd-1', push_token: 'x' });
  assert.deepEqual(link, { version: '1', notification_id: 'n-1', type: 'DUEL_RESULT_READY', destination: 'DUEL_RESULT', entity_id: 'd-1' });
  assert.equal(deepLink('CAMPAIGN_ANNOUNCEMENT', null, { destination: 'SEASON_OVERVIEW' }).destination, 'SEASON_OVERVIEW');
  assert.equal(deepLink('CAMPAIGN_ANNOUNCEMENT', null, { destination: 'javascript:alert(1)' }).destination, 'HOME');
});

test('payload sanitiser drops secrets and nested values', () => {
  assert.deepEqual(sanitizePayload({ duel_id: 'd', push_token: 't', Authorization: 'b', receipt: 'r', nested: { a: 1 }, n: 2 }),
    { duel_id: 'd', n: 2 });
});

test('quiet hours follow the player timezone (DST-aware) and defer, never drop', () => {
  const prefs = { ...DEFAULT_PREFS, timezone: 'Europe/Istanbul' };
  // 20:30 UTC = 23:30 Istanbul → quiet until 09:00 local (06:00 UTC).
  const night = new Date('2026-12-06T20:30:00Z');
  const verdict = decide({ now: night, prefs, category: 'social', engagement: false, sentEngagement: [], limits: LIMITS });
  assert.equal(verdict.action, 'DEFER');
  assert.equal(verdict.until.toISOString(), '2026-12-07T06:00:00.000Z');
  // Same instant is 15:30 in New York: allowed.
  const ny = decide({ now: night, prefs: { ...prefs, timezone: 'America/New_York' }, category: 'social', engagement: false, sentEngagement: [], limits: LIMITS });
  assert.equal(ny.action, 'SEND');
  assert.equal(localParts(new Date('2026-07-01T12:00:00Z'), 'America/New_York').minutes, 8 * 60, 'EDT offset');
  assert.equal(localParts(new Date('2026-12-01T12:00:00Z'), 'America/New_York').minutes, 7 * 60, 'EST offset');
  assert.equal(localParts(new Date('2026-12-01T12:00:00Z'), 'Not/AZone').minutes, 12 * 60, 'invalid zone → UTC');
});

test('engagement budget: 2 per local day, 5 per rolling week, 6 h apart', () => {
  const prefs = { ...DEFAULT_PREFS, timezone: 'UTC' };
  const at = (iso) => new Date(iso);
  const now = at('2026-12-06T16:00:00Z');
  const base = { now, prefs, category: 'reminders', engagement: true, limits: LIMITS };
  assert.equal(decide({ ...base, sentEngagement: [at('2026-12-06T09:30:00Z')] }).action, 'SEND');
  const soon = decide({ ...base, sentEngagement: [at('2026-12-06T12:00:00Z')] });
  assert.equal(soon.action, 'DEFER');
  assert.equal(soon.until.toISOString(), '2026-12-06T18:00:00.000Z');
  assert.deepEqual(decide({ ...base, sentEngagement: [at('2026-12-06T09:00:00Z'), at('2026-12-06T09:31:00Z')] }),
    { action: 'SKIP', reason: 'DAILY_CAP' });
  const week = ['2026-12-01', '2026-12-02', '2026-12-03', '2026-12-04', '2026-12-05'].map((d) => at(`${d}T10:00:00Z`));
  assert.deepEqual(decide({ ...base, sentEngagement: week }), { action: 'SKIP', reason: 'WEEKLY_CAP' });
  assert.equal(decide({ ...base, sentEngagement: week.slice(1) }).action, 'SEND', 'rolling window drops >7 days');
  // Transactional pushes are not budgeted.
  assert.equal(decide({ ...base, category: 'duels', engagement: false, sentEngagement: week }).action, 'SEND');
});

test('preferences: master switch, categories, promotional opt-in, legacy shape, validation', () => {
  const legacy = normalizePrefs({ social: false, daily: false, quiet_hours_start: 23, quiet_hours_end: 7, timezone: 'Europe/Istanbul' });
  assert.equal(legacy.social, false);
  assert.equal(legacy.challenges, false);
  assert.equal(legacy.quiet_hours_start, '23:00');
  assert.equal(legacy.announcements, false, 'promotional messages are opt-in');
  const now = new Date('2026-12-06T12:00:00Z');
  assert.deepEqual(decide({ now, prefs: { ...DEFAULT_PREFS, enabled: false }, category: 'duels', engagement: false, sentEngagement: [], limits: LIMITS }),
    { action: 'SKIP', reason: 'PREFS_DISABLED' });
  assert.deepEqual(decide({ now, prefs: DEFAULT_PREFS, category: 'announcements', engagement: true, sentEngagement: [], limits: LIMITS }),
    { action: 'SKIP', reason: 'CATEGORY_DISABLED' });
  assert.equal(applyPrefsPatch(DEFAULT_PREFS, { timezone: 'Mars/Base' }), 'INVALID_TIMEZONE');
  assert.equal(applyPrefsPatch(DEFAULT_PREFS, { quiet_hours_start: '25:00' }), 'INVALID_QUIET_HOURS');
  assert.equal(applyPrefsPatch(DEFAULT_PREFS, { social: 'no' }), 'INVALID_PREFERENCE');
  assert.equal(applyPrefsPatch(DEFAULT_PREFS, { reminders: false, player_id: 'x' }).reminders, false);
});

test('retention stages fire once per cycle, highest due first, stop after day 30', () => {
  const days = [2, 5, 10, 30];
  const last = new Date('2026-11-01T00:00:00Z');
  const at = (d) => new Date(last.getTime() + d * 86_400_000);
  assert.equal(dueRetentionStage(at(1.9), last, 0, days), 0);
  assert.equal(dueRetentionStage(at(2), last, 0, days), 1);
  assert.equal(dueRetentionStage(at(3), last, 1, days), 0, 'stage 1 not repeated');
  assert.equal(dueRetentionStage(at(5.5), last, 1, days), 2);
  assert.equal(dueRetentionStage(at(40), last, 0, days), 4, 'long-gone player only gets the final stage');
  assert.equal(dueRetentionStage(at(400), last, 4, days), 0, 'nothing after day 30');
});

test('FCM errors are classified; dead tokens vs retryable', () => {
  assert.equal(classifyFcmError('messaging/registration-token-not-registered'), 'UNREGISTERED');
  assert.equal(classifyFcmError('messaging/invalid-argument'), 'INVALID_ARGUMENT');
  assert.equal(classifyFcmError('messaging/message-rate-exceeded'), 'QUOTA_EXCEEDED');
  assert.equal(classifyFcmError('messaging/server-unavailable'), 'UNAVAILABLE');
  assert.equal(classifyFcmError('messaging/internal-error'), 'INTERNAL');
  assert.ok(isDeadToken('UNREGISTERED') && isDeadToken('INVALID_ARGUMENT') && !isDeadToken('UNAVAILABLE'));
  assert.ok(isRetryable('QUOTA_EXCEEDED') && isRetryable('UNAVAILABLE') && isRetryable('INTERNAL') && !isRetryable('UNREGISTERED'));
  for (let attempt = 1; attempt <= 10; attempt += 1) {
    const ms = backoffMs(attempt, () => 0.999);
    assert.ok(ms <= 3_600_000 && ms >= backoffMs(attempt, () => 0));
  }
});

test('campaign audience rules are validated JSON, not SQL', () => {
  assert.deepEqual(validateAudience({ platforms: ['android'], locales: ['tr'], inactive_days_min: 7 }),
    { platforms: ['android'], locales: ['tr'], inactive_days_min: 7 });
  assert.throws(() => validateAudience({ where: "1=1; DROP TABLE x" }), /Unknown audience rule/);
  assert.throws(() => validateAudience({ platforms: ['web'] }), /platforms/);
  assert.throws(() => validateAudience({ min_app_version: "1' OR 1=1" }), /min_app_version/);
  assert.ok(versionAtLeast('1.4.2', '1.4') && !versionAtLeast('1.3.9', '1.4') && !versionAtLeast(null, '1.0'));
});

test('all OS-40 feature flags exist (default false via Config)', () => {
  for (const flag of ['FEATURE_PUSH_NOTIFICATIONS', 'FEATURE_NOTIFICATION_INBOX', 'FEATURE_NOTIFICATION_PREFERENCES',
    'FEATURE_NOTIFICATION_LOCAL_REMINDERS', 'FEATURE_NOTIFICATION_SOCIAL', 'FEATURE_NOTIFICATION_DUELS',
    'FEATURE_NOTIFICATION_CHALLENGES', 'FEATURE_NOTIFICATION_REWARDS', 'FEATURE_NOTIFICATION_SEASONS',
    'FEATURE_NOTIFICATION_RETENTION', 'FEATURE_NOTIFICATION_CAMPAIGNS', 'FEATURE_NOTIFICATION_ANALYTICS',
    'FEATURE_NOTIFICATION_ADMIN']) {
    assert.ok(FEATURES.includes(flag), flag);
  }
});
