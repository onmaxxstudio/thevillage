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

test('two separate members cannot read or overwrite private budget, journal, planner or premium records', async () => {
  const paths = [
    'private_journals/alice/entries/sample',
    'private_journals/alice/budget/current',
    'weekly_plans/alice/weeks/sample',
    'users/alice/monthlyChallenges/2027-01/days/01',
    'users/alice/monthlyFocus/2027-01',
  ];
  await env.withSecurityRulesDisabled(async ctx => {
    for (const path of paths) await setDoc(doc(ctx.firestore(), path), {sample:'private'});
  });
  const alice = env.authenticatedContext('alice',{villagePlus:true}).firestore();
  const bob = env.authenticatedContext('bob',{villagePlus:true}).firestore();
  const guest = env.unauthenticatedContext().firestore();
  for (const path of paths) {
    await assertSucceeds(getDoc(doc(alice,path)));
    await assertFails(getDoc(doc(bob,path)));
    await assertFails(getDoc(doc(guest,path)));
    await assertFails(setDoc(doc(bob,path),{sample:'overwrite'}));
  }
});

test('January challenge only allows eligible member writes after release', async () => {
  const alice = env.authenticatedContext('alice',{villagePlus:true}).firestore();
  const free = env.authenticatedContext('free').firestore();
  const entry = {journal:'test',completed:true,updatedAt:serverTimestamp()};
  const path = 'users/alice/monthlyChallenges/2027-01/days/01';
  if (Date.now() >= Date.UTC(2027,0,1)) await assertSucceeds(setDoc(doc(alice,path),entry));
  else await assertFails(setDoc(doc(alice,path),entry));
  await assertFails(setDoc(doc(free,'users/free/monthlyChallenges/2027-01/days/01'),entry));
  await assertFails(setDoc(doc(alice,'users/alice/monthlyChallenges/2027-01/days/21'),entry));
});

test('deletion locks block account access and incoming writes but preserve peer chat reads', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  const bob = env.authenticatedContext('bob').firestore();
  const lock = 'account_deletion_locks/alice';
  const path = 'check_ins/alice/items/2026-12-18';
  const chat = 'conversations/test';
  const msg = chat + '/messages/old';
  await assertSucceeds(setDoc(doc(alice,path),checkIn()));
  await assertFails(setDoc(doc(alice,lock),{operationId:'forged'}));
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    await setDoc(doc(db,lock),{operationId:'test'});
    await setDoc(doc(db,chat),{members:['alice','bob'],updatedAt:Timestamp.now()});
    await setDoc(doc(db,msg),{senderUid:'alice',recipientUid:'bob',text:'synthetic',createdAt:Timestamp.now(),readAt:null});
  });
  await assertFails(getDoc(doc(alice,path)));
  await assertFails(setDoc(doc(alice,path),checkIn()));
  await assertFails(getDoc(doc(alice,lock)));
  await assertFails(setDoc(doc(alice,lock),{operationId:'replaced'}));
  await assertSucceeds(setDoc(doc(bob,'check_ins/bob/items/2026-12-18'),checkIn()));
  await assertSucceeds(getDoc(doc(bob,msg)));
  await assertFails(setDoc(doc(bob,chat+'/messages/new'),{senderUid:'bob',recipientUid:'alice',text:'synthetic',createdAt:serverTimestamp(),readAt:null}));
  await assertFails(setDoc(doc(bob,'circle_requests/alice/incoming/bob'),{senderUid:'bob',recipientUid:'alice',username:'bob',photoUrl:'',createdAt:serverTimestamp()}));
});

test('archived community chat remains readable for its peer and cannot accept new messages or forged markers', async () => {
  const alice = env.authenticatedContext('alice').firestore();
  const bob = env.authenticatedContext('bob').firestore();
  const chat = 'private_conversations/archive';
  const message = chat + '/messages/old';
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    await setDoc(doc(db,'account_deletion_locks/alice'),{operationId:'test'});
    await setDoc(doc(db,chat),{participantUids:['alice','bob'],deletedParticipantUids:['alice'],unreadFor:['bob']});
    await setDoc(doc(db,message),{senderUid:'alice',text:'synthetic',createdAt:Timestamp.now()});
  });
  await assertSucceeds(getDoc(doc(bob,chat)));
  await assertSucceeds(getDoc(doc(bob,message)));
  await assertFails(getDoc(doc(alice,message)));
  await assertFails(setDoc(doc(bob,chat+'/messages/new'),{senderUid:'bob',text:'test',createdAt:serverTimestamp()}));
  await assertFails(setDoc(doc(bob,chat),{deletedParticipantUids:[]},{merge:true}));
  await assertSucceeds(setDoc(doc(bob,chat),{unreadFor:[]},{merge:true}));
});
