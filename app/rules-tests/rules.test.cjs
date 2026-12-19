const { test, before, after, afterEach } = require('node:test');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { initializeTestEnvironment, assertSucceeds, assertFails } = require('@firebase/rules-unit-testing');
const { doc, setDoc, getDoc, serverTimestamp, Timestamp } = require('firebase/firestore');

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-village',
    firestore: { rules: readFileSync(resolve(__dirname, '../firestore.rules'), 'utf8') },
  });
});
afterEach(async () => { if (env) await env.clearFirestore(); });
after(async () => { if (env) await env.cleanup(); });

function checkIn() {
  return {
    mood: 'Good', details: '', periodStarted: false, periodEnded: false,
    spotting: false, flowLevel: '', symptoms: [], feelingTags: [],
    healthNotes: '', createdAt: Timestamp.now(), updatedAt: serverTimestamp(),
  };
}

test('members can save and read their own daily check-in', async () => {
  const db = env.authenticatedContext('alice').firestore();
  const ref = doc(db, 'check_ins/alice/items/2026-12-18');
  await assertSucceeds(setDoc(ref, checkIn()));
  await assertSucceeds(getDoc(ref));
});

test('other members cannot read or write private check-ins', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  const bob = env.authenticatedContext('bob').firestore();
  const path = 'check_ins/alice/items/2026-12-18';
  await assertSucceeds(setDoc(doc(alice, path), checkIn()));
  await assertFails(getDoc(doc(bob, path)));
  await assertFails(setDoc(doc(bob, path), checkIn()));
});

test('invalid symptom lists and unauthenticated writes are rejected', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  const guest = env.unauthenticatedContext().firestore();
  await assertFails(setDoc(doc(alice, 'check_ins/alice/items/2026-12-18'),
    { ...checkIn(), symptoms: Array(7).fill('example') }));
  await assertFails(setDoc(doc(guest, 'check_ins/alice/items/2026-12-18'), checkIn()));
});

test('private journals and premium progress cannot be read by another member', async () => {
  const bob = env.authenticatedContext('bob').firestore();
  await assertFails(getDoc(doc(bob, 'private_journals/alice/entries/example')));
  await assertFails(getDoc(doc(bob, 'users/alice/monthlyFocus/2026-12')));
});


test('replies cannot be removed or rewritten by other members', async () => {
  const original = { id: '1', text: 'Original', author: '@alice', authorUid: 'alice',
    createdAt: Timestamp.now(), supportTokens: [], supportCount: 0 };
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(), 'village_posts/post1'), { replies: [original] });
    await setDoc(doc(ctx.firestore(), 'users/bob'), { username: 'bob' });
  });
  const bob = env.authenticatedContext('bob').firestore();
  const ref = doc(bob, 'village_posts/post1');
  const reply = { id: '2', text: 'Hello', author: '@bob', authorUid: 'bob',
    createdAt: Timestamp.now(), supportTokens: [], supportCount: 0 };
  const { updateDoc } = require('firebase/firestore');
  await assertFails(updateDoc(ref, { replies: [] }));
  await assertFails(updateDoc(ref, { replies: [{ ...original, text: 'Changed' }] }));
  await assertFails(updateDoc(ref, { replies: [original, { ...reply, authorUid: 'alice' }] }));
  await assertSucceeds(updateDoc(ref, { replies: [original, reply] }));
});

test('support only changes one reply and cannot be repeated', async () => {
  const { createHash } = require('node:crypto');
  const { updateDoc } = require('firebase/firestore');
  const original = { id: '1', text: 'Original', author: '@alice', authorUid: 'alice',
    createdAt: Timestamp.now(), supportTokens: [], supportCount: 0 };
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(), 'village_posts/post1'), { replies: [original] });
  });
  const bob = env.authenticatedContext('bob').firestore();
  const ref = doc(bob, 'village_posts/post1');
  const token = createHash('sha256').update('post1/1/bob').digest('hex');
  await assertFails(updateDoc(ref, { replyMutationIndex: 0,
    replies: [{ ...original, supportTokens: ['fake'], supportCount: 1 }] }));
  const { writeBatch } = require('firebase/firestore');
  const batch = writeBatch(bob);
  batch.set(doc(bob, 'users/bob/reply_support_tokens/post1_1'),
    { postId: 'post1', replyId: '1', token });
  batch.update(ref, { replyMutationIndex: 0,
    replies: [{ ...original, supportTokens: [token], supportCount: 1 }] });
  await assertSucceeds(batch.commit());
  await assertFails(updateDoc(ref, { replyMutationIndex: 0,
    replies: [{ ...original, supportTokens: [token, token], supportCount: 2 }] }));
});
