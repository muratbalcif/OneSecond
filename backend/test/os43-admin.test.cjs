require('reflect-metadata');
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { parseAdminKeys, sign, signatureMatches, canonical, bodyHash, timestampFresh } = require('../dist/admin/admin-auth');
const { ROLES, PERMISSIONS, can, permissionsOf } = require('../dist/admin/permissions');
const { validate, MINIGAME_IDS, MINIGAME_CATALOG, MINIGAME_MIN_DURATION_MS, MINIGAME_CATALOG_VERSION, effectiveCatalog, CASUAL_MODES, RUNTIME_FLAGS, DEPLOY_ONLY_FLAGS, withDependents, diff } = require('../dist/admin/live-config');
const { redact, maskEmail, PERMISSION_KEY } = require('../dist/admin/admin-context');
const controllers = require('../dist/admin/admin.controller');
const { validateSeasonRules, rulesFor, rewardForLeague, DEFAULT_SEASON_RULES } = require('../dist/seasons/season-config');
const { FEATURES } = require('../dist/common/features');

const SECRET = 'x'.repeat(40);
const REQ = { timestamp: '1700000000', nonce: 'abcdefghijklmnop', method: 'POST', path: '/api/v1/admin/players?q=a', body: '{"a":1}', actorId: 'studio-user-1', role: 'GAME_ADMIN' };

test('ADMIN_API_KEYS parsing: rotation, role caps and weak secrets', () => {
  assert.deepEqual(parseAdminKeys(''), []);
  const keys = parseAdminKeys(`mzg-a:${SECRET}:SUPER_ADMIN|GAME_ADMIN, mzg-b:${'y'.repeat(32)}:ANALYTICS_VIEWER`);
  assert.equal(keys.length, 2);
  assert.ok(keys[0].roles.has('GAME_ADMIN'));
  assert.throws(() => parseAdminKeys('mzg-a:short:SUPER_ADMIN'), /32/);
  assert.throws(() => parseAdminKeys(`mzg-a:${SECRET}:ROOT`), /unknown role/);
  assert.throws(() => parseAdminKeys(`mzg-a:${SECRET}:SUPER_ADMIN,mzg-a:${SECRET}:SUPER_ADMIN`), /duplicate/);
  assert.throws(() => parseAdminKeys(`A B:${SECRET}:SUPER_ADMIN`), /keyId/);
});

test('signature covers every signed field and compares in constant time', () => {
  const signature = sign(SECRET, REQ);
  assert.match(signature, /^[0-9a-f]{64}$/);
  assert.ok(signatureMatches(SECRET, REQ, signature));
  assert.ok(canonical(REQ).startsWith('RRADMIN1\n'));
  assert.ok(canonical(REQ).includes(bodyHash(REQ.body)));
  for (const [field, value] of [['timestamp', '1700000001'], ['nonce', 'bbbbbbbbbbbbbbbb'], ['method', 'GET'], ['path', '/api/v1/admin/players'],
    ['body', '{"a":2}'], ['actorId', 'other'], ['role', 'SUPER_ADMIN']]) {
    assert.equal(signatureMatches(SECRET, { ...REQ, [field]: value }, signature), false, field);
  }
  assert.equal(signatureMatches('z'.repeat(40), REQ, signature), false);
  assert.equal(signatureMatches(SECRET, REQ, 'abc'), false, 'wrong length must not throw');
  assert.ok(signatureMatches(SECRET, REQ, signature.toUpperCase()), 'hex is case-insensitive');
});

test('timestamp window is ±300 s', () => {
  const now = 1_700_000_000_000;
  assert.ok(timestampFresh('1700000000', now));
  assert.ok(timestampFresh('1699999701', now));
  assert.equal(timestampFresh('1699999699', now), false);
  assert.equal(timestampFresh('1700000301', now), false);
  assert.equal(timestampFresh('1700000000.5', now), false);
  assert.equal(timestampFresh('', now), false);
});

test('RBAC matrix: SUPER_ADMIN holds everything, sensitive powers stay narrow', () => {
  assert.equal(ROLES.length, 7);
  for (const permission of Object.keys(PERMISSIONS)) assert.ok(can('SUPER_ADMIN', permission), permission);
  assert.deepEqual(permissionsOf('ANALYTICS_VIEWER').filter((p) => !p.endsWith('.read')), []);
  assert.equal(can('MARKETING_MANAGER', 'economy.grant'), false);
  assert.equal(can('PLAYER_SUPPORT', 'economy.grant.large'), false);
  assert.equal(can('MODERATOR', 'players.pii'), false);
  assert.equal(can('GAME_ADMIN', 'liveconfig.flags.write'), false);
  assert.equal(can('GAME_ADMIN', 'seasons.exceptional'), false);
  assert.deepEqual([...PERMISSIONS['audit.read']], ['SUPER_ADMIN']);
});

test('every admin route declares a permission (default deny)', () => {
  let routes = 0;
  for (const controller of Object.values(controllers)) {
    if (typeof controller !== 'function' || !Reflect.getMetadata('path', controller)) continue;
    for (const name of Object.getOwnPropertyNames(controller.prototype)) {
      const handler = controller.prototype[name];
      if (name === 'constructor' || typeof handler !== 'function' || Reflect.getMetadata('path', handler) === undefined) continue;
      routes += 1;
      const permission = Reflect.getMetadata(PERMISSION_KEY, handler);
      assert.ok(permission in PERMISSIONS, `${controller.name}.${name} has no permission`);
    }
  }
  assert.ok(routes >= 70, `expected the full admin surface, found ${routes}`);
});

test('MINIGAME_IDS match data/game_rules.tres', () => {
  const tres = fs.readFileSync(path.join(__dirname, '../../data/game_rules.tres'), 'utf8');
  const ids = [...tres.matchAll(/^id = &"([a-z0-9_]+)"/gm)].map((m) => m[1]);
  assert.deepEqual([...MINIGAME_IDS].sort(), [...new Set(ids)].sort());
  // Each sub_resource block: its id, category and minimum_difficulty (default 1) must match the backend catalog.
  for (const block of tres.split('[sub_resource').slice(1)) {
    const id = block.match(/^id = &"([a-z0-9_]+)"/m)?.[1];
    if (!id) continue;
    assert.equal(MINIGAME_CATALOG[id].category, block.match(/^category = &"([a-z]+)"/m)[1], id);
    assert.equal(MINIGAME_CATALOG[id].family, block.match(/^family = &"([a-z]+)"/m)[1], id);
    assert.equal(MINIGAME_CATALOG[id].mechanic, block.match(/^mechanic = &"([a-z_]+)"/m)[1], id);
    assert.equal(MINIGAME_CATALOG[id].min_difficulty, Number(block.match(/^minimum_difficulty = (\d+)/m)?.[1] ?? 1), id);
    assert.ok(MINIGAME_CATALOG[id].name.en && MINIGAME_CATALOG[id].name.tr, id);
    assert.equal(MINIGAME_MIN_DURATION_MS[id] ?? 1000, Number(block.match(/^minimum_duration_ms = (\d+)/m)?.[1] ?? 1000), id);
  }
});

test('OS45 catalog: metadata is exposed and durations below a game minimum are refused', () => {
  const row = effectiveCatalog(undefined).find((entry) => entry.id === 'dual_focus');
  assert.deepEqual([row.min_duration_ms, row.round_durations_ms, row.competitive, row.catalog_version, row.supported_difficulties.length],
    [3000, [3000, 4000, 5000], false, MINIGAME_CATALOG_VERSION, 4]);
  assert.ok(validate('minigames', { games: { dual_focus: { round_durations_ms: [1000, 3000] } } }).includes('dual_focus:DURATION_BELOW_MINIMUM'));
  assert.deepEqual(validate('minigames', { games: { dual_focus: { round_durations_ms: [3000, 5000] } } }), []);
});

test('effective catalog merges published overrides over registry defaults without widening them', () => {
  const rows = effectiveCatalog({ games: { quick_math: { enabled: false, min_difficulty: 1, max_difficulty: 6, modes: ['zen'] }, tap_target: { weight: 0 } } });
  assert.equal(rows.length, MINIGAME_IDS.length);
  const math = rows.find((row) => row.id === 'quick_math');
  assert.deepEqual([math.enabled, math.min_difficulty, math.max_difficulty, math.modes, math.overridden], [false, 3, 6, ['zen'], true]);
  assert.equal(rows.find((row) => row.id === 'tap_target').enabled, false);
  const plain = rows.find((row) => row.id === 'even_odd');
  assert.deepEqual([plain.enabled, plain.weight, plain.round_durations_ms.length, plain.overridden], [true, 100, 5, false]);
  assert.equal(effectiveCatalog(undefined).filter((row) => row.enabled).length, MINIGAME_IDS.length);
});

test('live config: minigames validation refuses unknown games, bad ranges and empty modes', () => {
  assert.deepEqual(validate('minigames', { games: {} }), []);
  assert.deepEqual(validate('minigames', { games: { [MINIGAME_IDS[0]]: { enabled: false, weight: 50, min_difficulty: 2, max_difficulty: 8, round_durations_ms: [1000, 2000] } } }), []);
  assert.ok(validate('minigames', { games: { nope: {} } }).includes('UNKNOWN_MINIGAME:nope'));
  assert.ok(validate('minigames', { games: { [MINIGAME_IDS[0]]: { weight: 101 } } }).some((e) => e.endsWith('WEIGHT_RANGE')));
  assert.ok(validate('minigames', { games: { [MINIGAME_IDS[0]]: { min_difficulty: 9, max_difficulty: 3 } } }).some((e) => e.endsWith('DIFFICULTY_RANGE')));
  assert.ok(validate('minigames', { games: { [MINIGAME_IDS[0]]: { round_durations_ms: [1500] } } }).some((e) => e.endsWith('DURATIONS_INVALID')));
  assert.ok(validate('minigames', { games: { [MINIGAME_IDS[0]]: { script: 'x' } } }).some((e) => e.includes('UNKNOWN_FIELD')));
  const allOff = Object.fromEntries(MINIGAME_IDS.map((id) => [id, { enabled: false }]));
  assert.deepEqual(validate('minigames', { games: allOff }).filter((e) => e.startsWith('EMPTY_CATALOG')).length, CASUAL_MODES.length);
  assert.deepEqual(validate('minigames', []), ['PAYLOAD_NOT_OBJECT']);
});

test('OS-43E.1 live config: notification policy, templates and ad payouts', () => {
  assert.deepEqual(validate('notifications', { max_daily_reminders: 1, min_interval_hours: 12, automations: { RETENTION_DAY_30: false } }), []);
  assert.ok(validate('notifications', { max_daily_reminders: 99 }).includes('MAX_DAILY_REMINDERS_RANGE'));
  assert.ok(validate('notifications', { automations: { CAMPAIGN_ANNOUNCEMENT: false } }).includes('UNKNOWN_AUTOMATION:CAMPAIGN_ANNOUNCEMENT'));
  assert.ok(validate('notifications', { quiet_hours_start: 0 }).some((e) => e.includes('UNKNOWN_FIELD')));
  assert.deepEqual(validate('templates', { overrides: { RANK_PROMOTION: { en: 'You made it to {league}!', tr: '{league} ligindesin!' } } }), []);
  assert.ok(validate('templates', { overrides: { RANK_PROMOTION: { en: 'Hi {name}', tr: 'Selam' } } }).includes('RANK_PROMOTION:EN_UNKNOWN_VARIABLE:name'));
  assert.ok(validate('templates', { overrides: { SEASON_STARTED: { en: 'Go to https://evil.example', tr: 'x' } } }).includes('SEASON_STARTED:EN_UNSAFE_TEXT'));
  assert.ok(validate('templates', { overrides: { SEASON_STARTED: { en: 'www.x.co', tr: 'x' } } }).includes('SEASON_STARTED:EN_UNSAFE_TEXT'));
  assert.ok(validate('templates', { overrides: { SEASON_STARTED: { en: 'x'.repeat(161), tr: 'x' } } }).includes('SEASON_STARTED:EN_TOO_LONG'));
  assert.ok(validate('templates', { overrides: { SEASON_STARTED: { en: 'Only English' } } }).includes('SEASON_STARTED:TR_REQUIRED'));
  assert.ok(validate('templates', { overrides: { SUPPORT_MESSAGE: { en: 'x', tr: 'y' } } }).includes('UNKNOWN_TEMPLATE:SUPPORT_MESSAGE'));
  assert.ok(validate('templates', { overrides: { SEASON_STARTED: { en: 'x', tr: 'y', title: 'z' } } }).some((e) => e.includes('UNKNOWN_FIELD')));
  assert.deepEqual(validate('ads', { rewarded_amounts: { shop_bonus: 10 }, kill_switch: true }), []);
  assert.ok(validate('ads', { rewarded_amounts: { shop_bonus: 26 } }).includes('SHOP_BONUS_AMOUNT_ABOVE_SERVER_CAP'));
  assert.ok(validate('ads', { rewarded_amounts: { shop_bonus: 0 } }).includes('SHOP_BONUS_AMOUNT_ABOVE_SERVER_CAP'));
  assert.ok(validate('ads', { rewarded_amounts: { jackpot: 1 } }).includes('UNKNOWN_REWARD_TYPE:jackpot'));
});

test('live config: ads may only get stricter than the OS-39 safety floors', () => {
  assert.deepEqual(validate('ads', { interstitial_min_interval_seconds: 300, interstitial_max_per_day: 6, banner_enabled: false }), []);
  assert.ok(validate('ads', { interstitial_min_interval_seconds: 30 }).some((e) => e.includes('SAFETY_FLOOR')));
  assert.ok(validate('ads', { interstitial_max_per_day: 50 }).some((e) => e.includes('SAFETY_FLOOR')));
  assert.ok(validate('ads', { placements: ['mid_round'] }).includes('UNSAFE_PLACEMENT'));
  assert.ok(validate('ads', { rewarded_daily_limits: { unknown_type: 1 } }).some((e) => e.startsWith('UNKNOWN_REWARD_TYPE')));
});

test('live config: flags are kill switches only, with dependencies', () => {
  assert.deepEqual([...RUNTIME_FLAGS, ...DEPLOY_ONLY_FLAGS].sort(), [...FEATURES].sort());
  assert.ok(validate('flags', { disabled: ['FEATURE_ADMIN_API'] }).some((e) => e.startsWith('FLAG_NOT_RUNTIME_SAFE')));
  assert.ok(validate('flags', { disabled: ['FEATURE_NOPE'] }).some((e) => e.startsWith('FLAG_NOT_RUNTIME_SAFE')));
  assert.ok(validate('flags', { disabled: 'FEATURE_PUSH_NOTIFICATIONS' }).includes('DISABLED_NOT_ARRAY'));
  const cascade = withDependents(['FEATURE_PUSH_NOTIFICATIONS']);
  assert.ok(cascade.includes('FEATURE_PUSH_NOTIFICATIONS') && cascade.length > 1);
  assert.deepEqual(validate('flags', { disabled: cascade }), []);
  assert.ok(validate('flags', { disabled: ['FEATURE_PUSH_NOTIFICATIONS'] }).some((e) => e.startsWith('FLAG_DEPENDENCY')));
  assert.deepEqual(validate('flags', { disabled: ['FEATURE_PUSH_NOTIFICATIONS'] }, { enabled: () => false }), [], 'dependents already off');
  assert.ok(diff({ a: 1 }, { a: 2 }).length >= 1);
});

test('audit redaction drops secrets and masks e-mails', () => {
  const out = redact({ token: 't', passwordHash: 'h', nested: { receipt: 'r', email: 'player@example.com', n: 1n }, ok: 'yes' });
  assert.equal(out.token, '[redacted]');
  assert.equal(out.passwordHash, '[redacted]');
  assert.equal(out.nested.receipt, '[redacted]');
  assert.equal(out.nested.email, 'p***@example.com');
  assert.equal(out.nested.n, '1');
  assert.equal(out.ok, 'yes');
  assert.equal(maskEmail('ab@x.io'), 'a***@x.io');
});

test('season rules: bounded custom rules, defaults unchanged', () => {
  assert.equal(rulesFor(null), DEFAULT_SEASON_RULES);
  assert.deepEqual(validateSeasonRules({ min_verified_matches: 10, reset_factor: 0.5 }), []);
  assert.ok(validateSeasonRules({ min_verified_matches: 0 }).includes('MIN_VERIFIED_MATCHES_RANGE'));
  assert.ok(validateSeasonRules({ reset_factor: 2 }).includes('RESET_FACTOR_RANGE'));
  assert.ok(validateSeasonRules({ rewards: { bronze: { sc: 1, cosmetics: [] } } }).some((e) => e.startsWith('REWARD_TIER_MISSING')));
  assert.ok(validateSeasonRules({ drop_tables: true }).includes('UNKNOWN_FIELD:drop_tables'));
  const custom = rulesFor({ rulesConfig: { rewards: { bronze: { sc: 7, cosmetics: ['badge_x'] } } } });
  assert.deepEqual(rewardForLeague('bronze', 'season_02', custom), { sc: 7, cosmetics: ['badge_x'], league: 'bronze' });
  assert.equal(rewardForLeague('bronze').sc, DEFAULT_SEASON_RULES.byLeague.bronze.sc);
});
