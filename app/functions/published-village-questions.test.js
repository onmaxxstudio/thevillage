'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {createPublishedVillageQuestions} = require('./published-village-questions');

const now = Date.parse('2026-12-30T05:00:00Z');
function row(id, status, millis, question = 'A question') {
  return {id, data: () => ({status, publishAt: {toMillis: () => millis}, question, privateField: 'not returned'})};
}
function fixture(rows, locked = false) {
  const calls = [];
  const query = {
    where(...args) { calls.push(['where', ...args]); return this; },
    orderBy(...args) { calls.push(['orderBy', ...args]); return this; },
    limit(...args) { calls.push(['limit', ...args]); return this; },
  };
  const lock = {lock: true};
  const db = {
    collection(name) {
      calls.push(['collection', name]);
      return name === 'account_deletion_locks' ? {doc: uid => {
        calls.push(['lock', uid]); return lock;
      }} : query;
    },
    async runTransaction(fn) {
      return fn({async get(ref) {
        if (ref === lock) return {exists: locked};
        calls.push(['get']);
        return {docs: rows};
      }});
    },
  };
  return {calls, read: createPublishedVillageQuestions({db, now: () => now})};
}

test('server decides exact publication boundary and returns original IDs only', async () => {
  const {calls, read} = fixture([
    row('draft', 'draft', now - 1),
    row('future', 'published', now + 1),
    row('legacy-id', 'published', now, 'Published at midnight Eastern'),
    row('older', 'published', now - 1000),
    row('invalid', 'published', NaN),
  ]);
  const result = await read('regular-member', {archive: false});
  assert.deepEqual(result, {questions: [
    {id: 'legacy-id', question: 'Published at midnight Eastern', publishAtMillis: now}
  ]});
  assert.deepEqual(calls, [
    ['collection', 'village_daily_questions'],
    ['where', 'status', '==', 'published'],
    ['where', 'publishAt', '<=', new Date(now)],
    ['orderBy', 'publishAt', 'desc'], ['limit', 1],
    ['collection', 'account_deletion_locks'], ['lock', 'regular-member'], ['get']
  ]);
});

test('guest cannot query, and clients cannot override server time or limit', async () => {
  const {calls, read} = fixture([]);
  await assert.rejects(read(null, {archive: false}), {code: 'unauthenticated'});
  await assert.rejects(read('member', {archive: true, cutoff: now + 100000}), {code: 'invalid-argument'});
  await assert.rejects(read('member', {archive: 'yes'}), {code: 'invalid-argument'});
  assert.deepEqual(calls, []);
});

test('archive is bounded and excludes drafts, future and malformed rows', async () => {
  const {calls, read} = fixture([
    row('future', 'published', now + 1),
    row('draft', 'draft', now - 1),
    ...Array.from({length: 70}, (_, i) => row('id-' + i, 'published', now - i))
  ]);
  const {questions} = await read('member', {archive: true});
  assert.equal(questions.length, 61);
  assert.equal(questions[0].id, 'id-0');
  assert.equal(questions[60].id, 'id-60');
  assert.ok(calls.some(call => call[0] === 'limit' && call[1] === 61));
});

test('deletion-locked accounts cannot read the published question list', async () => {
  const {calls, read} = fixture([row('published', 'published', now)], true);
  await assert.rejects(read('locked-user', {archive: false}), {code: 'permission-denied'});
  assert.ok(!calls.some(call => call[0] === 'get'));
});
