'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {writePublicVillagePost,writePublicVillageReply,IP_COLLECTION}=require('./village-ip-writer');
const now=new Date('2026-12-24T12:00:00Z');
const input={question:'A meaningful question',category:'Family',anonymous:false,needsSupport:false,supportIntent:'Perspective'};
function fixture(extra={}){
  const records=new Map(Object.entries({
    'users/a':{username:'Member1',usernameLower:'member1'},
    'usernames/member1':{uid:'a',username:'Member1'},
    'anonymous_identities/a':{name:'KindOak21'},
    'anonymous_names/KindOak21':{legacyName:''},...extra
  }));
  const db={collection:root=>({doc:id=>root+'/'+id}),async runTransaction(fn){
    const writes=[];const result=await fn({
      get:async ref=>({exists:records.has(ref),get:key=>records.get(ref)?.[key]}),
      create:(ref,value)=>{assert.equal(records.has(ref),false);writes.push([ref,value]);},
      update:(ref,value)=>writes.push([ref,{...records.get(ref),...value}])
    });
    for(const [p,v] of writes)records.set(p,structuredClone(v));
    return result;
  }};
  const args={db,requestAuth:{uid:'a'},observedIp:'203.0.113.42',now};
  return {records,post:overrides=>writePublicVillagePost({...args,input,...overrides}),
    reply:(postId,overrides)=>writePublicVillageReply({...args,input:{postId,text:'A reply',anonymous:false},...overrides}),
    events:()=>[...records.entries()].filter(([p])=>p.startsWith(IP_COLLECTION+'/')).map(([,v])=>v)};
}
test('public post, immutable owner receipt, and private IP record are written together',async()=>{
  const f=fixture();const {postId}=await f.post();
  const post=f.records.get('village_posts/'+postId);
  assert.equal(post.author,'@Member1');assert.equal(post.authorUid,'a');
  assert.equal(post.observedIp,undefined);
  assert.equal(f.records.get('village_post_owners/'+postId).uid,'a');
  assert.equal(f.events()[0].observedIp,'203.0.113.42');
  assert.equal(f.events()[0].contentId,postId);
  assert.equal(f.events()[0].expiresAt.toISOString(),'2027-03-24T12:00:00.000Z');
});
test('anonymous authors are not exposed; replies preserve prior text and privately record source',async()=>{
  const f=fixture();const {postId}=await f.post({input:{...input,anonymous:true}});
  const {replyId}=await f.reply(postId,{input:{postId,text:'A reply',anonymous:true}});
  const post=f.records.get('village_posts/'+postId);
  assert.equal(post.author,'KindOak21');assert.equal(post.authorUid,undefined);
  assert.equal(post.replies[0].authorUid,undefined);assert.equal(post.replies[0].text,'A reply');
  const event=f.events().find(e=>e.kind==='community_comment');
  assert.equal(event.uid,'a');assert.equal(event.contentId,replyId);assert.equal(event.postId,postId);
});
test('unauthenticated, client-supplied IP/identity, and invalid source IP cannot write',async()=>{
  const f=fixture();
  for(const x of [
    {requestAuth:null},{input:{...input,observedIp:'1.1.1.1'}},{input:{...input,authorUid:'b'}},
    {observedIp:'203.0.113.42, 1.1.1.1'},{input:{...input,communityId:'private'}}
  ])await assert.rejects(f.post(x));
  assert.equal(f.events().length,0);
  assert.equal([...f.records.keys()].some(k=>k.startsWith('village_posts/')),false);
});
test('deletion lock, pending request and inconsistent username block writes',async()=>{
  for(const seed of [
    {'account_deletion_locks/a':{}},
    {'account_deletion_requests/a':{status:'pending'}},
    {'usernames/member1':{uid:'b',username:'Member1'}}
  ]){const f=fixture(seed);await assert.rejects(f.post());assert.equal(f.events().length,0);}
});
test('reply refuses scoped community posts and invalid anonymous claims',async()=>{
  const f=fixture({'village_posts/other':{audience:'The Village',communityId:'private',replies:[]}});
  await assert.rejects(f.reply('other'),/Unsupported/);assert.equal(f.events().length,0);
  const bad=fixture({'anonymous_names/KindOak21':{legacyName:'wrong'}});
  await assert.rejects(bad.post({input:{...input,anonymous:true}}),/ownership/);
});
