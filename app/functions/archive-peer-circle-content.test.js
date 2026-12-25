'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {archiveCircleAuthor,archivePeerCircleContent,verifyPeerCircleContent}=require('./archive-peer-circle-content');
const activity={authorUid:'a',authorName:'old',kind:'group',text:'keep message',groupId:'main',createdAt:new Date()};
const comment={authorUid:'a',authorName:'old',text:'keep comment',createdAt:new Date()};
const a='circles/b/activity/one', b='circles/b/activity/two', c='circles/b/post_interactions/post/comments/one', d='circles/b/post_interactions/post/comments/two', own='circles/a/activity/one';
function fixture(extra={}){
 const data=new Map(Object.entries({[a]:activity,[b]:{...activity,authorUid:'b'},[c]:comment,[d]:{...comment,authorUid:'b'},[own]:activity,
 'account_deletion_locks/a':{operationId:'op'},'account_deletion_requests/a':{status:'processing',phaseCursor:0,activeAttempt:'attempt'},...extra}));
 const ref=path=>({path});
 const db={collection:name=>({doc:id=>ref(name+'/'+id)}),collectionGroup:group=>({limit:n=>({get:async()=>({docs:[...data].filter(([p])=>p.split('/').at(-2)===group).slice(0,n).map(([p,d])=>({ref:ref(p),data:()=>d}))})})}),
 runTransaction:async fn=>fn({get:async r=>({exists:data.has(r.path),get:k=>data.get(r.path)?.[k],data:()=>data.get(r.path)}),set:(r,v)=>data.set(r.path,v)})};
 return {db,data};
}
const args=db=>({db,uid:'a',operationId:'op',attemptId:'attempt',assertClaim:async()=>{}});
test('redacts peer activity and comments without deleting text or affecting peers',async()=>{
 const {db,data}=fixture();
 assert.deepEqual(await archivePeerCircleContent(args(db)),{changed:2});
 for(const k of [a,c]){assert.equal(data.get(k).authorUid,undefined);assert.equal(data.get(k).authorName,'Deleted Member');assert.equal(data.get(k).deletedAuthor,true);}
 assert.equal(data.get(a).text,activity.text);assert.equal(data.get(a).groupId,'main');
 assert.equal(data.get(c).text,comment.text);assert.equal(data.get(b).authorUid,'b');assert.equal(data.get(d).authorUid,'b');assert.equal(data.get(own).authorUid,'a');
 assert.deepEqual(await archivePeerCircleContent(args(db)),{changed:0});
});
test('unknown or malformed owned data stops before writing',async()=>{
 for(const extra of [{'other/b/comments/one':comment},{[c]:{...comment,unexpected:true}}]){
 const {db,data}=fixture(extra);
 await assert.rejects(archivePeerCircleContent(args(db)),/review/);assert.equal(data.get(a).authorUid,'a');
 }
});
test('billing and lost claim prevent redaction',async()=>{
 for(const extra of [{'village_plus_memberships/a':{}},{'account_deletion_requests/a':{status:'processing',phaseCursor:1,activeAttempt:'attempt'}}]){
 const {db,data}=fixture(extra);await assert.rejects(archivePeerCircleContent(args(db)),/eligibility/);assert.equal(data.get(a).authorUid,'a');
 }
});
test('verification refuses remaining peer identity',async()=>{
 const {db,data}=fixture({'account_deletion_requests/a':{status:'processing',phaseCursor:4,activeAttempt:'attempt'}});
 await assert.rejects(verifyPeerCircleContent(args(db)),/remains/);
 data.set(a,archiveCircleAuthor(a,'activity','a',activity));data.set(c,archiveCircleAuthor(c,'comments','a',comment));
 await verifyPeerCircleContent(args(db));
});
