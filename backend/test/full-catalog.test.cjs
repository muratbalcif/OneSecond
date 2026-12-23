const { test } = require('node:test');
const assert = require('node:assert/strict');
const catalog = require('../dist/competitive-runs/catalog');
const { replay } = require('../dist/competitive-runs/rules');
const { Config } = require('../dist/config/config');

const SEED = 'abcdef0123456789abcdef0123456789';
const base = { duration_ms: 3000, ruleset_version: 2, client_version: '1.0', capability_partition: 'one_handed', assistance_partition: 'standard' };
const rounds = (make) => Array.from({ length: 10 }, (_, i) => make(i + 1));
const answers = (list, miss = -1) => list.map((c, i) => {
  const none = c.input_kind === 'none';
  const wrong = i === miss;
  return {
    round_id: c.round_id, microgame_id: c.microgame_id, challenge_digest: c.challenge_digest, outcome: wrong ? 'failed' : 'success',
    active_elapsed_ms: none ? c.duration_ms : 700, pause_intervals: [],
    inputs: none ? [] : [{ x: c.input_kind === 'tap' ? c.x : wrong ? (c.expected + 1) % 4 : c.expected, y: c.input_kind === 'tap' ? c.y : 0, at_ms: 700 }],
  };
});
const submission = (list, score) => ({ ticket: 'a'.repeat(64), ruleset_version: 2, final_score: score, rounds: [], completion_reason: 'completed',
  session_duration_ms: list.reduce((sum, row) => sum + row.active_elapsed_ms, 0) });

test('the full catalog only appends: runs issued before it keep their games and digests', () => {
  assert.deepEqual(catalog.catalogGames(3).slice(0, 10), catalog.catalogGames());
  assert.equal(new Set(catalog.catalogGames(3)).size, 76);
  assert.deepEqual(catalog.rankedRoundOrder(SEED).slice().sort(), [...catalog.RANKED_GAME_IDS].sort());
  assert.deepEqual(catalog.rankedChallenge(SEED, 4), catalog.rankedChallenge(SEED, 4, catalog.RANKED_GAME_IDS));
});

test('ranked, daily and duel runs draw ten different games and are graded with the catalog they stored', () => {
  const games = catalog.catalogGames(3);
  const drawn = rounds((id) => catalog.rankedChallenge(SEED, id, games));
  assert.equal(new Set(drawn.map((r) => r.microgame_id)).size, 10);
  const played = answers(drawn);
  const missed = answers(drawn, 3);
  for (const mode_id of ['ranked', 'daily']) {
    assert.equal(replay({ ...base, mode_id, catalog: 3 }, SEED, played, submission(played, 10))?.score, 10);
    assert.equal(replay({ ...base, mode_id, catalog: 3 }, SEED, missed, submission(missed, 9))?.score, 9);
    assert.equal(replay({ ...base, mode_id, catalog: 3 }, SEED, missed, submission(missed, 10)), null, 'a claimed point is refused');
    assert.equal(replay({ ...base, mode_id }, SEED, played, submission(played, 10)), null, 'an old run cannot be graded with the new games');
  }
  const match = { difficulty: 'expert', round_duration_ms: 2000, rounds: 10, catalog: 3 };
  const duel = answers(rounds((id) => catalog.matchRound(SEED, id, match)));
  assert.equal(replay({ ...base, mode_id: 'duel', match, catalog: 3 }, SEED, duel, submission(duel, 10))?.score, 10);
});

test('every match setup has ten games that fit the round', () => {
  for (const difficulty of catalog.MATCH_DIFFICULTIES) {
    for (const round_duration_ms of catalog.MATCH_DURATIONS_MS) {
      assert.ok(catalog.matchGames({ difficulty, round_duration_ms, rounds: 10, catalog: 3 }).length >= 10, `${difficulty}:${round_duration_ms}`);
    }
  }
  assert.equal(catalog.rulesFromColumns('hard', 2000, 2).catalog, undefined);
  assert.equal(catalog.rulesFromColumns('hard', 2000, 3).catalog, 3);
});

test('FULL_GAME_CATALOG_FROM switches at UTC midnight, is off by default and must be a date', () => {
  const at = (iso) => Config.prototype.gameCatalog.call({ fullGameCatalogFrom: '2027-01-10' }, new Date(iso));
  assert.equal(at('2027-01-09T23:59:59Z'), undefined);
  assert.equal(at('2027-01-10T00:00:00Z'), 3);
  assert.equal(Config.prototype.gameCatalog.call({ fullGameCatalogFrom: '' }), undefined);
});
