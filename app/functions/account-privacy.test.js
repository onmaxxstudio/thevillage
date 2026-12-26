'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {assertRecentAuth, deletePrivateAccount, exportAccountData, requestAccountDeletion, PRIVATE_ROOTS} = require('./account-privacy');

function fixture({billed=false, failRoot=false}={}) {
  const events=[];
  const data = new Map([
    ['private_journals/alice/entries/one',{body:'test journal'}],
    ['private_journals/bob/entries/one',{body:'other member'}],
    ['check_ins/alice/items/one',{healthNotes:'test check-in'}],
    ['weekly_plan_shares/alice-share',{ownerUid:'alice',payload:{notes:'test'}}],
    ['weekly_plan_shares/bob-share',{ownerUid:'bob'}],
    ['usernames/alice',{uid:'alice'}],
    ['village_post_owners/post1',{uid:'alice'}],
    ['village_posts/post1',{authorUid:'alice',question:'test post',replies:[{text:'other member'}]}],
    ...(billed ? [['village_plus_memberships/alice',{stripeCustomerId:'test'}]] : []),
  ]);
  function doc(path) {
    return {path,id:path.split('/').pop(),async get(){return snap(path);},
      async delete(){events.push('delete:'+path);data.delete(path);},
      async listCollections(){
        const names=new Set([...data.keys()].filter(k=>k.startsWith(path+'/')).map(k=>k.slice(path.length+1).split('/')[0]));
        return [...names].map(n=>collection(path+'/'+n));
      }};
  }
  function snap(path){return {exists:data.has(path),id:path.split('/').pop(),ref:doc(path),
    data:()=>data.get(path),get:k=>data.get(path)?.[k]};}
  function collection(path) {
    return {doc:id=>doc(path+'/'+id),
      async listDocuments(){return [...new Set([...data.keys()].filter(k=>k.startsWith(path+'/')).map(k=>k.slice(path.length+1).split('/')[0]))].map(id=>doc(path+'/'+id));},
      where(field,op,value){return {limit(){return this;},async get(){return {docs:[...data.keys()].filter(k=>k.startsWith(path+'/')&&k.split('/').length===2&&data.get(k)?.[field]===value).map(snap)};}};}};
  }
  const db={collection,async recursiveDelete(ref){if(failRoot && ref.path==='check_ins/alice') throw Error('failure');
    events.push('recursive:'+ref.path); for(const key of data.keys()) if(key===ref.path || key.startsWith(ref.path+'/')) data.delete(key);},
    async runTransaction(fn){return fn({get:r=>r.get(),delete:r=>r.delete(),set:(r,value)=>data.set(r.path,value)});}};
  const bucket={async deleteFiles({prefix}){events.push('storage:'+prefix);}};
  const auth={async deleteUser(uid){events.push('auth:'+uid);}};
  return {db,bucket,auth,uid:'alice',data,events};
}
test('requires a recent authenticated identity',()=>{
  assert.equal(assertRecentAuth({uid:'alice',token:{auth_time:900}},1000),true);
  assert.equal(assertRecentAuth({uid:'alice',token:{auth_time:600}},1000),false);
  assert.equal(assertRecentAuth(null,1000),false);
});
test('private export is scoped to the account and removes other members replies',async()=>{
  const f=fixture();const result=await exportAccountData(f);const encoded=JSON.stringify(result);
  assert.match(encoded,/test journal/);assert.match(encoded,/test check-in/);
  assert.match(encoded,/test post/);assert.doesNotMatch(encoded,/other member|bob-share/);
});
test('deletion removes private data and own shares, and deletes auth last',async()=>{
  const f=fixture();await deletePrivateAccount(f);
  assert.ok(f.data.has('private_journals/bob/entries/one'));assert.ok(f.data.has('weekly_plan_shares/bob-share'));
  assert.ok(f.data.has('village_posts/post1'));assert.ok(!f.data.has('private_journals/alice/entries/one'));
  assert.ok(!f.data.has('weekly_plan_shares/alice-share'));assert.ok(!f.data.has('usernames/alice'));
  assert.equal(f.events.at(-1),'auth:alice');
});
test('billing record stops deletion before any writes',async()=>{
  const f=fixture({billed:true});await assert.rejects(deletePrivateAccount(f),/contact support/);
  assert.deepEqual(f.events,[]);
});
test('cleanup failure does not delete authentication',async()=>{
  const f=fixture({failRoot:true});await assert.rejects(deletePrivateAccount(f),/failure/);
  assert.ok(!f.events.includes('auth:alice'));
});

test('deletion requests are account-scoped and idempotent without erasing data', async()=>{
  const f=fixture({billed:true});
  const first=await requestAccountDeletion(f);
  const original=f.data.get('account_deletion_requests/alice');
  assert.deepEqual(first,{requested:true,status:'pending'});
  assert.deepEqual(await requestAccountDeletion(f),first);
  assert.equal(f.data.get('account_deletion_requests/alice'),original);
  assert.equal(f.data.has('account_deletion_requests/bob'),false);
  assert.equal(f.data.has('private_journals/alice/entries/one'),true);
  assert.equal(f.data.has('village_posts/post1'),true);
  assert.equal(f.data.has('village_plus_memberships/alice'),true);
  assert.deepEqual(f.events,[]);
});
test('in-review requests are preserved and closed requests are not reopened',async()=>{
  const f=fixture();
  f.data.set('account_deletion_requests/alice',{status:'in_review'});
  assert.deepEqual(await requestAccountDeletion(f),{requested:true,status:'in_review'});
  f.data.set('account_deletion_requests/alice',{status:'completed'});
  await assert.rejects(requestAccountDeletion(f),/Contact support/);
  assert.equal(f.data.get('account_deletion_requests/alice').status,'completed');
});

test('processing request can be retried without reopening or resetting it',async()=>{
  const f=fixture();
  const original={status:'processing',startedAt:new Date()};
  f.data.set('account_deletion_requests/alice',original);
  assert.deepEqual(await requestAccountDeletion(f),{requested:true,status:'processing'});
  assert.equal(f.data.get('account_deletion_requests/alice'),original);
});
test('experimental cleanup refuses the protected founder independently of admin records',async()=>{
  const f=fixture();
  f.uid=require('./deletion-lock').PROTECTED_FOUNDER_UID;
  await assert.rejects(deletePrivateAccount(f),/contact support/);
  assert.deepEqual(f.events,[]);
});

test('experimental cleanup refuses a legacy administrator before any writes',async()=>{
  const f=fixture();
  f.data.set('app_admins/alice',{});
  await assert.rejects(deletePrivateAccount(f),/contact support/);
  assert.deepEqual(f.events,[]);
});
