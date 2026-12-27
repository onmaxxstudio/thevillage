'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {PROTECTED_FOUNDER_UID, acquireAccountDeletionLock, reserveVillagePlusCheckout} = require('./deletion-lock');

// Serializable transaction fake tests business logic; real Firestore contention
// and security-rule coverage are separate emulator/sandbox release gates.
function fake(seed = {}) {
  const records = new Map(Object.entries(seed)); let tail = Promise.resolve();
  return {records, collection: name => ({doc: uid => name+'/'+uid}),
    runTransaction(fn) {
      const result = tail.then(async () => {
        const writes = [];
        const value = await fn({
          get: async key => ({exists:records.has(key), get: field => records.get(key)?.[field]}),
          create: (key, data) => writes.push(() => {if(records.has(key)) throw Error('exists'); records.set(key,data);}),
          update: (key, data) => writes.push(() => records.set(key,{...records.get(key),...data}))
        });
        writes.forEach(write => write()); return value;
      });
      tail = result.catch(() => {}); return result;
    }};
}
const pending = {'account_deletion_requests/a':{status:'pending'}};
const acquire = db => acquireAccountDeletionLock({db,uid:'a',operationId:'test'});
const checkout = db => reserveVillagePlusCheckout({db,uid:'a'});

test('only one worker can acquire a pending deletion', async () => {
  const db = fake(pending);
  const results = await Promise.all([acquire(db),acquire(db)]);
  assert.equal(results.filter(r=>r.acquired).length,1);
  assert.equal(db.records.get('account_deletion_requests/a').status,'processing');
  assert.equal(db.records.get('account_deletion_locks/a').operationId,'test');
});
test('no pending request cannot acquire a lock', async () => {
  const db = fake(); assert.equal((await acquire(db)).reason,'not-pending');
  assert.equal(db.records.size,0);
});
test('billing or admin record prevents automated deletion', async () => {
  for(const root of ['village_plus_memberships','admins','app_admins']) {
    const db = fake({...pending,[root+'/a']:{}});
    assert.equal((await acquire(db)).reason,'review-required');
    assert.equal(db.records.has('account_deletion_locks/a'),false);
  }
});
test('pending request and existing lock block checkout', async () => {
  for(const seed of [pending,{'account_deletion_locks/a':{}}]) {
    const db = fake(seed);
    await assert.rejects(checkout(db), {code:'deletion-in-progress'});
    assert.equal(db.records.has('village_plus_memberships/a'),false);
  }
});
test('checkout reservation prevents subsequent deletion acquisition', async () => {
  const db = fake(); assert.equal((await checkout(db)).exists,false);
  db.records.set('account_deletion_requests/a',{status:'pending'});
  assert.equal((await acquire(db)).reason,'review-required');
});
test('another member remains unaffected', async () => {
  const db = fake(pending); await acquire(db);
  await reserveVillagePlusCheckout({db,uid:'b'});
  assert.equal(db.records.has('village_plus_memberships/b'),true);
  assert.equal(db.records.has('village_plus_memberships/a'),false);
});

test('founder is protected even without an admin document', async () => {
  const db = fake({['account_deletion_requests/'+PROTECTED_FOUNDER_UID]:{status:'pending'}});
  const result = await acquireAccountDeletionLock({db,uid:PROTECTED_FOUNDER_UID,operationId:'test'});
  assert.deepEqual(result,{acquired:false,reason:'review-required'});
  assert.equal(db.records.has('account_deletion_locks/'+PROTECTED_FOUNDER_UID),false);
});
