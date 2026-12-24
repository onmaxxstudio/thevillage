'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {archiveDailyQuestionPage,isDailyPath,archiveDailyAuthor}=require('./archive-daily-questions');
const A='a',B='b',root='village_daily_questions/2026-12-24/responses/';
function fake(extra={}) {
  const data=new Map(Object.entries({
    'account_deletion_locks/a':{operationId:'op'},
    'account_deletion_requests/a':{status:'processing',phaseCursor:0,activeAttempt:'attempt'},
    [root+'a']:{authorUid:A,body:'A response',supportCount:2},
    [root+'b']:{authorUid:B,body:'B response',supportCount:0},
    [root+'a/replies/b']:{authorUid:B,body:'B reply'},
    [root+'b/replies/a']:{authorUid:A,body:'A reply'},
    ...extra
  }));
  const ref=path=>({path});
  const db={
    collection:name=>({doc:id=>ref(name+'/'+id)}),
    collectionGroup:group=>({where:(field,op,value)=>({limit:n=>({get:async()=>({docs:[...data].filter(([p,d])=>p.split('/').at(-2)===group&&d[field]===value).slice(0,n).map(([p])=>({ref:ref(p)}))})})})}),
    runTransaction:async fn=>fn({get:async r=>({exists:data.has(r.path),get:k=>data.get(r.path)?.[k],data:()=>data.get(r.path)}),set:(r,v)=>data.set(r.path,v)})
  };
  return {db,data};
}
const args=db=>({db,uid:A,operationId:'op',attemptId:'attempt',assertClaim:async()=>{}});
test('archives own response and nested reply, preserves text and peer records',async()=>{
  const {db,data}=fake();const result=await archiveDailyQuestionPage(args(db));
  assert.deepEqual(result,{changed:2,scanned:2,done:false});
  assert.deepEqual(data.get(root+'a'),{body:'A response',supportCount:2,deletedAuthor:true});
  assert.deepEqual(data.get(root+'b/replies/a'),{body:'A reply',deletedAuthor:true});
  assert.equal(data.get(root+'a/replies/b').authorUid,B);
  assert.equal(data.get(root+'b').authorUid,B);
  assert.deepEqual(await archiveDailyQuestionPage(args(db)),{changed:0,scanned:0,done:true});
});
test('rejects unrelated collection-group paths without altering them',async()=>{
  const {db,data}=fake({'other/id/responses/own':{authorUid:A}});
  await assert.rejects(archiveDailyQuestionPage(args(db)),/Unexpected/);
  assert.equal(data.get('other/id/responses/own').authorUid,A);
});
test('rejects lost claim and protected billing/admin',async()=>{
  for(const extra of [{'village_plus_memberships/a':{}},{'app_admins/a':{}},{'account_deletion_requests/a':{status:'processing',phaseCursor:0,activeAttempt:'other'}}]){
    const {db,data}=fake(extra);
    await assert.rejects(archiveDailyQuestionPage(args(db)),/eligibility/);
    assert.equal(data.get(root+'a').authorUid,A);
  }
});
test('strict paths and explicit uid',()=>{
  assert.equal(isDailyPath(root+'a/replies/b','replies'),true);
  assert.equal(isDailyPath('other/id/responses/a','responses'),false);
  assert.equal(archiveDailyAuthor({authorUid:B,body:'private'},A),null);
});
