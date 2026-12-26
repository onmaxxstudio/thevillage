'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {selectResetApiKey, normalizeUsername, requestUsernameReset} = require('./username-password-reset');

function fixture() {
  const records = new Map();
  const claims = new Map([['ariel', {uid:'u1'}], ['social', {uid:'u2'}]]);
  const db = {
    collection(name) { return {doc(id) {
      const key = name + '/' + id;
      return {key, async get() {
        const data = name === 'usernames' ? claims.get(id) : records.get(key);
        return {exists: !!data, get: field => data?.[field]};
      }};
    }}; },
    async runTransaction(fn) {
      return fn({get: ref => ref.get(), set: (ref, data) => records.set(ref.key, data)});
    },
  };
  const sent = [];
  const auth = {async getUser(uid) {
    return {email: uid + '@example.com', disabled:false,
      providerData:[{providerId:uid === 'u1' ? 'password' : 'google.com'}]};
  }};
  const request = (username, ip = '127.0.0.1') => requestUsernameReset({
    username, ip, db, auth, apiKey:'test', now:1000,
    send: async (key, email) => sent.push({key, email}),
  });
  return {request, sent};
}

test('normalizes handles and rejects invalid input', () => {
  assert.equal(normalizeUsername(' @Ariel '), 'ariel');
  assert.equal(normalizeUsername('a@b.com'), null);
  assert.equal(normalizeUsername(null), null);
});
test('sends only to the password account email', async () => {
  const {request, sent} = fixture();
  assert.equal(await request('@Ariel'), undefined);
  await request('missing');
  await request('social');
  assert.deepEqual(sent, [{key:'test', email:'u1@example.com'}]);
});
test('limits repeated requests per account across IPs', async () => {
  const {request, sent} = fixture();
  for (let i = 0; i < 5; i++) await request('ariel', 'ip' + i);
  assert.equal(sent.length, 3);
});
test('limits requests per IP', async () => {
  const {request, sent} = fixture();
  for (let i = 0; i < 8; i++) await request('missing');
  await request('ariel');
  assert.equal(sent.length, 0);
});

test('isolates sandbox and production recovery configuration', () => {
  const production = 'AIza' + 'p'.repeat(35);
  const sandbox = 'AIza' + 's'.repeat(35);
  assert.equal(selectResetApiKey('the-village-d7af4', production, sandbox), production);
  assert.equal(selectResetApiKey('village-plus-payments-test', production, sandbox), sandbox);
  assert.equal(selectResetApiKey('village-plus-payments-test', production, production), null);
  assert.equal(selectResetApiKey('village-plus-payments-test', production, undefined), null);
  assert.equal(selectResetApiKey('village-plus-payments-test', production, 'bad'), null);
  assert.equal(selectResetApiKey('unknown', production, sandbox), null);
});
