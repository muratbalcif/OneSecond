const assert = require('node:assert/strict');
const { test } = require('node:test');
const { parseBatch } = require('../dist/cloud-sync/cloud-sync.service');

const deviceId = 'test-device';
const operation = { operationId: 'test-operation', schemaVersion: 1, baseRevision: 0,
  operationType: 'preferences', payload: { high_contrast: true, language: 'tr' } };

test('sync schema only allows bounded, non-competitive data', () => {
  assert.deepEqual(parseBatch({ deviceId, operations: [operation] }).operations, [operation]);
  for (const invalid of [
    { ...operation, payload: { refresh_token: 'test' } },
    { ...operation, operationType: 'progression', payload: { total_xp: 1000 } },
    { ...operation, payload: { round_duration_ms: 8000 } },
    { ...operation, schemaVersion: 2 },
    { ...operation, baseRevision: -1 },
  ]) {
    assert.throws(() => parseBatch({ deviceId, operations: [invalid] }), { code: 'INVALID_SYNC_OPERATION' });
  }
  assert.throws(() => parseBatch({ deviceId, operations: Array(33).fill(operation) }),
    { code: 'INVALID_SYNC_OPERATION' });
});
