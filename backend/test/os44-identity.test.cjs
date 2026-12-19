const { test } = require('node:test');
const assert = require('node:assert/strict');
const { parseSearchQuery, normalizeFriendCode, presentPlayer, playerName } = require('../dist/social/player-identity');

test('friend code spellings normalize to OS-XXXXXX', () => {
  for (const raw of ['OS-ABC234', 'os-abc234', 'os abc234', 'OSABC234', 'abc234', ' OS_ABC234 ']) {
    assert.equal(normalizeFriendCode(raw), 'OS-ABC234', raw);
  }
  for (const raw of ['OS-ABC23', 'OS-ABCI34', 'OS-ABC0O4', '', null, 42, 'XYABC234']) {
    assert.equal(normalizeFriendCode(raw), null, String(raw));
  }
});

test('search query detects code, username and pasted share text', () => {
  assert.deepEqual(parseSearchQuery('  OS-abc234 ').code, 'OS-ABC234');
  assert.equal(parseSearchQuery('Add me in Reflex Rush! My code: OS-ABC234 https://x').code, 'OS-ABC234');
  assert.equal(parseSearchQuery('abc234').code, 'OS-ABC234');
  assert.equal(parseSearchQuery('abc234').username, 'abc234'); // ambiguous: both are tried
  assert.deepEqual(
    { code: parseSearchQuery('@Murat_42').code, username: parseSearchQuery('@Murat_42').username },
    { code: null, username: 'murat_42' },
  );
  // The app's "@" form never reads a code-shaped username as a friend code.
  assert.deepEqual([parseSearchQuery('@OSABC234').code, parseSearchQuery('@abc234').code], [null, null]);
  assert.equal(parseSearchQuery('@OSABC234').username, 'osabc234');
  assert.equal(parseSearchQuery('ab').username, null);
  assert.equal(parseSearchQuery('bad name!').username, null);
});

const base = {
  id: 'p1', publicCode: 'OS-ABC234',
  profile: { displayName: null, avatarId: 'avatar_cat', country: 'TR', publicProfile: true, showOnlineStatus: true, showCountry: true, showPublicStats: true, duelInvites: true, friendRequests: true },
  credential: { username: 'Murat_42' },
  progression: null,
  rankedRating: null,
};

test('presented name is never null: username > guest nickname > code', () => {
  assert.equal(presentPlayer(base).display_name, 'Murat_42');
  assert.equal(presentPlayer({ ...base, profile: { ...base.profile, displayName: '  Mu  ' } }).display_name, 'Murat_42');
  assert.equal(presentPlayer({ ...base, credential: null, profile: { ...base.profile, displayName: '  Mu  ' } }).display_name, 'Mu');
  assert.equal(presentPlayer({ ...base, credential: null }).display_name, 'OS-ABC234');
  assert.equal(playerName({ publicCode: 'OS-ABC234', profile: null, credential: null }), 'OS-ABC234');
});

test('public DTO exposes no private identity and respects privacy', () => {
  const dto = presentPlayer({ ...base, profile: { ...base.profile, showCountry: false, showPublicStats: false } });
  assert.equal(dto.country, null);
  assert.equal(dto.league, null);
  assert.equal(dto.username, 'Murat_42');
  assert.equal(dto.is_bot, false);
  const keys = Object.keys(dto).join(',');
  assert.doesNotMatch(keys, /email|firebase|uid|password|recovery/i);
});
