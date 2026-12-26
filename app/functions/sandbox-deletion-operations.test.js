'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {buildSandboxDeletionOperations}=require('./sandbox-deletion-operations');
function fixture(){
 const projectId='village-plus-payments-test',storageBucket=projectId+'.firebasestorage.app';
 const app={options:{projectId,storageBucket}},db={projectId,toJSON(){return {projectId:this.projectId};}};
 const auth={app,deleteUser:async()=>{throw Error('Should not reach Auth');}};
 const bucket={name:storageBucket,getMetadata:async()=>[{name:storageBucket,projectNumber:'801970447869'}]};
 return {app,db,auth,bucket,documentIdField:{}};
}
test('adapter rejects production and mismatched clients before any phase',async()=>{
 for(const change of [
   o=>{o.app.options.projectId='the-village-d7af4';},
   o=>{o.db.projectId='the-village-d7af4';},
   o=>{o.auth.app={};},
   o=>{o.bucket.name='the-village-d7af4.firebasestorage.app';}
 ]){
  const o=fixture();change(o);
  await assert.rejects(buildSandboxDeletionOperations(o),/dedicated sandbox/);
 }
});
test('adapter rejects storage bucket owned by a different project',async()=>{
 const o=fixture();o.bucket.getMetadata=async()=>[{name:o.bucket.name,projectNumber:'123'}];
 await assert.rejects(buildSandboxDeletionOperations(o),/ownership not verified/);
});
test('every phase rejects arbitrary identities before any claim or mutation',async()=>{
 const operations=await buildSandboxDeletionOperations(fixture());
 assert.equal(Object.keys(operations).length,6);
 for(const phase of Object.values(operations)){
  await assert.rejects(phase({uid:'real-member',operationId:'op',assertClaim:async()=>{throw Error('Should not reach claim');}}),/Disposable sandbox identity/);
  await assert.rejects(phase({uid:'qa-'+'a'.repeat(32)+'-a',operationId:'qa-op-'+'b'.repeat(32),assertClaim:async()=>{throw Error('Should not reach claim');}}),/Disposable sandbox identity/);
 }
});
