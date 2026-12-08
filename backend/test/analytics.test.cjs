const test = require('node:test');
const assert = require('node:assert/strict');
const { validateBatch } = require('../dist/analytics/event-schema');
const { randomUUID } = require('node:crypto');

const at = new Date('2026-12-07T10:00:00.000Z');
const event = {id:randomUUID(), type:'minigame_outcome', at:at.toISOString(), platform:'ios',locale:'en',app_version:'1.2.3',
  game:'tap_target',mode:'classic',difficulty:1,outcome:'success',reaction_ms:100};

test('analytics accepts bounded offline events and normalizes UTC', () => {
  assert.equal(validateBatch({version:1,events:[event]}, at)[0].occurredAt.toISOString(),at.toISOString());
});

test('analytics rejects unsupported versions, fields, invalid combinations and oversized batches', () => {
  for (const body of [
    {version:2,events:[event]}, {version:1,events:[{...event,token:'private'}]},
    {version:1,events:[{...event,reaction_ms:100000}]}, {version:1,events:[{...event,game:'arbitrary'}]},
    {version:1,events:[{...event,at:'2026-02-30T10:00:00Z'}]},
    {version:1,events:Array.from({length:51},()=>event)},
  ]) assert.throws(()=>validateBatch(body,at));
});

test('game_start may report the applied minigames config version; other events may not', () => {
  const start = {id:randomUUID(), type:'game_start', at:at.toISOString(), platform:'android', locale:'tr', app_version:'1.2.3', mode:'classic'};
  assert.equal(validateBatch({version:1,events:[{...start,config_version:7}]},at)[0].configVersion,7);
  assert.equal(validateBatch({version:1,events:[start]},at)[0].configVersion,undefined);
  assert.throws(()=>validateBatch({version:1,events:[{...start,config_version:-1}]},at));
  assert.throws(()=>validateBatch({version:1,events:[{...event,config_version:7}]},at));
});
