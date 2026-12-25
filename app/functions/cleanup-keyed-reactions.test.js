'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {cleanupKeyedReactions,verifyKeyedReactions,ownedKeyedRecord}=require('./cleanup-keyed-reactions');
const heart={createdAt:new Date()};
const vote={createdAt:new Date(),option:'QA',aggregateUseConsent:false,consentVersion:null};
const aHeart='circles/b/post_interactions/post/hearts/a';
const bHeart='circles/b/post_interactions/post/hearts/b';
const aVote='village_census_questions/q/votes/a';
const bVote='village_census_questions/q/votes/b';
const other='other/q/votes/a';
const own='circles/a/post_interactions/post/hearts/a';
function fixture(extra={}){
 const data=new Map(Object.entries({
  [aHeart]:heart,[bHeart]:heart,[aVote]:vote,[bVote]:vote,[other]:vote,[own]:heart,
  'account_deletion_locks/a':{operationId:'op'},
  'account_deletion_requests/a':{status:'processing',phaseCursor:1,activeAttempt:'attempt'},...extra
 }));
 const ref=path=>({path});
 const db={
  collection:name=>({doc:id=>ref(name+'/'+id)}),
  collectionGroup:group=>({limit:n=>({get:async()=>({docs:[...data].filter(([p])=>p.split('/').at(-2)===group).slice(0,n).map(([p,d])=>({ref:ref(p),data:()=>d}))})})}),
  runTransaction:async fn=>fn({get:async r=>({exists:data.has(r.path),get:k=>data.get(r.path)?.[k],data:()=>data.get(r.path)}),delete:r=>data.delete(r.path)})
 };
 return {db,data};
}
const args=db=>({db,uid:'a',operationId:'op',attemptId:'attempt',assertClaim:async()=>{}});
test('removes only exact member keyed reactions and census votes; preserves peers, unrelated paths and own root',async()=>{
 const {db,data}=fixture();
 assert.deepEqual(await cleanupKeyedReactions(args(db)),{removed:2});
 for(const key of [aHeart,aVote])assert.equal(data.has(key),false);
 for(const key of [bHeart,bVote,other,own])assert.equal(data.has(key),true);
 assert.deepEqual(await cleanupKeyedReactions(args(db)),{removed:0});
});
test('malformed owned vote stops before any mutations',async()=>{
 const {db,data}=fixture({[aVote]:{...vote,aggregateUseConsent:true}});
 await assert.rejects(cleanupKeyedReactions(args(db)),/schema/);
 assert.equal(data.has(aHeart),true);
});
test('billing or lost claim prevents cleanup',async()=>{
 for(const extra of [{'village_plus_memberships/a':{}},{'account_deletion_requests/a':{status:'processing',phaseCursor:0,activeAttempt:'attempt'}}]){
  const {db,data}=fixture(extra);
  await assert.rejects(cleanupKeyedReactions(args(db)),/eligibility/);
  assert.equal(data.has(aHeart),true);
 }
});
test('phase-four verification fails if a member record remains',async()=>{
 const {db,data}=fixture({'account_deletion_requests/a':{status:'processing',phaseCursor:4,activeAttempt:'attempt'}});
 await assert.rejects(verifyKeyedReactions(args(db)),/remain/);
 data.delete(aHeart);data.delete(aVote);
 await verifyKeyedReactions(args(db));
 assert.equal(data.has(bVote),true);
});
test('scan limit fails closed',async()=>{
 const extra={};
 for(let i=0;i<1001;i++)extra['other/q'+i+'/votes/b']=vote;
 const {db,data}=fixture(extra);
 await assert.rejects(cleanupKeyedReactions(args(db)),/scan limit/);
 assert.equal(data.has(aHeart),true);
});
test('path scope and stable UID key are required',()=>{
 assert.equal(ownedKeyedRecord(other,'votes','a',vote),false);
 assert.equal(ownedKeyedRecord(bVote,'votes','a',vote),false);
});
