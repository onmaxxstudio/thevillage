'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {cleanupArchivedPostReceipts,verifyKnownSharedCleanup}=require('./shared-cleanup-verification');
const {ATTRIBUTION_COLLECTION,attributionId}=require('./moderation-attribution');
const {IDENTITY_COLLECTION}=require('./moderation-identity');
const receipt='village_post_owners/post',attribution=ATTRIBUTION_COLLECTION+'/'+attributionId('post');
function fixture(phase,extra={}){
 const records=new Map(Object.entries({
 [receipt]:{uid:'a'},'village_post_owners/peer':{uid:'b'},
 'village_posts/post':{author:'Deleted Member',question:'keep'},
 'village_posts/peer':{authorUid:'b',question:'peer'},
 [attribution]:{uid:'a',operationId:'op',postId:'post',replyId:null,kind:'village_post'},
 [IDENTITY_COLLECTION+'/a']:{uid:'a',operationId:'op',status:'deletion_in_progress'},
 'account_deletion_locks/a':{operationId:'op'},'account_deletion_requests/a':{status:'processing',phaseCursor:phase,activeAttempt:'attempt'},...extra}));
 const ref=path=>({path});const snap=r=>({ref:r,id:r.path.split('/').at(-1),exists:records.has(r.path),get:k=>records.get(r.path)?.[k],data:()=>records.get(r.path)});
 const query=(name,group,field,op,value)=>({limit:n=>({get:async()=>({docs:[...records].filter(([p,d])=>(group?p.split('/').at(-2)===name:p.split('/').length===2&&p.startsWith(name+'/'))&&(!field||(op==='array-contains'?d[field]?.includes(value):d[field]===value))).slice(0,n).map(([p])=>snap(ref(p)))})})});
 const db={collection:name=>({doc:id=>ref(name+'/'+id),where:(f,o,v)=>query(name,false,f,o,v),...query(name,false)}),collectionGroup:name=>({where:(f,o,v)=>query(name,true,f,o,v)}),runTransaction:async fn=>fn({get:async r=>snap(r),delete:r=>records.delete(r.path)})};
 return {db,records};
}
const args=db=>({db,uid:'a',operationId:'op',attemptId:'attempt',assertClaim:async()=>{}});
test('remove only old receipt once exact restricted attribution and redaction are verified',async()=>{
 const {db,records}=fixture(1);
 assert.deepEqual(await cleanupArchivedPostReceipts(args(db)),{removed:1});
 assert.equal(records.has(receipt),false);assert.equal(records.has(attribution),true);assert.equal(records.get('village_posts/post').question,'keep');assert.equal(records.has('village_post_owners/peer'),true);
 assert.deepEqual(await cleanupArchivedPostReceipts(args(db)),{removed:0});
});
test('do not remove unverified ownership or change protected data',async()=>{
 for(const extra of [{[attribution]:{uid:'b'}},{'village_posts/post':{author:'old',authorUid:'a'}},{'village_plus_memberships/a':{}}]){
 const {db,records}=fixture(1,extra);await assert.rejects(cleanupArchivedPostReceipts(args(db)),/review|eligibility/);assert.equal(records.has(receipt),true);}
});
test('verification fails for residual daily author, named post, stale chat, or external receipt',async()=>{
 for(const extra of [
 {'village_daily_questions/2026-12-25/responses/r':{authorUid:'a'}},
 {'village_posts/peer':{authorUid:'b',replies:[{authorUid:'a'}]}},
 {'conversations/c':{members:['a','b']}},
 {'notifications/b/items/n':{recipientUid:'b',actorUid:'a'}},
 {'circles/b/members/a':{uid:'a',username:'old'}}
 ]){
 const {db,records}=fixture(4,extra);records.delete(receipt);await assert.rejects(verifyKnownSharedCleanup(args(db)),/remains/);
 }
});
test('verified cleanup retains neutral conversation and peer membership',async()=>{
 const {db,records}=fixture(4,{'circles/b/members/a':{deleted:true,status:'Account deleted',photoUrl:'',usernameLower:'deletedmember',username:'DeletedMember',uid:'a'},'conversations/c':{members:['a','b'],deletedMemberUids:['a']}});
 await assert.rejects(verifyKnownSharedCleanup(args(db)),/receipt remains/);
 records.delete(receipt);await verifyKnownSharedCleanup(args(db));assert.equal(records.has('village_posts/peer'),true);
});

