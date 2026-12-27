'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {cleanupPrivateStorage,cleanupPrivateData,verifyPrivateCleanup,deleteAuthentication}=require('./private-cleanup-phases');

function fixture(){
  const data=new Map(Object.entries({
    'users/alice':{},'users/alice/private_settings/one':{},
    'private_journals/alice/entries/one':{},'private_journals/bob/entries/one':{},
    'weekly_plan_shares/a':{ownerUid:'alice'},'weekly_plan_shares/b':{ownerUid:'bob'},
    'usernames/alice':{uid:'alice'},'usernames/bob':{uid:'bob'},
    'private_conversations/chat':{participantUids:['alice','bob']},
  }));
  const files=new Set(['private_journals/alice/attachments/one','profile_photos/alice/one','profile_photos/bob/one']);
  const events=[];
  const ref=path=>({path,async get(){return {exists:data.has(path),get:key=>data.get(path)?.[key]}},async listCollections(){
    return [...data.keys()].filter(k=>k.startsWith(path+'/'));
  }});
  const db={
    collection(root){return {doc:uid=>ref(root+'/'+uid),where(field,op,value){
      const docs=[...data.entries()].filter(([k,v])=>k.startsWith(root+'/')&&k.split('/').length===2&&v[field]===value)
        .map(([k])=>({ref:ref(k)}));
      return {get:async()=>({docs}),limit:n=>({get:async()=>({docs:docs.slice(0,n)})})};
    }};},
    async runTransaction(fn){return fn({get:r=>r.get(),delete:r=>data.delete(r.path)});},
    async recursiveDelete(r){events.push(r.path);for(const k of data.keys())if(k===r.path||k.startsWith(r.path+'/'))data.delete(k);},
  };
  const bucket={name:'test-bucket',async deleteFiles({prefix}){for(const k of files)if(k.startsWith(prefix))files.delete(k);},
    async getFiles({prefix}){return [[...files].filter(k=>k.startsWith(prefix))];}};
  const auth={async deleteUser(uid){events.push('auth:'+uid);}};
  return {db,bucket,expectedBucketName:'test-bucket',auth,uid:'alice',assertClaim:async()=>{},data,files,events};
}
test('removes only own private records, storage and claims; verification checks descendants',async()=>{
  const f=fixture();
  await assert.rejects(verifyPrivateCleanup(f),/records remain/);
  await cleanupPrivateStorage(f);await cleanupPrivateData(f);await verifyPrivateCleanup(f);
  assert.ok(f.data.has('private_journals/bob/entries/one'));
  assert.ok(f.data.has('private_conversations/chat'));
  assert.ok(f.data.has('weekly_plan_shares/b'));assert.ok(f.data.has('usernames/bob'));
  assert.ok(f.files.has('profile_photos/bob/one'));
  assert.equal(f.events.some(x=>x.startsWith('auth:')),false);
});
test('unverified storage and changed claim fail before mutation',async()=>{
  const f=fixture();f.expectedBucketName='different';
  await assert.rejects(cleanupPrivateStorage(f),/not verified/);
  assert.equal(f.files.size,3);
  f.assertClaim=async()=>{throw Error('claim changed');};
  await assert.rejects(cleanupPrivateData(f),/claim changed/);
  assert.ok(f.data.has('users/alice'));
});
test('auth removal is separate, retry-safe only for a missing user, and verifies claim',async()=>{
  const f=fixture();await deleteAuthentication(f);assert.deepEqual(f.events,['auth:alice']);
  f.auth.deleteUser=async()=>{throw Object.assign(Error('missing'),{code:'auth/user-not-found'});};
  await deleteAuthentication(f);
  f.auth.deleteUser=async()=>{throw Error('provider failure');};
  await assert.rejects(deleteAuthentication(f),/provider failure/);
  f.assertClaim=async()=>{throw Error('claim changed');};
  await assert.rejects(deleteAuthentication(f),/claim changed/);
});
