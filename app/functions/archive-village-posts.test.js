'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {archiveVillagePostPage}=require('./archive-village-posts');
const {ATTRIBUTION_COLLECTION,attributionId}=require('./moderation-attribution');

function fixture(extra={}){
  const records=new Map(Object.entries({
    'account_deletion_locks/a':{operationId:'op'},
    'deleted_member_moderation_identities/a':{uid:'a',operationId:'op',status:'deletion_in_progress',expiresAt:new Date('2027-12-24')},
    'account_deletion_requests/a':{status:'processing',activeAttempt:'try1',phaseCursor:0},
    'anonymous_identities/a':{name:'KindOak21'},
    'anonymous_names/KindOak21':{legacyName:''},
    'village_posts/one':{author:'KindOak21',question:'Original',replies:[{author:'@b',authorUid:'b',text:'Keep'}]},
    'village_post_owners/one':{uid:'a'},
    'village_posts/two':{author:'@b',authorUid:'b',question:'Other',replies:[{id:'my-reply',author:'KindOak21',text:'My reply'},{author:'@b',authorUid:'b',text:'Peer'}]},
    'village_post_owners/two':{uid:'b'},
    'village_posts/three':{author:'@c',authorUid:'c',question:'Unchanged'},
    ...extra,
  }));
  const writes=[];
  const ref=path=>({path});
  const snap=path=>({ref:ref(path),id:path.split('/').at(-1),exists:records.has(path),
    get:key=>records.get(path)?.[key],data:()=>structuredClone(records.get(path))});
  function query(paths){return {
    orderBy(){return query([...paths].sort());},
    startAfter(id){return query(paths.filter(p=>p.split('/').at(-1)>id));},
    limit(n){return query(paths.slice(0,n));},
    async get(){return {docs:paths.map(snap)};},
  };}
  const db={collection(root){return {doc:id=>ref(root+'/'+id),...query([...records.keys()].filter(p=>p.startsWith(root+'/')&&p.split('/').length===2))};},
    async runTransaction(fn){const staged=[];const result=await fn({get:async r=>snap(r.path),set:(r,value)=>staged.push([r.path,structuredClone(value)]),create:(r,value)=>{assert.equal(records.has(r.path),false);staged.push([r.path,structuredClone(value)]);}});
      for(const [path,value] of staged){records.set(path,value);writes.push(path);}return result;}};
  return {db,records,writes,uid:'a',operationId:'op',attemptId:'try1',assertClaim:async()=>{},documentIdField:'__name__'};
}
test('archives only verified authors and replies across deterministic pages and retains text',async()=>{
  const f=fixture();
  const first=await archiveVillagePostPage({...f,pageSize:2});
  assert.deepEqual(first,{changed:1,scanned:2,nextAfterId:'three',done:false});
  assert.equal(f.records.get('village_posts/one').author,'Deleted Member');
  assert.equal(f.records.get('village_posts/one').question,'Original');
  assert.deepEqual(f.records.get('village_posts/one').replies,[{author:'@b',authorUid:'b',text:'Keep'}]);
  const second=await archiveVillagePostPage({...f,pageSize:2,afterId:first.nextAfterId});
  assert.equal(second.done,true);
  assert.equal(second.changed,1);
  assert.deepEqual(f.records.get('village_posts/two').replies,[{id:'my-reply',author:'Deleted Member',text:'My reply'},{author:'@b',authorUid:'b',text:'Peer'}]);
  const retry=await archiveVillagePostPage({...f,pageSize:3});
  assert.equal(retry.changed,0);
  assert.equal(f.records.get('village_posts/three').author,'@c');
});
test('a stale claim and billing/admin accounts fail before shared edits',async()=>{
  for(const seed of [
    {'account_deletion_requests/a':{status:'processing',phaseCursor:0,activeAttempt:'other'}},
    {'account_deletion_locks/a':{operationId:'other'}},
    {'village_plus_memberships/a':{}},{'admins/a':{}},{'app_admins/a':{}},
  ]){
    const f=fixture(seed);
    await assert.rejects(archiveVillagePostPage(f),/eligibility changed/);
    assert.deepEqual(f.writes,[]);
  }
});
test('a forged owner receipt cannot rename someone else and invalid reservations stop',async()=>{
  const forged=fixture({'village_posts/one':{author:'CalmSky32',question:'Peer'}});
  await assert.rejects(archiveVillagePostPage(forged),/Conflicting/);
  assert.deepEqual(forged.writes,[]);
  const invalid=fixture({'anonymous_names/KindOak21':{legacyName:'wrong'}});
  await assert.rejects(archiveVillagePostPage(invalid),/reservation requires review/);
  assert.deepEqual(invalid.writes,[]);
});
test('a verified legacy identity upgrade recognizes both aliases',async()=>{
  const legacy='Neighbor-0123456789abcdef0123456789abcdef';
  const f=fixture({
    'anonymous_identities/a':{name:legacy,displayName:'KindOak21'},
    'anonymous_names/KindOak21':{legacyName:legacy},
    'village_posts/one':{author:legacy,question:'Legacy',replies:[{id:'legacy-reply',author:'KindOak21',text:'Current'}]},
  });
  await archiveVillagePostPage(f);
  assert.equal(f.records.get('village_posts/one').author,'Deleted Member');
  assert.equal(f.records.get('village_posts/one').replies[0].author,'Deleted Member');
});


test('post and reply attribution is private, durable, and written with redaction',async()=>{
  const f=fixture();
  await archiveVillagePostPage(f);
  const a=f.records.get(ATTRIBUTION_COLLECTION+'/'+attributionId('one'));
  const b=f.records.get(ATTRIBUTION_COLLECTION+'/'+attributionId('two','my-reply'));
  assert.equal(a.uid,'a');assert.equal(a.kind,'village_post');
  assert.equal(b.uid,'a');assert.equal(b.kind,'village_reply');
  assert.equal(a.expiresAt.toISOString(),'2027-12-24T00:00:00.000Z');
  assert.equal(f.records.get('village_posts/one').authorUid,undefined);
  assert.equal(f.records.get('village_posts/two').replies[0].authorUid,undefined);
  assert.equal(JSON.stringify(a).includes('Original'),false);
  const count=f.writes.length;await archiveVillagePostPage(f);assert.equal(f.writes.length,count);
});
test('missing identity or conflicting attribution prevents redaction',async()=>{
  const f=fixture();f.records.delete('deleted_member_moderation_identities/a');
  await assert.rejects(archiveVillagePostPage(f),/captured before redaction/);
  assert.deepEqual(f.writes,[]);
  const conflict=fixture({[ATTRIBUTION_COLLECTION+'/'+attributionId('one')]:{uid:'b'}});
  await assert.rejects(archiveVillagePostPage(conflict),/Conflicting restricted/);
  assert.deepEqual(conflict.writes,[]);
});
test('duplicate or missing authored reply IDs stop before changing that post',async()=>{
  for(const replies of [
    [{author:'KindOak21',text:'Missing ID'}],
    [{id:'dup',author:'KindOak21'},{id:'dup',authorUid:'b'}]
  ]){
    const f=fixture({'village_posts/one':{author:'KindOak21',replies}});
    await assert.rejects(archiveVillagePostPage(f),/unique reply ID/);
    assert.deepEqual(f.writes,[]);
  }
});
