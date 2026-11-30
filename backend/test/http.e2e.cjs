const assert = require('node:assert/strict');
const { test } = require('node:test');

test('application exposes readiness, versioned config, OpenAPI and safe error envelopes', {
  skip: !process.env.OS10_TEST_DATABASE_URL, timeout: 20000,
}, async () => {
  process.env.NODE_ENV = 'test';
  process.env.FEATURE_ONLINE_AUTH = 'false';
  process.env.FEATURE_FRIENDS = 'true';
  process.env.RATE_LIMIT_ENABLED = 'true';
  process.env.RATE_LIMIT_IP_PER_MINUTE = '6';
  process.env.BODY_LIMIT_BYTES = '4096';
  const { createApi } = require('../dist/main');
  const app = await createApi();
  try {
    await app.listen(0, '127.0.0.1');
    const base = (await app.getUrl()) + '/api/v1';
    const call = (route, options) => fetch(base + route, options);
    let live;
    for (let attempt = 0; attempt < 30; attempt += 1) {
      live = await call('/health/ready');
      if (live.status === 200) break;
      await new Promise(resolve => setTimeout(resolve, 100));
    }
    assert.equal(live?.status, 200);
    assert.deepEqual(await live.json(), { status: 'ready' });
    assert.equal((await call('/health/live')).status, 200);

    const config = await call('/config');
    assert.equal(config.status, 200);
    assert.equal(config.headers.get('x-content-type-options'), 'nosniff');
    assert.equal(config.headers.get('cache-control'), 'no-store');
    const result = await config.json();
    assert.equal(result.features.FEATURE_FRIENDS, false);
    assert.equal(result.features.FEATURE_ONLINE_AUTH, false);
    assert.match(result.utcTime, /^\d{4}-\d\d-\d\dT.+Z$/);

    const openApi = await call('/openapi.json');
    assert.equal(openApi.status, 200);
    const schema = await openApi.json();
    assert.ok(schema.paths['/api/v1/auth/bootstrap']);

    const auth = await call('/auth/bootstrap', { method: 'POST' });
    assert.equal(auth.status, 404);
    const disabled = await auth.json();
    assert.equal(disabled.error.code, 'FEATURE_DISABLED');
    assert.equal(disabled.error.requestId, auth.headers.get('x-request-id'));

    const oversized = await call('/auth/bootstrap', {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ invalid: 'x'.repeat(5000) }),
    });
    assert.equal(oversized.status, 413);
    assert.equal((await oversized.json()).error.code, 'PAYLOAD_TOO_LARGE');

    const malformed = await call('/auth/bootstrap', {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: '{',
    });
    assert.equal(malformed.status, 400);
    assert.equal((await malformed.json()).error.code, 'INVALID_REQUEST');

    let limited;
    for (let attempt = 0; attempt < 8; attempt += 1) {
      limited = await call('/config');
      if (limited.status === 429) break;
    }
    assert.equal(limited?.status, 429);
    assert.equal((await limited.json()).error.code, 'RATE_LIMITED');
  } finally {
    await app.close();
  }
});
