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


// Ownership receipts are created with the actual post, never independently.
function villagePost(author, authorUid) {
  return {
    question: 'A synthetic community discussion',
    category: 'Relationships', audience: 'The Village', author,
    ...(authorUid ? {authorUid} : {}),
    createdAt: Timestamp.now(), needsSupport: false,
    supportIntent: 'Perspective', followUpStatus: 'Open',
    supportCount: 0, replies: [],
  };
}
function newPostBatch(db, id, uid, post) {
  const { writeBatch } = require('firebase/firestore');
  const batch = writeBatch(db);
  batch.set(doc(db, 'village_posts/' + id), post);
  batch.set(doc(db, 'village_post_owners/' + id), {
    uid, createdAt: serverTimestamp(),
  });
  return batch;
}

test('named posts and owner receipts must be created together by the author', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  const bob = env.authenticatedContext('bob').firestore();
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(), 'anonymous_identities/alice'), {name:'KindOak21'});
    await setDoc(doc(ctx.firestore(), 'anonymous_identities/bob'), {name:'CalmSky32'});
  });
  await assertFails(setDoc(doc(alice, 'village_posts/unpaired'), villagePost('@alice','alice')));
  await assertFails(setDoc(doc(alice, 'village_post_owners/unpaired'), {uid:'alice', createdAt:serverTimestamp()}));
  await assertFails(newPostBatch(bob, 'spoofed', 'bob', villagePost('@alice','alice')).commit());
  await assertSucceeds(newPostBatch(alice, 'paired', 'alice', villagePost('@alice','alice')).commit());
  const {updateDoc, deleteDoc, writeBatch} = require('firebase/firestore');
  await assertSucceeds(updateDoc(doc(alice,'village_posts/paired'),{question:'A revised synthetic discussion'}));
  await assertFails(deleteDoc(doc(alice,'village_post_owners/paired')));
  await assertFails(deleteDoc(doc(bob,'village_posts/paired')));
  const remove = writeBatch(alice);
  remove.delete(doc(alice,'village_posts/paired'));
  remove.delete(doc(alice,'village_post_owners/paired'));
  await assertSucceeds(remove.commit());
});

test('another member cannot claim a post whose owner receipt is missing', async () => {
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(),'village_posts/existing'),villagePost('@alice','alice'));
  });
  const bob = env.authenticatedContext('bob').firestore();
  await assertFails(setDoc(doc(bob,'village_post_owners/existing'),{uid:'bob',createdAt:serverTimestamp()}));
});

test('a mismatched existing receipt cannot authorize edits or deletion', async () => {
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(),'village_posts/mismatch'),villagePost('@alice','alice'));
    await setDoc(doc(ctx.firestore(),'village_post_owners/mismatch'),{uid:'bob',createdAt:Timestamp.now()});
  });
  const bob = env.authenticatedContext('bob').firestore();
  const {updateDoc, deleteDoc} = require('firebase/firestore');
  await assertFails(updateDoc(doc(bob,'village_posts/mismatch'),{question:'A changed synthetic discussion'}));
  await assertFails(deleteDoc(doc(bob,'village_posts/mismatch')));
});

test('anonymous posting works for the assigned identity and retains legacy author access', async () => {
  const legacy='Neighbor-0123456789abcdef0123456789abcdef';
  await env.withSecurityRulesDisabled(async ctx => {
    const db=ctx.firestore();
    await setDoc(doc(db,'anonymous_identities/alice'),{name:legacy,displayName:'KindOak21'});
    await setDoc(doc(db,'anonymous_identities/bob'),{name:'CalmSky32'});
    await setDoc(doc(db,'village_posts/legacy'),villagePost(legacy));
    await setDoc(doc(db,'village_post_owners/legacy'),{uid:'alice',createdAt:Timestamp.now()});
    await setDoc(doc(db,'village_posts/wrong'),villagePost('KindOak21'));
    await setDoc(doc(db,'village_post_owners/wrong'),{uid:'bob',createdAt:Timestamp.now()});
  });
  const alice=env.authenticatedContext('alice').firestore();
  const bob=env.authenticatedContext('bob').firestore();
  const {updateDoc, deleteDoc}=require('firebase/firestore');
  await assertSucceeds(newPostBatch(alice,'anonymous','alice',villagePost('KindOak21')).commit());
  await assertFails(newPostBatch(bob,'impersonation','bob',villagePost('KindOak21')).commit());
  await assertSucceeds(updateDoc(doc(alice,'village_posts/legacy'),{question:'A revised legacy discussion'}));
  await assertFails(deleteDoc(doc(bob,'village_posts/wrong')));
});
