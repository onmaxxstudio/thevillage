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
  const now = Date.now();
  const released = now >= Date.UTC(2027,0,1);
  const freePath = 'users/free/monthlyChallenges/2027-01/days/01';
  if (released) await assertSucceeds(setDoc(doc(alice,path),entry));
  else await assertFails(setDoc(doc(alice,path),entry));

  // The scheduled Founding Village promotion grants registered free members
  // access after release through March 31 (Eastern time). Outside that window
  // the paid entitlement is still required.
  if (released && now < Date.UTC(2027,3,1,4)) {
    await assertSucceeds(setDoc(doc(free,freePath),entry));
  } else {
    await assertFails(setDoc(doc(free,freePath),entry));
  }

  // Verify the normal post-promotion lock independently of today's date.
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(), 'app_config/founding_village'), {
      endsAt: Timestamp.fromMillis(0),
    });
  });
  await assertFails(setDoc(doc(free,freePath),entry));
  if (released) await assertSucceeds(setDoc(doc(alice,path),entry));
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


// Safety records remain server-only, even for ordinary app moderators.
test('moderation identities, attribution, IP events, access audit and holds are never client-readable or writable', async () => {
  const paths = [
    'deleted_member_moderation_identities/alice',
    'deleted_member_content_attributions/record',
    'community_source_ip_events/record',
    'moderation_identity_access_events/record',
    'moderation_retention_holds/record',
    'account_deletion_locks/alice',
  ];
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    await setDoc(doc(db,'admins/moderator'),{active:true});
    for(const path of paths) await setDoc(doc(db,path),{synthetic:true});
  });
  const {collection,getDocs,deleteDoc}=require('firebase/firestore');
  for(const ctx of [
    env.authenticatedContext('alice'),env.authenticatedContext('bob'),
    env.authenticatedContext('moderator'),env.unauthenticatedContext()
  ]){
    const db=ctx.firestore();
    for(const path of paths){
      await assertFails(getDoc(doc(db,path)));
      await assertFails(getDocs(collection(db,path.split('/')[0])));
      await assertFails(setDoc(doc(db,path),{synthetic:false}));
      await assertFails(deleteDoc(doc(db,path)));
    }
  }
});

test('archived legacy Circle chat preserves peer reads and refuses new messages or forged deletion markers', async () => {
  const alice=env.authenticatedContext('alice').firestore();
  const bob=env.authenticatedContext('bob').firestore();
  const outsider=env.authenticatedContext('charlie').firestore();
  const path='conversations/archived';
  const message=path+'/messages/old';
  await env.withSecurityRulesDisabled(async ctx=>{
    const db=ctx.firestore();
    await setDoc(doc(db,'account_deletion_locks/alice'),{operationId:'test'});
    await setDoc(doc(db,path),{members:['alice','bob'],deletedMemberUids:['alice'],updatedAt:Timestamp.now()});
    await setDoc(doc(db,message),{senderUid:'alice',recipientUid:'bob',text:'synthetic',createdAt:Timestamp.now(),readAt:null});
  });
  await assertSucceeds(getDoc(doc(bob,path)));
  await assertSucceeds(getDoc(doc(bob,message)));
  await assertFails(getDoc(doc(outsider,message)));
  await assertFails(getDoc(doc(alice,message)));
  await assertFails(setDoc(doc(bob,path),{deletedMemberUids:[]},{merge:true}));
  await assertFails(setDoc(doc(bob,path+'/messages/new'),{senderUid:'bob',recipientUid:'alice',text:'synthetic',createdAt:serverTimestamp(),readAt:null}));
  await assertSucceeds(setDoc(doc(bob,message),{readAt:serverTimestamp()},{merge:true}));
});

test('only active admins can review reports; review metadata and evidence are protected', async () => {
  const { updateDoc, deleteDoc, collection, getDocs } = require('firebase/firestore');
  const alice = env.authenticatedContext('alice').firestore();
  const moderator = env.authenticatedContext('moderator').firestore();
  const inactive = env.authenticatedContext('inactive').firestore();
  const guest = env.unauthenticatedContext().firestore();
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(), 'admins/moderator'), { active: true });
    await setDoc(doc(ctx.firestore(), 'admins/inactive'), { active: false });
  });
  const report = { reporterUid: 'alice', reportedUid: 'bob', targetType: 'post',
    targetId: 'post1', reason: 'Spam or scam', details: 'Test report',
    status: 'open', createdAt: serverTimestamp() };
  await assertSucceeds(setDoc(doc(alice, 'reports/test'), report));
  const review = { status: 'resolved', reviewedBy: 'moderator', reviewedAt: serverTimestamp() };
  for (const db of [alice, inactive, guest]) {
    await assertFails(getDoc(doc(db, 'reports/test')));
    await assertFails(getDocs(collection(db, 'reports')));
    await assertFails(updateDoc(doc(db, 'reports/test'), review));
  }
  const ref = doc(moderator, 'reports/test');
  await assertSucceeds(getDocs(collection(moderator, 'reports')));
  await assertFails(updateDoc(ref, { ...review, details: 'Changed evidence' }));
  await assertFails(updateDoc(ref, { ...review, reviewedBy: 'alice' }));
  await assertFails(updateDoc(ref, { ...review, reviewedAt: Timestamp.fromMillis(1) }));
  await assertFails(updateDoc(ref, { ...review, status: 'invalid' }));
  await assertSucceeds(updateDoc(ref, review));
  await assertFails(updateDoc(ref, { ...review, status: 'dismissed' }));
  await assertFails(deleteDoc(ref));
});

test('active moderators can remove content but not rewrite replies or read owner receipts', async () => {
  const { updateDoc, deleteDoc, writeBatch } = require('firebase/firestore');
  const replies = [
    { id: '1', text: 'Original', author: '@alice', createdAt: Timestamp.now() },
    { id: '2', text: 'Reported', author: '@bob', createdAt: Timestamp.now() },
    { id: '3', text: 'Keep', author: '@bob', createdAt: Timestamp.now() },
  ];
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'admins/moderator'), { active: true });
    await setDoc(doc(db, 'admins/inactive'), { active: false });
    await setDoc(doc(db, 'village_posts/post1'), { question: 'Test question', authorUid: 'alice', replies });
    await setDoc(doc(db, 'village_post_owners/post1'), { uid: 'alice', createdAt: Timestamp.now() });
  });
  const moderator = env.authenticatedContext('moderator').firestore();
  const bob = env.authenticatedContext('bob').firestore();
  const inactive = env.authenticatedContext('inactive').firestore();
  const removal = { replies: [replies[0], replies[2]], replyMutationIndex: 1 };
  for (const db of [bob, inactive]) {
    await assertFails(updateDoc(doc(db, 'village_posts/post1'), removal));
    await assertFails(deleteDoc(doc(db, 'village_posts/post1')));
  }
  const post = doc(moderator, 'village_posts/post1');
  const receipt = doc(moderator, 'village_post_owners/post1');
  await assertFails(getDoc(receipt));
  await assertFails(deleteDoc(receipt));
  await assertFails(updateDoc(post, { ...removal, question: 'Rewritten' }));
  await assertFails(updateDoc(post, { ...removal, replies: [replies[2], replies[0]] }));
  await assertFails(updateDoc(post, { ...removal, replies: [replies[0]] }));
  await assertSucceeds(updateDoc(post, removal));
  const batch = writeBatch(moderator);
  batch.delete(post);
  batch.delete(receipt);
  await assertSucceeds(batch.commit());
});

test('community membership is shared across devices and protected from other users', async () => {
  const { deleteDoc } = require('firebase/firestore');
  const phone = env.authenticatedContext('alice').firestore();
  const desktop = env.authenticatedContext('alice').firestore();
  const other = env.authenticatedContext('bob').firestore();
  const path = 'community_members/women/members/alice';
  await assertSucceeds(setDoc(doc(phone, path), { uid: 'alice', joinedAt: serverTimestamp() }));
  const fromDesktop = await assertSucceeds(getDoc(doc(desktop, path)));
  if (!fromDesktop.exists()) throw new Error('Membership missing on second device');
  await assertFails(deleteDoc(doc(other, path)));
  await assertFails(setDoc(doc(other, path), { uid: 'alice', joinedAt: serverTimestamp() }));
  await assertSucceeds(deleteDoc(doc(desktop, path)));
  const fromPhone = await assertSucceeds(getDoc(doc(phone, path)));
  if (fromPhone.exists()) throw new Error('Leave was not synchronized');
});

test('only active administrators can edit descriptive fields of adopted communities', async () => {
  const adopted = {name:'QA Community',description:'QA original description',
    purpose:'QA original community purpose',status:'active',createdAt:Timestamp.now(),
    managedBy:'village_admin',managementTransferredAt:Timestamp.now()};
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    await setDoc(doc(db,'admins/moderator'),{active:true});
    await setDoc(doc(db,'admins/inactive'),{active:false});
    await setDoc(doc(db,'member_communities/adopted-community'),adopted);
    await setDoc(doc(db,'member_communities/member-community'),{
      name:adopted.name,description:adopted.description,purpose:adopted.purpose,
      status:'active',createdAt:Timestamp.now(),creatorUid:'alice',slot:0});
  });
  const admin=env.authenticatedContext('moderator').firestore();
  const member=env.authenticatedContext('alice').firestore();
  const inactive=env.authenticatedContext('inactive').firestore();
  const path='member_communities/adopted-community';
  await assertSucceeds(getDoc(doc(member,path)));
  await assertFails(setDoc(doc(member,path),{name:'New name'},{merge:true}));
  await assertFails(setDoc(doc(inactive,path),{name:'New name'},{merge:true}));
  await assertSucceeds(setDoc(doc(admin,path),{name:'New name'},{merge:true}));
  await assertFails(setDoc(doc(admin,path),{creatorUid:'moderator'},{merge:true}));
  await assertFails(setDoc(doc(admin,path),{status:'closed'},{merge:true}));
  await assertFails(setDoc(doc(admin,'member_communities/member-community'),{name:'New name'},{merge:true}));
  await assertFails(setDoc(doc(member,'member_communities/member-community'),{managedBy:'village_admin'},{merge:true}));
});



test('Life Together private host, location and RSVP records cannot be read or created directly, even by admins', async () => {
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(), 'admins/admin'), {active: true});
    await setDoc(doc(ctx.firestore(), 'life_experiences/event1'), {
      hostUid: 'alice', attendees: ['bob'], location: 'https://example.com/private',
      status: 'published',
    });
  });
  for (const uid of ['alice', 'bob', 'admin']) {
    const db = env.authenticatedContext(uid).firestore();
    await assertFails(getDoc(doc(db, 'life_experiences/event1')));
    await assertFails(setDoc(doc(db, 'life_experiences/event2'), {status: 'published'}));
    await assertFails(setDoc(doc(db, 'life_experience_host_limits/'+uid), {ids: []}));
  }
});

test('regular members can read published Village Questions by ID; future and draft questions stay private', async () => {
  const { collection, query, where, orderBy, limit, getDocs } = require('firebase/firestore');
  const now = Date.now();
  const past = Timestamp.fromMillis(now - 3600000);
  const future = Timestamp.fromMillis(now + 3600000);
  const base = 'village_daily_questions/';
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    await setDoc(doc(db, base + 'previous'), {status:'published', publishAt:past, question:'Previous'});
    await setDoc(doc(db, base + 'future'), {status:'published', publishAt:future, question:'Future'});
    await setDoc(doc(db, base + 'draft'), {status:'draft', publishAt:past, question:'Draft'});
    // Verify the server's bounded query against real emulator records.
    const result = await getDocs(query(collection(db, 'village_daily_questions'),
      where('status', '==', 'published'), where('publishAt', '<=', Timestamp.fromMillis(now)),
      orderBy('publishAt', 'desc'), limit(61)));
    require('node:assert/strict').deepEqual(result.docs.map(d => d.id), ['previous']);
  });
  const db = env.authenticatedContext('ordinary-member').firestore();
  const result = await assertSucceeds(getDoc(doc(db, base + 'previous')));
  require('node:assert/strict').equal(result.data().question, 'Previous');
  // The client no longer depends on collection queries: the callable discovers
  // published IDs. Retain an explicit denial test for an unbounded direct list.
  await assertFails(getDocs(collection(db, 'village_daily_questions')));
  await assertFails(getDocs(query(collection(db, 'village_daily_questions'),
    where('status', '==', 'published'), where('publishAt', '<=', future),
    orderBy('publishAt', 'desc'), limit(61))));
  await assertFails(getDoc(doc(db, base + 'future')));
  await assertFails(getDoc(doc(db, base + 'draft')));
  const guest = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(guest, base + 'previous')));
  await env.withSecurityRulesDisabled(async ctx => {
    await setDoc(doc(ctx.firestore(), 'account_deletion_locks/locked-question-reader'), {operationId:'test'});
  });
  const locked = env.authenticatedContext('locked-question-reader').firestore();
  await assertFails(getDoc(doc(locked, base + 'previous')));
});


test('Life Together write-only editing preserves RSVP and role boundaries', async () => {
  const { updateDoc, deleteDoc, getDocs, collection } = require('firebase/firestore');
  const start = Timestamp.fromMillis(Date.now() + 86400000);
  const event = {hostUid:'alice', hostName:'@alice', official:false,
    createdAt:Timestamp.now(), updatedAt:Timestamp.now(),
    status:'published', reviewNote:'', scope:'village', communityId:'',
    attendees:['bob','carol','dave'], title:'Book club', description:'Read together',
    category:'bookClub', format:'virtual', location:'https://example.com/private',
    startsAt:start, duration:60, capacity:4, reminderSentAt:Timestamp.now()};
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    await setDoc(doc(db,'admins/admin'), {active:true});
    await setDoc(doc(db,'admins/inactive'), {active:false});
    await setDoc(doc(db,'life_experiences/event1'), event);
    await setDoc(doc(db,'life_experiences/cancelled'), {...event,status:'cancelled'});
    await setDoc(doc(db,'life_experiences/past'), {...event,startsAt:Timestamp.fromMillis(Date.now()-1000)});
  });
  const verified = uid => env.authenticatedContext(uid,{email_verified:true}).firestore();
  const owner = verified('alice'), admin = verified('admin'), other = verified('bob');
  const unverified = env.authenticatedContext('alice',{email_verified:false}).firestore();
  const ref = db => doc(db,'life_experiences/event1');
  const edit = {title:'Updated title', updatedAt:serverTimestamp(), status:'pending', reviewNote:''};
  for(const db of [other, verified('inactive'), unverified, env.unauthenticatedContext().firestore()]) {
    await assertFails(updateDoc(ref(db), edit));
  }
  for(const db of [owner,admin,other]) {
    await assertFails(getDoc(ref(db)));
    await assertFails(getDocs(collection(db,'life_experiences')));
    await assertFails(deleteDoc(ref(db)));
    await assertFails(setDoc(doc(db,'life_experiences/new'),event));
  }
  for(const patch of [
    {hostUid:'bob'}, {hostName:'Ask the Village'}, {official:true},
    {attendees:['bob']}, {scope:'circle'}, {communityId:'different'}, {capacity:2},
    {capacity:51}, {duration:0}, {duration:1.5}, {category:'other'}, {format:'other'},
    {title:'a'.repeat(81)}, {description:'a'.repeat(1001)},
    {description:'See https://example.com'}, {title:'Contact jane@example.com'},
    {location:'http://example.com'}, {location:'https://user:pass@example.com'},
    {startsAt:'tomorrow'}, {startsAt:Timestamp.fromMillis(Date.now()-1000)},
    {startsAt:Timestamp.fromMillis(Date.now()+181*86400000)},
    {extra:'unexpected'}, {reviewNote:'override'}, {createdAt:serverTimestamp()},
    {reminderSentAt:null}, {status:'published'}, {status:'cancelled'}
  ]) await assertFails(updateDoc(ref(owner), {...edit,...patch}));
  await assertFails(updateDoc(doc(owner,'life_experiences/cancelled'), edit));
  await assertFails(updateDoc(doc(admin,'life_experiences/past'), {...edit,status:'published'}));
  await assertSucceeds(updateDoc(ref(admin), {...edit,status:'published'}));
  await assertSucceeds(updateDoc(ref(owner), edit));
  await assertFails(updateDoc(ref(owner), {...edit,
    startsAt:Timestamp.fromMillis(Date.now()+2*86400000)}));
  await assertSucceeds(updateDoc(ref(admin), {...edit, title:'Moved book club',
    startsAt:Timestamp.fromMillis(Date.now()+2*86400000), reminderSentAt:null}));
  await env.withSecurityRulesDisabled(async ctx => {
    const db = ctx.firestore();
    const stored = (await getDoc(ref(db))).data();
    require('node:assert/strict').deepEqual(stored.attendees,event.attendees);
    require('node:assert/strict').equal(stored.hostUid,'alice');
    await setDoc(doc(db,'account_deletion_locks/alice'), {locked:true});
  });
  await assertFails(updateDoc(ref(admin), edit));
  await assertFails(updateDoc(ref(owner), edit));
});
