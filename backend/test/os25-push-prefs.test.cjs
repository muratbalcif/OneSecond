'use strict';

const { describe, it } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const fs = require('node:fs');

describe('OS-25 push + revoke contracts', () => {
  it('push service blocks secret-looking payload keys', () => {
    // OS-40 split the worker: sanitising in outbox.ts, policy reasons in policy.ts, FCM in fcm.ts.
    const read = (file) => fs.readFileSync(path.join(__dirname, '../src/notifications', file), 'utf8');
    assert.match(read('outbox.ts'), /token\|secret\|password\|authorization\|receipt/i);
    assert.match(read('push.service.ts'), /FCM_CREDENTIALS_MISSING/);
    assert.match(read('policy.ts'), /PREFS_DISABLED/);
    assert.match(read('policy.ts'), /QUIET_HOURS/);
    assert.match(read('fcm.ts'), /sendEachForMulticast/);
  });

  it('purchase grant revoke never claws back wallet SC', () => {
    const source = fs.readFileSync(
      path.join(__dirname, '../src/monetization/purchase-grant.service.ts'),
      'utf8',
    );
    assert.match(source, /never claw/);
    assert.match(source, /async revoke\(/);
    assert.doesNotMatch(source, /balance:\s*\{\s*decrement/);
  });

  it('export package id remains com.mzglabs.reflexrush', () => {
    const presets = fs.readFileSync(
      path.join(__dirname, '../../export_presets.cfg'),
      'utf8',
    );
    assert.match(presets, /package\/unique_name="com\.mzglabs\.reflexrush"/);
    assert.match(presets, /application\/bundle_identifier="com\.mzglabs\.reflexrush"/);
  });
});
