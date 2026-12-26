'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {cleanupExternalReferences,classify}=require('./cleanup-external-refs');
const records={
  'circle_requests/b/incoming/a':{senderUid:'a',recipientUid:'b'},
  'circle_requests/a/incoming/b':{senderUid:'b',recipientUid:'a'},
  'notifications/b/items/notice':{actorUid:'a',recipientUid:'b'},
  'notifications/b/items/other':{actorUid:'b',recipientUid:'b'},
  'community_members/women/members/a':{uid:'a'},
  'community_members/women/members/b':{uid:'b'},
  'resource_votes/resource/members/a':{uid:'a'},
  'circles/b/members/a':{uid:'a',deleted:true},
  'village_daily_questions/2026-12-24/responses/p/helpful/a':{uid:'a'},
  'private_conversations/chat/messages/m':{senderUid:'a',text:'keep'},
};
function fixture(extra={}){
  const data=new Map(Object.entries({...records,
    'account_deletion_locks/a':{operationId:'op'},
    'account_deletion_requests/a':{status:'processing',phaseCursor:1,activeAttempt:'attempt'},
    ...extra}));
  const ref=path=>({path});
  const db={
    collection:name=>({doc:id=>ref(name+'/'+id)}),
    collectionGroup:group=>({where:(field,op,uid)=>({limit:n=>({get:async()=>({docs:[...data].filter(([p,d])=>p.split('/').at(-2)===group&&d[field]===uid).slice(0,n).map(([p,d])=>({ref:ref(p),data:()=>d}))})})})}),
    runTransaction:async fn=>fn({get:async r=>({exists:data.has(r.path),get:k=>data.get(r.path)?.[k],data:()=>data.get(r.path)}),delete:r=>data.delete(r.path)})
  };
  return {db,data};
}
const args=db=>({db,uid:'a',operationId:'op',attemptId:'attempt',assertClaim:async()=>{}});
test('removes only account-owned external metadata, retains peer history',async()=>{
  const {db,data}=fixture();
  assert.deepEqual(await cleanupExternalReferences(args(db)),{removed:5});
  for(const p of ['circle_requests/b/incoming/a','notifications/b/items/notice','community_members/women/members/a','resource_votes/resource/members/a','village_daily_questions/2026-12-24/responses/p/helpful/a'])assert.equal(data.has(p),false);
  for(const p of ['circle_requests/a/incoming/b','notifications/b/items/other','community_members/women/members/b','circles/b/members/a','private_conversations/chat/messages/m'])assert.equal(data.has(p),true);
  assert.deepEqual(await cleanupExternalReferences(args(db)),{removed:0});
});
test('unknown or contradictory references stop before changes',async()=>{
  for(const extra of [{'other/x/members/a':{uid:'a'}},{'notifications/b/items/notice':{actorUid:'a',recipientUid:'c'}}]){
    const {db,data}=fixture(extra);
    await assert.rejects(cleanupExternalReferences(args(db)),/schema/);
    assert.equal(data.has('circle_requests/b/incoming/a'),true);
  }
});
test('changed lock or billing blocks mutation',async()=>{
  for(const extra of [{'village_plus_memberships/a':{}},{'account_deletion_requests/a':{status:'processing',phaseCursor:0,activeAttempt:'attempt'}},{'app_admins/a':{}}]){
    const {db,data}=fixture(extra);
    await assert.rejects(cleanupExternalReferences(args(db)),/eligibility/);
    assert.equal(data.has('circle_requests/b/incoming/a'),true);
  }
});
test('path and payload must agree',()=>{
  assert.equal(classify('community_members/women/members/b','members','a',{uid:'a'}),'conflict');
  assert.equal(classify('circle_requests/b/incoming/a','incoming','a',{senderUid:'a',recipientUid:'c'}),'conflict');
});
